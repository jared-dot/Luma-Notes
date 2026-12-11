import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_quill/quill_delta.dart';

const attachmentKinds = ['images', 'tables', 'audio'];

String? lunaAnchorId(Object? value) {
  if (value is! Map || value['custom'] is! String) return null;
  try {
    final data = jsonDecode(value['custom'] as String);
    return data is Map && data['luna-element'] is String ? data['luna-element'] as String : null;
  } catch (_) { return null; }
}
String deltaLayoutText(List delta) => delta.map((op) { final value = op['insert']; return value is String ? value : '\uFFFC'; }).join();
int? lunaAnchorOffset(List delta, String id) {
  var offset = 0;
  for (final op in delta) {
    final value = op['insert'];
    if (lunaAnchorId(value) == id) return offset;
    offset += value is String ? value.length : 1;
  }
  return null;
}
/// Paragraph boundaries preserve rich text attributes and do not break a word.
int attachmentInsertionOffset(List delta, int offset) {
  final text = deltaLayoutText(delta);
  final p = offset.clamp(0, math.max(0, text.length - 1)).toInt();
  if (p == 0 || text[p - 1] == '\n') return p;
  final start = text.lastIndexOf('\n', p - 1) + 1;
  final next = text.indexOf('\n', p);
  if(next<0||next==text.length-1)return start;
  final end=next+1;
  return p - start <= end - p ? start : end;
}
/// Remove only this attachment and its private line break, never nearby text.
List removeAttachmentBlock(List delta, String id) {
  final text = deltaLayoutText(delta), offset = lunaAnchorOffset(delta, id);
  if (offset == null) return delta;
  final standalone = (offset == 0 || text[offset - 1] == '\n') && offset + 1 < text.length && text[offset + 1] == '\n';
  final count = standalone && offset + 2 < text.length ? 2 : 1;
  return Delta.fromJson(delta).compose(Delta()..retain(offset)..delete(count)).toJson();
}
List insertAttachmentBlock(List delta, String id, int offset) {
  final text = deltaLayoutText(delta);
  final at = attachmentInsertionOffset(delta, offset);
  final change = Delta()..retain(at);
  if (at > 0 && text[at - 1] != '\n') change.insert('\n');
  change.insert({'custom':jsonEncode({'luna-element':id})});
  change.insert('\n');
  return Delta.fromJson(delta).compose(change).toJson();
}
/// The insertion is a single contiguous edit at a paragraph boundary. Keep
/// the caret associated with the original text (not the new object's marker).
int caretAfterAttachmentInsertion(List before,List after,int original){
  final a=deltaLayoutText(before),b=deltaLayoutText(after);
  final inserted=b.length-a.length;
  if(inserted<=0)return original.clamp(0,math.max(0,b.length-1)).toInt();
  final at=attachmentInsertionOffset(before,original);
  final mapped=original>=at?original+inserted:original;
  return mapped.clamp(0,math.max(0,b.length-1)).toInt();
}
/// The old floating layer replaced its anchor with a one-pixel placeholder.
/// Convert to document-flow positioning; keep width, rotation and content.
void normalizeAttachmentFlow(Map page) {
  final available = math.max(40.0, (page['paperWidth'] as num? ?? 720).toDouble() - 64);
  for (final kind in attachmentKinds) {
    for (final item in page[kind] as List? ?? []) {
      if (item['freeX'] is num) {
        final w = ((item['w'] as num? ?? .85).toDouble() * available).clamp(0.0, available);
        item['x'] = ((item['freeX'] as num).toDouble() / math.max(1.0, available - w)).clamp(0.0,1.0).toDouble();
        if(item['freeY'] is num)item['spatialY'] = math.max(0.0,(item['freeY'] as num).toDouble()-15);
        item.remove('freeX'); item.remove('freeY'); item.remove('y');
      }
    }
  }
}
Size rotatedAttachmentSize(Size size,double angle) => Size(size.width*math.cos(angle).abs()+size.height*math.sin(angle).abs(),size.width*math.sin(angle).abs()+size.height*math.cos(angle).abs());
/// Reserve the complete rotated bounds in the text flow. The unrotated child
/// stays intact, so its controls and image retain the same coordinate system.
class AttachmentFlowFrame extends StatelessWidget {
  const AttachmentFlowFrame({super.key,required this.child,required this.width,required this.height,required this.angle,required this.alignment,this.shrinkWrap=false});
  final Widget child; final double width,height,angle,alignment; final bool shrinkWrap;
  @override Widget build(BuildContext context) => LayoutBuilder(builder: (_, constraints) {
    final bounds=rotatedAttachmentSize(Size(width,height),angle);
    final factor=math.min(1.0,constraints.maxWidth/math.max(1.0,bounds.width));
    return Align(widthFactor:shrinkWrap?1:null,alignment:Alignment(alignment.clamp(0.0,1.0).toDouble()*2-1,0),child:SizedBox(width:bounds.width*factor,height:bounds.height*factor,child:OverflowBox(alignment:Alignment.center,minWidth:width,maxWidth:width,minHeight:height,maxHeight:height,child:Transform.scale(scale:factor,child:Transform.rotate(angle:angle,child:child)))));
  });
}

/// Consecutive standalone Luna anchors share a visual band. Text, blank
/// paragraphs and non-Luna embeds remain hard boundaries. The Delta itself
/// is never rewritten by layout, so cursor offsets and text styles survive.
List<List<String>> attachmentBands(List delta) {
  final text = deltaLayoutText(delta);
  final bands = <List<String>>[];
  var offset = 0, previousEnd = -1;
  for (final op in delta) {
    final value = op['insert'];
    final id = lunaAnchorId(value);
    if (id != null && (offset == 0 || text[offset - 1] == '\n') &&
        offset + 1 < text.length && text[offset + 1] == '\n') {
      if (bands.isEmpty || offset != previousEnd) bands.add(<String>[]);
      bands.last.add(id);
      previousEnd = offset + 2;
    } else if (id != null) {
      // Keep unsupported inline anchors individually visible.
      bands.add([id]);
      previousEnd = -1;
    }
    offset += value is String ? value.length : 1;
  }
  return bands;
}

List<String> attachmentBandFor(List delta, String id) {
  for (final band in attachmentBands(delta)) {
    if (band.contains(id)) return band;
  }
  return [id];
}

/// Place measured rectangles in the earliest available horizontal space.
/// Prefer the saved horizontal alignment, but never overlap another element.
/// The measurements include the actual table height and rotated controls.
List<Rect> packAttachmentBand(double width, List<Size> sizes,
    List<double> preferred, {double gap = 6}) {
  assert(sizes.length == preferred.length);
  final placed = <Rect>[];
  for (var i = 0; i < sizes.length; i++) {
    final w = sizes[i].width.clamp(0.0, width).toDouble();
    final h = math.max(0.0, sizes[i].height);
    final wanted = preferred[i].clamp(0.0, 1.0).toDouble() * (width - w);
    // Centered default alignments must not waste two small half-width slots.
    // If everything fits on the first row, redistribute the horizontal slack.
    if (placed.isNotEmpty && placed.every((r)=>r.top==0) &&
        placed.fold<double>(w,(v,r)=>v+r.width+gap)<=width) {
      final widths = <double>[for(final r in placed)r.width,w];
      final heights = <double>[for(final r in placed)r.height,h];
      final wants = List<double>.generate(i+1,(j)=>preferred[j].clamp(0.0,1.0).toDouble()*(width-widths[j]));
      final order = List<int>.generate(i+1,(j)=>j)..sort((a,b){final c=wants[a].compareTo(wants[b]);return c!=0?c:a.compareTo(b);});
      final row = List<Rect>.filled(i+1,Rect.zero);
      var left=0.0;
      for(var k=0;k<order.length;k++){
        final j=order[k];
        final remaining=order.skip(k+1).fold<double>(0,(v,n)=>v+widths[n]+gap);
        final x=wants[j].clamp(left,math.max(left,width-widths[j]-remaining)).toDouble();
        row[j]=Rect.fromLTWH(x,0,widths[j],heights[j]);
        left=x+widths[j]+gap;
      }
      placed..clear()..addAll(row);
      continue;
    }
    final levels = <double>{0, for (final r in placed) r.bottom + gap}.toList()..sort();
    Rect? chosen;
    for (final y in levels) {
      final occupied = placed.where((r) => y < r.bottom + gap && y + h + gap > r.top).toList();
      final positions = <double>{wanted, 0, width - w,
        for (final r in occupied) ...[r.right + gap, r.left - gap - w]};
      final candidates = positions.where((x) => x >= -1e-7 && x + w <= width + 1e-7).toList()
        ..sort((a,b) { final c = (a-wanted).abs().compareTo((b-wanted).abs()); return c != 0 ? c : a.compareTo(b); });
      for (final x in candidates) {
        final rect = Rect.fromLTWH(x.clamp(0.0, width-w).toDouble(),y,w,h);
        if (occupied.any((r) => rect.overlaps(r.inflate(gap - 1e-7)))) continue;
        chosen = rect;
        break;
      }
      if (chosen != null) break;
    }
    placed.add(chosen ?? Rect.fromLTWH(wanted, placed.fold<double>(0,(v,r)=>math.max(v,r.bottom+gap)),w,h));
  }
  return placed;
}

/// A band measures each attachment once and positions the real widgets, not
/// screenshots. Selection, table editing and audio controls remain interactive.
class AttachmentBand extends MultiChildRenderObjectWidget {
  AttachmentBand({super.key, required List<Widget> children, required this.preferred})
      : assert(children.length == preferred.length), super(children: children);
  final List<double> preferred;
  @override RenderObject createRenderObject(BuildContext context) => _RenderAttachmentBand(preferred);
  @override void updateRenderObject(BuildContext context, covariant _RenderAttachmentBand renderObject) {
    renderObject.preferred = preferred;
  }
}

class _BandParentData extends ContainerBoxParentData<RenderBox> {}
class _RenderAttachmentBand extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _BandParentData>,
         RenderBoxContainerDefaultsMixin<RenderBox, _BandParentData> {
  _RenderAttachmentBand(this._preferred);
  List<double> _preferred;
  set preferred(List<double> value) {
    if (value.length == _preferred.length && List.generate(value.length,(i)=>value[i]==_preferred[i]).every((x)=>x)) return;
    _preferred = value;
    markNeedsLayout();
  }
  @override void setupParentData(RenderBox child) {
    if (child.parentData is! _BandParentData) child.parentData = _BandParentData();
  }
  @override void performLayout() {
    final width = constraints.hasBoundedWidth ? constraints.maxWidth : 720.0;
    final sizes = <Size>[];
    RenderBox? child = firstChild;
    while (child != null) {
      child.layout(BoxConstraints(maxWidth: width), parentUsesSize: true);
      sizes.add(child.size);
      child = (child.parentData! as _BandParentData).nextSibling;
    }
    final rects = packAttachmentBand(width, sizes, _preferred);
    child = firstChild;
    var index = 0;
    var height = 0.0;
    while (child != null) {
      final data = child.parentData! as _BandParentData;
      data.offset = rects[index].topLeft;
      height = math.max(height, rects[index++].bottom);
      child = data.nextSibling;
    }
    size = constraints.constrain(Size(width,height));
  }
  @override void paint(PaintingContext context, Offset offset) => defaultPaint(context,offset);
  @override bool hitTestChildren(BoxHitTestResult result,{required Offset position}) => defaultHitTestChildren(result,position:position);
}
