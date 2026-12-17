import 'dart:io';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;
import 'editor.dart' show Pill, showLunaPopup;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_quill/quill_delta.dart';
import 'attachment_layout.dart';
import 'page_flow.dart' show flowFrameRect;

import 'luna_glass.dart' show LunaAlertDialog, GlassSettings;
part 'checklist.dart';

/// Page-local coordinates in unzoomed paper units. Quill remains the durable
/// document/formatting model; its block renderer is not used for mixed pages.
class SpatialObject {
  const SpatialObject(this.id, this.anchor, this.x, this.y,{this.flowAnchored=false});
  final String id;
  final int anchor;
  final double x;
  final double? y;
  final bool flowAnchored;
  @override bool operator ==(Object other)=>other is SpatialObject&&other.id==id&&other.anchor==anchor&&other.x==x&&other.y==y&&other.flowAnchored==flowAnchored;
  @override int get hashCode=>Object.hash(id,anchor,x,y,flowAnchored);
}

List<SpatialObject> spatialObjects(Map page, List delta) {
  final items = <String, Map>{};
  for (final kind in attachmentKinds) {
    for (final value in page[kind] as List? ?? []) {
      if (value is Map && value['id'] is String) items[value['id'] as String] = value;
    }
  }
  final result = <SpatialObject>[];
  var offset = 0;
  for (final op in delta) {
    final value = op['insert'];
    final id = lunaAnchorId(value);
    final item = items[id];
    if (id != null && item != null && !result.any((o) => o.id == id)) {
      final y = item['anchorMode']=='flow'?null:item['spatialY'];
      result.add(SpatialObject(id, offset, (item['x'] as num? ?? .5).toDouble(), y is num && y.isFinite ? math.max(0.0, y.toDouble()) : null,flowAnchored:item['anchorMode']=='flow'));
    }
    offset += value is String ? value.length : 1;
  }
  return result;
}

/// Subtract all rectangles that intersect the entire prospective text row.
List<Rect> spatialSlots(double width, double y, double height, List<Rect> occupied, {double gap = 5}) {
  var slots = <Rect>[Rect.fromLTWH(0, y, width, height)];
  for (final object in occupied) {
    final b = object.inflate(gap);
    if (b.bottom <= y || b.top >= y + height) continue;
    final next = <Rect>[];
    for (final s in slots) {
      if (b.right <= s.left || b.left >= s.right) { next.add(s); continue; }
      if (b.left > s.left) next.add(Rect.fromLTRB(s.left, y, b.left, y + height));
      if (b.right < s.right) next.add(Rect.fromLTRB(b.right, y, s.right, y + height));
    }
    slots = next;
  }
  return slots.where((s) => s.width >= 12).toList();
}

/// Prefer the requested x/y, then a nearby horizontal gap, then the next
/// available vertical band. No two measured attachment frames can overlap.
Rect spatialPlace(double width, Size measured, Offset wanted, List<Rect> occupied, {double gap = 5}) {
  final w = math.min(width, measured.width), h = measured.height;
  var y = math.max(0.0, wanted.dy);
  final x = wanted.dx.clamp(0.0, math.max(0.0, width - w)).toDouble();
  for (var step = 0; step <= occupied.length; step++) {
    final blocking = occupied.where((r) => r.top < y + h + gap && r.bottom + gap > y).toList();
    final choices = <double>[x, 0, width - w, for (final r in blocking) ...[r.right + gap, r.left - gap - w]]
      ..sort((a,b) => (a-x).abs().compareTo((b-x).abs()));
    for (final left in choices) {
      if (left < 0 || left + w > width + .001) continue;
      final candidate = Rect.fromLTWH(left, y, w, h);
      if (!blocking.any((r) => r.inflate(gap).overlaps(candidate))) return candidate;
    }
    if (blocking.isEmpty) break;
    y = blocking.map((r) => r.bottom + gap).reduce(math.min);
  }
  final bottom = occupied.fold<double>(y, (v,r) => math.max(v,r.bottom + gap));
  return Rect.fromLTWH(x, bottom, w, h);
}

class _Run {
  const _Run(this.start, this.end, this.attributes);
  final int start,end;
  final Map attributes;
}
class _Paragraph {
  const _Paragraph(this.start,this.end,this.attributes);
  final int start,end;
  final Map attributes;
}
Color? _color(dynamic value) {
  if (value is int) return Color(value);
  if (value is! String) return null;
  final hex = value.replaceFirst('#','');
  final n = int.tryParse(hex, radix:16);
  return n == null ? null : Color(hex.length == 6 ? n | 0xff000000 : n);
}
// Page layout must not inherit OEM UI font, letter spacing, or device text scale.
TextStyle documentTextStyle(Color color)=>TextStyle(fontFamily:'Roboto',fontSize:16,height:1.25,letterSpacing:0,wordSpacing:0,color:color,fontWeight:FontWeight.normal);
TextStyle _style(TextStyle base, Map a, Map block) {
  final size = a['size'];
  final header = (block['header'] as num?)?.toInt() ?? 0;
  final defaultSize = header == 1 ? 32.0 : header == 2 ? 25.0 : header == 3 ? 20.0 : base.fontSize ?? 16.0;
  final fontSize = (double.tryParse('$size') ?? (size == 'small' ? 12 : size == 'large' ? 22 : size == 'huge' ? 32 : defaultSize)).clamp(6.0, 120.0).toDouble();
  return base.copyWith(fontSize:fontSize, fontFamily:a['font'] as String?,
    fontWeight:a['bold'] == true || header > 0 ? FontWeight.bold : FontWeight.normal,
    fontStyle:a['italic'] == true ? FontStyle.italic : FontStyle.normal,
    color:block['list']=='checked'?base.color?.withValues(alpha:.55):_color(a['color']) ?? (a['link'] != null ? Colors.blue : base.color),
    backgroundColor:_color(a['background']), height:(double.tryParse('${block['line-height']}') ?? 1.25).clamp(.8, 3.0).toDouble(),
    decoration:TextDecoration.combine([if(a['underline'] == true || a['link'] != null)TextDecoration.underline,if(a['strike'] == true||block['list']=='checked')TextDecoration.lineThrough]));
}

class SpatialTextFragment {
  SpatialTextFragment(this.start,this.end,this.origin,this.painter);
  final int start,end;
  final Offset origin;
  final TextPainter painter;
  Rect get bounds => origin & Size(painter.width,painter.height);
  int hit(Offset p) => start + painter.getPositionForOffset(p-origin).offset.clamp(0,end-start).toInt();
}

/// The full UTF-16 offset space is retained. Standalone object anchors and
/// their private newlines do not consume a visual text line.
class SpatialTextLayout {
  SpatialTextLayout(this.delta,this.base,this.direction,{this.orderedSeed=0,this.continuesParagraph=false}) {
    text = deltaLayoutText(delta);
    var offset = 0, start = 0;
    for (final op in delta) {
      final value = op['insert'];
      final a = op['attributes'] is Map ? op['attributes'] as Map : const {};
      final s = value is String ? value : '\uFFFC';
      runs.add(_Run(offset,offset+s.length,a));
      for (var i=0;i<s.length;i++) {
        if (s.codeUnitAt(i)==10) {
          final end=offset+i;
          final segment=text.substring(start,end);
          if (segment != '\uFFFC' || !objectOffsets.contains(start)) paragraphs.add(_Paragraph(start,end,a));
          start=end+1;
        }
      }
      if(lunaAnchorId(value)!=null)objectOffsets.add(offset);
      offset+=s.length;
    }
    if(start<text.length)paragraphs.add(_Paragraph(start,text.length,const {}));
    // A terminal private anchor line is not an editable text paragraph.
    // Provide an empty caret fragment at the document terminator instead.
    if(paragraphs.isEmpty||(text.endsWith('\uFFFC\n')&&objectOffsets.contains(text.length-2))){final end=math.max(0,text.length-1);paragraphs.add(_Paragraph(end,end,const {}));}
  }
  final List delta;
  final int orderedSeed;
  final bool continuesParagraph;
  int get trailingOrdered {var n=orderedSeed;for(final p in paragraphs){if(p.start==p.end&&p.start==text.length-1&&objectOffsets.contains(p.start-1))continue;n=p.attributes['list']=='ordered'?n+1:0;}return n;}
  final TextStyle base;
  final TextDirection direction;
  late final String text;
  final runs=<_Run>[],paragraphs=<_Paragraph>[];
  final objectOffsets=<int>{};
  final fragments=<SpatialTextFragment>[];
  final hiddenTasks=<_Paragraph>{};
  final groups=<_Paragraph,_Group>{};
  final handles=<_Handle>[];
  final markers=<(Offset,TextPainter)>[];
  double height=0;int? overflowOffset;
  TextSpan span(int start,int end,Map block) => TextSpan(style:_style(base,const {},block),children:[for(final r in runs)if(r.start<end&&r.end>start)TextSpan(text:text.substring(math.max(start,r.start),math.min(end,r.end)),style:_style(base,r.attributes,block))]);
  TextPainter painter(int start,int end,Map block,double width,{bool single=false,TextAlign align=TextAlign.left}) => TextPainter(text:span(start,end,block),textDirection:direction,textAlign:align,maxLines:single?1:null)..layout(minWidth:single?math.max(1.0,width):0.0,maxWidth:math.max(1.0,width));
  void layout(double width,List<Rect> objects,{double? maxHeight}) {
    dispose();overflowOffset=null;
    var y=0.0, ordered=orderedSeed;
    groups.clear();handles.clear();hiddenTasks.clear();
    final view=delta.isEmpty?null:delta.first['_view'] as Map?;
    final orderedRows=<_Paragraph>[];
    var groupIndex=0;
    final before=<_Paragraph,_Group>{},after=<_Paragraph,_Group>{};
    final rtl=direction==TextDirection.rtl;
    void disclosure(_Group g,_Paragraph p){
      final w=math.min(width,146.0);
      final x=rtl?math.max(0.0,width-w-12):math.min(12.0,width-w);
      while(objects.any((o)=>o.overlaps(Rect.fromLTWH(x,y,w,28)))){y+=14;}
      if(view!=null)handles.add((rect:Rect.fromLTWH(x,y,w,28),group:g,row:p,disclosure:true));
      y+=28;
    }
    for(var i=0;i<paragraphs.length;){
      if(!_task(paragraphs[i])){orderedRows.add(paragraphs[i++]);continue;}
      final start=i;
      while(i<paragraphs.length&&_task(paragraphs[i])&&
        (i==start||paragraphs[i-1].end+1==paragraphs[i].start)){i++;}
      final g=_Group(paragraphs.sublist(start,i),groupIndex++);
      final totals=view?['totals'] as List?;
      if(totals!=null&&g.index<totals.length)g.total=totals[g.index] as int;
      final keys=view?['keys'] as List?;
      if(keys!=null&&g.index<keys.length)g.key=keys[g.index] as String;
      for(final p in g.rows){groups[p]=g;}
      final hide=view?['${g.index}']==true;
      final keep=view?['keep']==true;
      final visible=g.visible(0,g.rows.length,view!=null&&!keep,hide).toList();
      if(hide)hiddenTasks.addAll(g.rows.toSet().difference(visible.toSet()));
      final owners=view?['owners'] as List?;
      if(g.count>0&&(owners==null||g.index>=owners.length||owners[g.index]==true)){
        // The divider belongs to the completed subtree, never to the
        // pending parent of a checked subtask.
        final completed=keep||hide?null:visible.where(g.completedRoot).firstOrNull;
        if(completed!=null){before[completed]=g;}
        else if(visible.isEmpty){before[g.rows.first]=g;}
        else{after[visible.last]=g;}
      }
      if(visible.isEmpty)visible.add(g.rows.first);
      orderedRows.addAll(visible);
    }
    for(final p in orderedRows) {
      final group=groups[p];
      if(before.containsKey(p))disclosure(before[p]!,p);
      if(hiddenTasks.contains(p))continue;
      final continuation=continuesParagraph&&identical(p,paragraphs.first);
      final list=p.attributes['list'];
      if(list=='ordered'){ordered++;}else{ordered=0;}
      final paragraphStyle=_style(base,const {},p.attributes);
      final mark=list=='ordered'?'$ordered.':list=='checked'?'☑':list=='unchecked'?'☐':'•';
      var markerWidth=0.0;
      if(list!=null&&group==null){final markerSize=TextPainter(text:TextSpan(text:mark,style:paragraphStyle),textDirection:direction)..layout();markerWidth=markerSize.width;markerSize.dispose();}
      final depth=(p.attributes['indent'] as num? ?? 0).toDouble();
      final gutter=group==null?0.0:math.min(42.0,math.max(0.0,width-18));
      final indent=(depth*(group==null?20:14)+(group!=null?gutter:list!=null?math.max(24.0,markerWidth+8):0)+(p.attributes['blockquote']==true?16:0)).clamp(0.0,math.max(gutter,width-30)).toDouble();
      late double rowHeight;var first=true;
      void placeLine(int start,int end,double left,TextPainter line){
        final metrics=group==null?null:line.computeLineMetrics().firstOrNull;
        final lineHeight=metrics?.height??line.height;
        final top=group==null?y:y+math.max(0.0,(rowHeight-lineHeight)/2);
        fragments.add(SpatialTextFragment(start,end,Offset(left,top),line));
        if(!first||list==null||continuation)return;
        if(group!=null&&view!=null){
          final center=top+(metrics==null?lineHeight/2:metrics.baseline+(metrics.descent-metrics.ascent)/2);
          final edge=rtl?left+line.width:left;
          final hitHeight=math.min(rowHeight+2,math.max(30.0,lineHeight));
          handles.add((rect:Rect.fromLTWH(rtl?edge:edge-gutter,center-hitHeight/2,gutter,hitHeight),group:group,row:p,disclosure:false));
          return;
        }
        final mp=TextPainter(text:TextSpan(text:mark,style:paragraphStyle),textDirection:direction)..layout();
        final mx=rtl&&group!=null?left+line.width+4:left-mp.width-4;
        final my=group!=null?top+(lineHeight-mp.height)/2:y;
        if(mx>=0&&mx+mp.width<=width&&!objects.any((r)=>r.inflate(5).overlaps(Rect.fromLTWH(mx,my,mp.width,mp.height))))markers.add((Offset(mx,my),mp));else mp.dispose();
      }
      rowHeight=(paragraphStyle.fontSize??16.0)*(paragraphStyle.height??1.25)+4;
      for(final r in runs){if(r.start<p.end&&r.end>p.start){final s=_style(base,r.attributes,p.attributes);rowHeight=math.max(rowHeight,(s.fontSize??16.0)*(s.height??1.25)+4);}}
      if(group!=null)rowHeight=math.max(28,rowHeight);
      final align=switch(p.attributes['align']){'center'=>TextAlign.center,'right'=>TextAlign.right,'justify'=>TextAlign.justify,_=>rtl&&group!=null?TextAlign.right:TextAlign.left};
      var at=p.start,placedEmpty=false;
      do {
        if(maxHeight!=null&&y>=maxHeight){height=y;overflowOffset=at;return;}
        final slots=spatialSlots(width,y,rowHeight,objects);
        var progressed=false;
        for(final slot in (direction==TextDirection.rtl?slots.reversed:slots)){
          final rightGutter=rtl&&group!=null;
          final left=rightGutter?slot.left:math.max(slot.left+gutter,indent);
          final available=(rightGutter?math.min(width-indent,slot.right-gutter):slot.right)-left;
          final obstructed=slot.left>.01||slot.right<width-.01;
          // Do not force paragraphs into slivers beside an attachment.
          if(available<12||(obstructed&&available<math.min(width*.30,rowHeight*3)))continue;
          if(at==p.end){final empty=painter(at,at,p.attributes,available,single:true);placeLine(at,at,left,empty);first=false;progressed=true;placedEmpty=true;break;}
          // Limit lookahead on very long paragraphs, avoiding a quadratic
          // full-paragraph reshape for every single line.
          var limit=math.min(p.end,at+512);
          if(limit<p.end){final unit=text.codeUnitAt(limit-1);if(unit>=0xd800&&unit<=0xdbff)limit--;}
          final probe=painter(at,limit,p.attributes,available);
          final boundary=probe.getLineBoundary(const TextPosition(offset:0));
          var count=boundary.end.clamp(0,limit-at).toInt();
          probe.dispose();
          if(count==0)continue;
          // A fragment beside an object must not split an ordinary word.
          // Prefer a preceding whitespace boundary; if none exists, try
          // another slot/row. Full-width rows still support long URLs/words.
          if(obstructed&&at+count<p.end&&
              !RegExp(r'\s').hasMatch(text[at+count-1])&&
              !RegExp(r'\s').hasMatch(text[at+count])){
            final breaks=RegExp(r'\s+').allMatches(text.substring(at,at+count));
            if(breaks.isEmpty)continue;
            count=breaks.last.end;
          }
          // When a narrow slot cannot fit even its first glyph, skip it.
          final line=painter(at,at+count,p.attributes,available,single:true,align:align);
          if(line.didExceedMaxLines||line.computeLineMetrics().any((m)=>m.width>available+.5)){line.dispose();continue;}
          placeLine(at,at+count,left,line);
          at+=count;first=false;progressed=true;
          if(at>=p.end)break;
        }
        if(!progressed){
          final bottoms=objects.where((r)=>r.top-5<y+rowHeight&&r.bottom+5>y).map((r)=>r.bottom+5).toList();
          if(bottoms.isNotEmpty){y=math.max(y+1,bottoms.reduce(math.min));continue;}
          // Degenerate extremely narrow page: consume one code point so the
          // layout cannot loop forever. Normal pages never use this path.
          var n=math.min(p.end,at+1);if(n<p.end&&text.codeUnitAt(at)>=0xd800&&text.codeUnitAt(at)<=0xdbff)n++;
          final line=painter(at,n,p.attributes,width,single:true);fragments.add(SpatialTextFragment(at,n,Offset.zero.translate(0,y),line));at=n;placedEmpty=true;
        }
        y+=rowHeight;
      }while(at<p.end||(p.start==p.end&&!placedEmpty));
      y+=2;
      if(after.containsKey(p))disclosure(after[p]!,p);
    }
    height=y;
  }
  double anchorY(int offset){for(final f in fragments){if(f.start>=offset||f.end>=offset)return f.origin.dy;}return fragments.isEmpty?0:fragments.last.origin.dy+fragments.last.painter.height+2;}
  int hit(Offset p){if(fragments.isEmpty)return 0;if(p.dy>fragments.last.bounds.bottom)return groups.isEmpty?math.min(overflowOffset??text.length-1,math.max(0,text.length-1)):fragments.last.end;SpatialTextFragment? nearest;var distance=double.infinity;for(final f in fragments){final r=f.bounds;final dx=p.dx.clamp(r.left,r.right)-p.dx,dy=p.dy.clamp(r.top,r.bottom)-p.dy;final d=dx*dx+dy*dy;if(d<distance){distance=d;nearest=f;}}return (nearest?.hit(p)??0).clamp(0,math.max(0,text.length-1)).toInt();}
  void dispose(){for(final f in fragments){f.painter.dispose();}fragments.clear();for(final m in markers){m.$2.dispose();}markers.clear();}
}

class _SpatialParentData extends ContainerBoxParentData<RenderBox>{}
class _SpatialCanvas extends MultiChildRenderObjectWidget {
  const _SpatialCanvas({super.key,required this.delta,required this.objects,required this.style,required this.direction,required this.selection,required this.showCursor,required this.cursorColor,required this.minHeight,this.detailScale=1,this.paintRegion,this.orderedSeed=0,this.continuesParagraph=false,this.caretStyle,required super.children});
  final List delta;
  final List<SpatialObject> objects;
  final TextStyle style;
  final TextDirection direction;
  final TextSelection selection;
  final bool showCursor;
  final Color cursorColor;
  final TextStyle? caretStyle;
  final double minHeight,detailScale;final Rect? paintRegion;final int orderedSeed;final bool continuesParagraph;
  @override SpatialRender createRenderObject(BuildContext context)=>SpatialRender(delta,objects,style,direction,selection,showCursor,cursorColor,minHeight,detailScale:detailScale,paintRegion:paintRegion,orderedSeed:orderedSeed,continuesParagraph:continuesParagraph,caretStyle:caretStyle);
  @override void updateRenderObject(BuildContext context,SpatialRender r)=>r.update(delta,objects,style,direction,selection,showCursor,cursorColor,minHeight,detailScale:detailScale,paintRegion:paintRegion,orderedSeed:orderedSeed,continuesParagraph:continuesParagraph,caretStyle:caretStyle);
}
class SpatialRender extends RenderBox with ContainerRenderObjectMixin<RenderBox,_SpatialParentData>,RenderBoxContainerDefaultsMixin<RenderBox,_SpatialParentData>{
  SpatialRender(this.delta,this.objects,this.style,this.direction,this.selection,this.showCursor,this.cursorColor,this.minHeight,{this.detailScale=1,this.paintRegion,this.orderedSeed=0,this.continuesParagraph=false,this.caretStyle});
  TextStyle? caretStyle;
  List delta;List<SpatialObject> objects;TextStyle style;TextDirection direction;TextSelection selection;bool showCursor;Color cursorColor;double minHeight,detailScale;Rect? paintRegion;
  int orderedSeed;
  bool continuesParagraph;
  SpatialTextLayout? flow;
  final rects=<String,Rect>{};
  late String _signature=jsonEncode(delta);
  void update(List d,List<SpatialObject> o,TextStyle s,TextDirection dir,TextSelection sel,bool show,Color color,double h,{double detailScale=1,Rect? paintRegion,int orderedSeed=0,bool continuesParagraph=false,TextStyle? caretStyle}){final signature=jsonEncode(d);final relayout=signature!=_signature||!listEquals(objects,o)||style!=s||direction!=dir||minHeight!=h||this.orderedSeed!=orderedSeed||this.continuesParagraph!=continuesParagraph;
    final repaint=this.caretStyle!=caretStyle||selection!=sel||showCursor!=show||cursorColor!=color||this.detailScale!=detailScale||this.paintRegion!=paintRegion;
    delta=d;_signature=signature;objects=o;style=s;this.caretStyle=caretStyle;direction=dir;selection=sel;showCursor=show;cursorColor=color;minHeight=h;this.detailScale=detailScale;this.paintRegion=paintRegion;this.orderedSeed=orderedSeed;this.continuesParagraph=continuesParagraph;if(relayout)markNeedsLayout();else if(repaint)markNeedsPaint();}
  @override void setupParentData(RenderBox child){if(child.parentData is! _SpatialParentData)child.parentData=_SpatialParentData();}
  @override void performLayout(){
    final width=constraints.maxWidth.isFinite?math.max(1.0,constraints.maxWidth):720.0;
    flow?.dispose();final next=SpatialTextLayout(delta,style,direction,orderedSeed:orderedSeed,continuesParagraph:continuesParagraph);flow=next;
    if(objects.any((o)=>o.y==null&&!o.flowAnchored))next.layout(width,const [],maxHeight:minHeight);rects.clear();
    final measured=<(SpatialObject,RenderBox)>[];var child=firstChild;
    for(final object in objects){if(child==null)break;child.layout(BoxConstraints(maxWidth:width),parentUsesSize:true);measured.add((object,child));child=(child.parentData! as _SpatialParentData).nextSibling;}
    for(final entry in [...measured.where((e)=>!e.$1.flowAnchored),...measured.where((e)=>e.$1.flowAnchored)]){
      final object=entry.$1,box=entry.$2;
      final obstacles=rects.values.toList();
      final rect=object.flowAnchored?flowFrameRect(delta,object.anchor,box.size,width,minHeight,obstacles,style,direction,x:object.x,orderedSeed:orderedSeed,continuesParagraph:continuesParagraph):spatialPlace(width,box.size,Offset(object.x.clamp(0.0,1.0).toDouble()*math.max(0.0,width-box.size.width),(object.y??next.anchorY(object.anchor)).clamp(0.0,math.max(0.0,minHeight-box.size.height)).toDouble()),obstacles);
      // Flow can temporarily overflow while the editor's debounced pagination
      // transfers the atomic marker and attachment to the following sheet.
      rects[object.id]=rect;(box.parentData! as _SpatialParentData).offset=rect.topLeft;
    }
    next.layout(width,rects.values.toList(),maxHeight:minHeight);
    size=constraints.constrain(Size(width,minHeight));
  }
  Rect? caretBounds(int offset,{bool trailing=false}){
    final fragments=flow?.fragments;if(fragments==null||fragments.isEmpty)return null;
    SpatialTextFragment? chosen;
    for(final f in fragments){if(offset>=f.start&&offset<=f.end){chosen=f;if(trailing||offset<f.end)break;}}
    if(chosen==null)return null;
    final f=chosen;final p=f.painter;final pos=TextPosition(offset:(offset-f.start).clamp(0,f.end-f.start).toInt());
    final prototype=Rect.fromLTWH(0,0,1,p.preferredLineHeight);final at=p.getOffsetForCaret(pos,prototype)+f.origin;
    var h=p.getFullHeightForCaret(pos,prototype);
    if(selection.isCollapsed&&selection.extentOffset==offset&&caretStyle!=null){final metric=TextPainter(text:TextSpan(text:'M',style:caretStyle),textDirection:direction)..layout();h=metric.preferredLineHeight;metric.dispose();}
    return Rect.fromLTWH(at.dx,at.dy,1,h);
  }
  Rect? selectionBounds(TextSelection sel){Rect? result;for(final f in flow?.fragments??<SpatialTextFragment>[]){final a=math.max(f.start,sel.start),b=math.min(f.end,sel.end);if(a>=b)continue;for(final box in f.painter.getBoxesForSelection(TextSelection(baseOffset:a-f.start,extentOffset:b-f.start))){final r=box.toRect().shift(f.origin);result=result==null?r:result.expandToInclude(r);}}for(final o in objects){if(o.anchor>=sel.start&&o.anchor<sel.end){final r=rects[o.id];if(r!=null)result=result==null?r:result.expandToInclude(r);}}return result;}
  int hitText(Offset local)=>flow?.hit(local)??0;
  bool hitsObject(Offset local)=>rects.values.any((r)=>r.contains(local));
  @override bool hitTestSelf(Offset position)=>true;
  @override bool hitTestChildren(BoxHitTestResult result,{required Offset position})=>defaultHitTestChildren(result,position:position);
  @override void paint(PaintingContext context,Offset offset){final layout=flow;if(layout==null)return;final canvas=context.canvas;canvas.save();canvas.translate(offset.dx,offset.dy);
    // Cull text and non-ink objects beyond the visible clipped viewport.
    // Layout and text metrics remain full resolution for hit-testing and caret position.
    final clip=canvas.getLocalClipBounds();final visible=(paintRegion==null?clip:clip.intersect(paintRegion!)).inflate(paintRegion==null?90:8);
    for(final f in layout.fragments){if(!visible.overlaps(f.bounds))continue;if(selection.isValid&&!selection.isCollapsed){final a=math.max(f.start,selection.start),b=math.min(f.end,selection.end);if(a<b){for(final box in f.painter.getBoxesForSelection(TextSelection(baseOffset:a-f.start,extentOffset:b-f.start))){canvas.drawRect(box.toRect().shift(f.origin),Paint()..color=cursorColor.withValues(alpha:.28));}}}if(detailScale<.45&&f.bounds.height*detailScale<5){final line=f.bounds;canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(line.left,line.top+line.height*.35,line.width,math.max(.5,line.height*.3)),const Radius.circular(1)),Paint()..color=(style.color??Colors.black).withValues(alpha:.55));}else{f.painter.paint(canvas,f.origin);}}
    for(final marker in layout.markers){if(detailScale>=.3&&visible.contains(marker.$1))marker.$2.paint(canvas,marker.$1);}
    if(showCursor&&selection.isValid&&selection.isCollapsed){final caret=caretBounds(selection.extentOffset);if(caret!=null)canvas.drawRect(Rect.fromLTWH(caret.left,caret.top,1.8,caret.height),Paint()..color=cursorColor);}
    canvas.restore();
    // The attachments are real RenderBoxes (tables/images/audio/PDF). Paint only
    // boxes intersecting the clip, with their original layout and hit regions.
    var child=firstChild;
    while(child!=null){final data=child.parentData! as _SpatialParentData;
      if(visible.overlaps(data.offset & child.size)){
        if(detailScale<.35&&child.size.shortestSide*detailScale<12){context.canvas.drawRect((offset+data.offset)&child.size,Paint()..color=(style.color??Colors.black).withValues(alpha:.14));}
        else{context.paintChild(child,offset+data.offset);}
      }
      child=data.nextSibling;
    }
    if(selection.isValid&&!selection.isCollapsed){for(final object in objects){if(object.anchor>=selection.start&&object.anchor<selection.end){final bounds=rects[object.id];if(bounds!=null&&visible.overlaps(bounds)){context.canvas.drawRect(bounds.shift(offset),Paint()..color=cursorColor.withValues(alpha:.22));context.canvas.drawRect(bounds.shift(offset),Paint()..color=cursorColor..style=PaintingStyle.stroke..strokeWidth=1.5);}}}}
  }
  @override void dispose(){flow?.dispose();super.dispose();}
}

/// Read the real paragraph terminator, not Quill's inherited style on an
/// empty line. The latter may report the previous item's list after exit.
Object? spatialListAt(q.QuillController controller,int position){
  var offset=0;
  for(final op in controller.document.toDelta().toJson()){
    final insert=op['insert'];
    if(insert is String){
      if(position<offset+insert.length){
        final newline=insert.indexOf('\n',math.max(0,position-offset));
        if(newline>=0)return (op['attributes'] as Map?)?['list'];
      }
      offset+=insert.length;
    }else{offset++;}
  }
  return null;
}

/// Checked and unchecked rows belong to the same checklist toolbar mode.
bool spatialAttributeActive(Map<String,q.Attribute> attrs,q.Attribute target){
  final value=attrs[target.key]?.value;
  return value==target.value||(target.key=='list'&&target.value=='unchecked'&&value=='checked');
}

/// Spatial editor toolbar and typing both use the actual current block style.
/// Keep Quill's inline styles and noncollapsed selection behavior unchanged.
class SpatialQuillController extends q.QuillController {
  SpatialQuillController({required super.document,required super.selection,super.config});
  // Standalone controllers retain Quill history; editor-owned controllers
  // delegate to the single document timeline, including keyboard actions.
  VoidCallback? documentUndo,documentRedo;
  bool Function()? documentCanUndo,documentCanRedo;
  @override void undo(){if(documentUndo!=null){documentUndo!();}else{super.undo();}}
  @override void redo(){if(documentRedo!=null){documentRedo!();}else{super.redo();}}
  @override bool get hasUndo=>documentCanUndo?.call()??super.hasUndo;
  @override bool get hasRedo=>documentCanRedo?.call()??super.hasRedo;
  @override q.Style getSelectionStyle(){
    final inherited=super.getSelectionStyle();
    if(!selection.isValid||!selection.isCollapsed)return inherited;
    final attrs=Map<String,q.Attribute>.of(inherited.attributes)..remove('list');
    final kind=spatialListAt(this,selection.extentOffset);
    if(kind!=null){final attr=q.Attribute.fromKeyValue('list',kind);if(attr!=null)attrs['list']=attr;}
    return q.Style.attr(attrs);
  }
}

/// The hidden IME has no deletable character before a first-line marker.
/// Its private guard lets mobile Backspace remove that marker without storing
/// a character in the note, rendering one, or changing document offsets.
const spatialImeListGuard='\u200B';
bool spatialRemoveFirstListMarker(q.QuillController controller){
  final selection=controller.selection;
  if(!selection.isCollapsed||selection.extentOffset!=0||spatialListAt(controller,0)==null)return false;
  final text=deltaLayoutText(controller.document.toDelta().toJson());
  final end=text.indexOf('\n');
  if(end<0)return false;
  final attrs=controller.document.toDelta().slice(end,end+1).toList().first.attributes;
  final depth=attrs?['indent'] as int? ?? 0;
  controller.compose(Delta()..retain(end)..retain(1,depth>0?{'indent':depth==1?null:depth-1}:{'list':null}),selection,q.ChangeSource.local);
  controller.updateSelection(selection,q.ChangeSource.local);
  return true;
}

/// Convert a manually typed number followed by a period and space into a
/// real list marker. Do not convert ordinary numeric text, dates or decimals.
/// Quill's ordered list numbering follows its surrounding list sequence.
bool spatialAutoOrderedList(q.QuillController controller,String before,TextEditingValue value,{bool continuesParagraph=false}){
  final selection=controller.selection;
  if(!selection.isValid||!selection.isCollapsed||!value.selection.isCollapsed)return false;
  final at=selection.extentOffset;
  if(at<1||at>before.length||value.selection.extentOffset!=at+1||value.text!=before.substring(0,at)+' '+before.substring(at))return false;
  final start=before.lastIndexOf('\n',at-1)+1;
  if(continuesParagraph&&start==0)return false;
  if(at<before.length&&before[at]!='\n')return false;
  if(!RegExp(r'^[1-9][0-9]*\.$').hasMatch(before.substring(start,at))||spatialListAt(controller,at)!=null)return false;
  final next=TextSelection.collapsed(offset:start);
  controller.compose(Delta()..retain(start)..delete(at-start)..retain(1,{'list':'ordered'}),next,q.ChangeSource.local);
  controller.updateSelection(next,q.ChangeSource.local);
  return true;
}

/// The spatial IME omits Quill's terminal newline. Apply list-specific
/// editing to the real block terminator before the generic text diff.
bool spatialListKey(q.QuillController controller, String before, TextEditingValue value){
  final selection=controller.selection;
  if(!selection.isValid||!selection.isCollapsed)return false;
  final at=selection.extentOffset;
  if(at<0||at>before.length)return false;
  final start=at==0?0:before.lastIndexOf('\n',at-1)+1;
  final found=before.indexOf('\n',at),end=found<0?before.length:found;
  Map<String,dynamic> attributesAt(int position){
    var offset=0;
    for(final op in controller.document.toDelta().toJson()){
      final insert=op['insert'],length=insert is String?insert.length:1;
      if(position>=offset&&position<offset+length)return Map<String,dynamic>.from(op['attributes'] as Map? ?? const {});
      offset+=length;
    }
    return {};
  }
  final block=attributesAt(end);
  final enter=value.text==before.substring(0,at)+'\n'+before.substring(at)&&value.selection.isCollapsed&&value.selection.extentOffset==at+1;
  final backspace=at>0&&at==start&&value.text==before.substring(0,at-1)+before.substring(at)&&value.selection.extentOffset==at-1;
  if(block['list']==null){
    if(backspace){
      final previous=attributesAt(at-1);
      if(previous['list']!=null){
        final change=Delta()..retain(at-1)..delete(1)..retain(end-at)..retain(1,previous);
        controller.compose(change,controller.selection,q.ChangeSource.local);
        controller.updateSelection(TextSelection.collapsed(offset:at-1),q.ChangeSource.local);
        return true;
      }
    }
    return false;
  }
  if((enter&&start==end)||backspace){
    final depth=block['indent'] as int? ?? 0;
    final change=Delta()..retain(end)..retain(1,depth>0?{'indent':depth==1?null:depth-1}:{'list':null});
    controller.compose(change,controller.selection,q.ChangeSource.local);
    controller.updateSelection(TextSelection.collapsed(offset:at),q.ChangeSource.local);
    return true;
  }
  if(enter){
    final change=Delta()..retain(at)..insert('\n',block);
    if(block['list']=='checked'){change..retain(end-at)..retain(1,{'list':'unchecked'});}
    controller.compose(change,controller.selection,q.ChangeSource.local);
    controller.updateSelection(TextSelection.collapsed(offset:at+1),q.ChangeSource.local);
    return true;
  }
  return false;
}

/// The hidden IME client has a different layout from the document. Its
/// automatic showOnScreen requests must never move the outer page viewport.
class _KeepImeScrollLocal extends SingleChildRenderObjectWidget {
  const _KeepImeScrollLocal({required Widget child}):super(child:child);
  @override RenderProxyBox createRenderObject(BuildContext context)=>_ImeScrollBoundary();
}
class _ImeScrollBoundary extends RenderProxyBox {
  @override void showOnScreen({RenderObject? descendant,Rect? rect,Duration duration=Duration.zero,Curve curve=Curves.ease}){}
}

/// Native keyboard/IME is retained through EditableText. Its visual layout is
/// hidden; caret, selection and hit testing belong to the spatial renderer.
class SpatialPageEditor extends StatefulWidget {
  const SpatialPageEditor({super.key,this.preferences,this.taskKey,this.flowTask,this.groupBase=0,this.groupCounts,this.groupOwners,this.groupKeys,this.savePreference,required this.surfaceKey,required this.controller,required this.focus,required this.page,required this.attachment,required this.minHeight,required this.editable,required this.showCursor,this.detailScale=1,this.paintRegion,this.onTextTap,this.pasteTables,this.onMeasured,this.visibleArea,this.onDragEdge,this.onCaretVisible,this.keyboardKey,this.documentSelection,this.documentOwner=false,this.documentBounds,this.onDocumentDrag,this.onDocumentDragEnd,this.onDocumentClipboard,this.onDocumentReplace,this.orderedSeed=0,this.continuesParagraph=false});
  final int orderedSeed;
  final bool continuesParagraph;
  final Map? preferences;
  final String? taskKey;
  final int groupBase;
  final List<int>? groupCounts;
  final List<bool>? groupOwners;
  final List<String>? groupKeys;
  final bool Function(String,int,int?)? flowTask;
  final void Function(String,dynamic)? savePreference;
  final GlobalKey surfaceKey;
  final GlobalKey<EditableTextState>? keyboardKey;
  final q.QuillController controller;
  final FocusNode focus;
  final Map page;
  final Widget Function(String,double) attachment;
  final double minHeight;
  final bool editable,showCursor;
  final VoidCallback? onTextTap;
  final ValueChanged<Map<String,Size>>? onMeasured;
  final Future<bool> Function()? pasteTables;
  final double detailScale;
  final Rect? paintRegion;
  final Rect? Function()? visibleArea;
  final ValueChanged<Offset>? onDragEdge;
  final ValueChanged<Rect>? onCaretVisible;
  final TextSelection? documentSelection;
  final bool documentOwner;
  final (Rect?,Rect?,Rect?) Function()? documentBounds;
  final bool Function(Offset,int,bool?)? onDocumentDrag;
  final VoidCallback? onDocumentDragEnd;
  final Future<bool> Function(String)? onDocumentClipboard;
  final void Function(String)? onDocumentReplace;
  @override State<SpatialPageEditor> createState()=>_SpatialPageEditorState();
}
class _SpatialPageEditorState extends State<SpatialPageEditor> with WidgetsBindingObserver,AutomaticKeepAliveClientMixin<SpatialPageEditor>{
  @override bool get wantKeepAlive=>widget.documentOwner||widget.focus.hasFocus;
  void refreshTasks()=>setState((){});
  List<_Handle> handles=[];
  _Paragraph? dragTarget;
  bool dragBefore=false;
  final input=TextEditingController();final localKeyboardKey=GlobalKey<EditableTextState>();
  GlobalKey<EditableTextState> get keyboardKey=>widget.keyboardKey??localKeyboardKey;
  Map<String,Size>? lastMeasured;bool syncing=false,imeListGuard=false;String previous='';int? selectionAnchor;
  Offset? loupePoint;
  void showLoupe(Offset p){loupePoint=p;selectionOverlay?.markNeedsBuild();}
  void hideLoupe(){loupePoint=null;selectionOverlay?.markNeedsBuild();}
  OverlayEntry? selectionOverlay;bool menuVisible=false,draggingHandle=false,frameQueued=false,caretQueued=false;double lastKeyboardInset=0;Rect? lastStart,lastEnd,lastSelection,lastVisible;
  bool get activeSelection=>(ModalRoute.of(context)?.isCurrent??true)&&widget.editable&&widget.showCursor&&widget.focus.hasFocus&&qController.selection.isValid;
  q.QuillController get qController=>widget.controller;
  SpatialRender? get render {final r=widget.surfaceKey.currentContext?.findRenderObject();return r is SpatialRender&&r.hasSize?r:null;}
  String get source {final s=deltaLayoutText(qController.document.toDelta().toJson());return s.endsWith('\n')?s.substring(0,s.length-1):s;}
  TextSelection bounded(TextSelection s,int length)=>TextSelection(baseOffset:s.baseOffset.clamp(0,length).toInt(),extentOffset:s.extentOffset.clamp(0,length).toInt());
  @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);pull();input.addListener(push);qController.addListener(modelChanged);widget.focus.addListener(focusChanged);}
  @override void didUpdateWidget(covariant SpatialPageEditor old){super.didUpdateWidget(old);if(old.controller!=qController){old.controller.removeListener(modelChanged);qController.addListener(modelChanged);pull();}if(old.focus!=widget.focus){old.focus.removeListener(focusChanged);widget.focus.addListener(focusChanged);}if(old.editable!=widget.editable||old.documentOwner!=widget.documentOwner)pull();if(old.documentOwner!=widget.documentOwner)selectionOverlay?.markNeedsBuild();updateKeepAlive();}
  void focusChanged(){if(mounted){updateKeepAlive();if(!widget.focus.hasFocus)menuVisible=false;setState((){});queueOverlay();}}
  @override void didChangeMetrics(){if(!mounted)return;queueOverlay();final inset=View.of(context).viewInsets.bottom;final opening=inset>0&&inset>=lastKeyboardInset;lastKeyboardInset=inset;if(opening)revealCaret();}
  void revealCaret(){if(widget.documentOwner||widget.onCaretVisible==null||caretQueued||draggingHandle)return;caretQueued=true;WidgetsBinding.instance.addPostFrameCallback((_){caretQueued=false;if(!mounted||draggingHandle||!widget.editable||!widget.focus.hasFocus||!qController.selection.isCollapsed)return;final r=render;final c=r?.caretBounds(qController.selection.extentOffset);if(r!=null&&c!=null)widget.onCaretVisible?.call(globalRect(r,c));});}
  Rect globalRect(RenderBox r,Rect box)=>MatrixUtils.transformRect(r.getTransformTo(null),box);
  void queueOverlay(){if(frameQueued||!mounted)return;frameQueued=true;WidgetsBinding.instance.addPostFrameCallback((_){frameQueued=false;if(!mounted)return;refreshOverlay();if(activeSelection)queueOverlay();});}
  void removeOverlay(){loupePoint=null;draggingHandle=false;selectionOverlay?.remove();selectionOverlay?.dispose();selectionOverlay=null;lastStart=null;lastEnd=null;lastSelection=null;lastVisible=null;}
  void refreshOverlay(){if(!activeSelection){removeOverlay();return;}
    final media=MediaQuery.of(Overlay.of(context,rootOverlay:true).context);final screen=Rect.fromLTRB(media.padding.left,media.padding.top,media.size.width-media.padding.right,media.size.height-math.max(media.viewInsets.bottom,media.padding.bottom));final area=widget.visibleArea?.call();final visible=area==null?screen:screen.intersect(area);
    Rect? ga,gb,gs;
    if(widget.documentOwner){final geometry=widget.documentBounds?.call();ga=geometry?.$1;gb=geometry?.$2;gs=geometry?.$3;}
    else {final r=render;if(r==null||!r.attached)return;final sel=qController.selection;final a=r.caretBounds(sel.start),b=r.caretBounds(sel.end,trailing:true),bounds=r.selectionBounds(sel)??a;if(a==null||b==null||bounds==null){removeOverlay();return;}ga=globalRect(r,a);gb=globalRect(r,b);gs=globalRect(r,bounds);}
    final changed=ga!=lastStart||gb!=lastEnd||gs!=lastSelection||visible!=lastVisible;lastStart=ga;lastEnd=gb;lastSelection=gs;lastVisible=visible;
    if(selectionOverlay==null){selectionOverlay=OverlayEntry(builder:buildSelectionOverlay);Overlay.of(context,rootOverlay:true).insert(selectionOverlay!);}else if(changed){selectionOverlay!.markNeedsBuild();}}
  Widget buildSelectionOverlay(BuildContext ctx){final a=lastStart,b=lastEnd,sel=lastSelection,visible=lastVisible;if(visible==null||visible.isEmpty)return const SizedBox.shrink();final accent=Theme.of(ctx).colorScheme.primary;final width=math.min(310.0,visible.width-16);final height=44.0;final anchor=sel??Rect.fromCenter(center:visible.center,width:1,height:1);final above=anchor.top-height-12,below=anchor.bottom+16;final canAbove=above>=visible.top+4,canBelow=below+height<=visible.bottom-4;final canFallback=widget.documentOwner&&visible.height>=height+8;final y=canAbove?above:canBelow?below:visible.top+4;final x=(anchor.center.dx-width/2).clamp(visible.left+8,math.max(visible.left+8,visible.right-width-8)).toDouble();
    Widget handle(Rect caret,bool start){final point=Offset(caret.left,start?caret.top:caret.bottom);return Positioned(key:ValueKey(start?'spatial-selection-start':'spatial-selection-end'),left:point.dx-18,top:point.dy-(start?28:8),width:36,height:36,child:GestureDetector(behavior:HitTestBehavior.opaque,onPanStart:(d){draggingHandle=true;showLoupe(point);},onPanUpdate:(d){showLoupe(d.globalPosition+Offset(0,start?12:-12));final s=qController.selection;final point=d.globalPosition+Offset(0,start?12:-12);if(widget.onDocumentDrag?.call(point,start?s.end:s.start,start)==true){queueOverlay();return;}final r=render;if(r==null)return;final local=r.globalToLocal(d.globalPosition+Offset(0,start?12:-12));final at=r.hitText(local);final other=start?s.end:s.start;final next=start?TextSelection(baseOffset:math.min(at,math.max(0,other-1)),extentOffset:other):TextSelection(baseOffset:other,extentOffset:math.max(at,math.min(source.length,other+1)));qController.updateSelection(bounded(next,source.length),q.ChangeSource.local);widget.onDragEdge?.call(d.globalPosition);queueOverlay();},onPanEnd:(_){widget.onDocumentDragEnd?.call();draggingHandle=false;menuVisible=true;hideLoupe();},onPanCancel:(){widget.onDocumentDragEnd?.call();draggingHandle=false;hideLoupe();},child:Align(alignment:start?Alignment.bottomCenter:Alignment.topCenter,child:Container(width:13,height:13,decoration:BoxDecoration(color:accent,shape:BoxShape.circle),margin:EdgeInsets.only(bottom:start?5:0,top:start?0:5)))));}
    void moveCaret(Offset global){final r=render;if(r==null)return;final at=r.hitText(r.globalToLocal(global-const Offset(0,12)));qController.updateSelection(TextSelection.collapsed(offset:at.clamp(0,source.length).toInt()),q.ChangeSource.local);showLoupe(global-const Offset(0,12));queueOverlay();}
    void finishCaret(){draggingHandle=false;hideLoupe();queueOverlay();}
    Widget caretHandle(Rect caret)=>Positioned(key:const ValueKey('spatial-caret-handle'),left:caret.left-14,top:caret.bottom-8,width:28,height:26,child:GestureDetector(behavior:HitTestBehavior.opaque,
      onPanStart:(d){draggingHandle=true;menuVisible=false;showLoupe(caret.center);},onPanUpdate:(d)=>moveCaret(d.globalPosition),onPanEnd:(_)=>finishCaret(),onPanCancel:finishCaret,
      onLongPressStart:(_){draggingHandle=true;menuVisible=false;showLoupe(caret.center);},onLongPressMoveUpdate:(d)=>moveCaret(d.globalPosition),onLongPressEnd:(_)=>finishCaret(),onLongPressCancel:finishCaret,
      child:Align(alignment:Alignment.topCenter,child:Container(width:13,height:13,decoration:BoxDecoration(color:accent,shape:BoxShape.circle)))));
    Widget loupe(Offset p){
      final size=Size(math.min(116.0,visible.width),math.min(46.0,visible.height));
      final left=(p.dx-size.width/2).clamp(visible.left,math.max(visible.left,visible.right-size.width)).toDouble();
      final top=(p.dy-size.height-18).clamp(visible.top,math.max(visible.top,visible.bottom-size.height)).toDouble();
      final center=Offset(left+size.width/2,top+size.height/2);
      return Positioned(left:left,top:top,child:IgnorePointer(child:RawMagnifier(
        size:size,magnificationScale:1.5,focalPointOffset:p-center,
        decoration:MagnifierDecoration(shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(24),side:BorderSide(color:accent.withValues(alpha:.7))),shadows:const [BoxShadow(color:Colors.black26,blurRadius:9,offset:Offset(0,3))]),
      )));
    }
    return Stack(clipBehavior:Clip.none,children:[if(!widget.documentOwner&&qController.selection.isCollapsed&&a!=null&&(draggingHandle||visible.contains(a.bottomLeft)))caretHandle(a),if((widget.documentOwner||!qController.selection.isCollapsed)&&a!=null&&(draggingHandle||visible.contains(a.topLeft)))handle(a,true),if((widget.documentOwner||!qController.selection.isCollapsed)&&b!=null&&(draggingHandle||visible.contains(b.bottomLeft)))handle(b,false),if(loupePoint!=null)loupe(loupePoint!),if(menuVisible&&!draggingHandle&&width>100&&(canAbove||canBelow||canFallback)&&anchor.overlaps(visible))Positioned(key:const ValueKey('spatial-clipboard-menu'),left:x,top:y,width:width,height:height,child:ExcludeFocus(child:Material(type:MaterialType.transparency,child:Pill(padding:const EdgeInsets.symmetric(horizontal:3),child:Row(children:[for(final item in [('cut','Cut'),('copy','Copy'),('paste','Paste'),('all','Select all')])Expanded(child:TextButton(style:TextButton.styleFrom(padding:EdgeInsets.zero,foregroundColor:Theme.of(ctx).colorScheme.onSurface),onPressed:!widget.documentOwner&&qController.selection.isCollapsed&&(item.$1=='copy'||item.$1=='cut')?null:()=>clipboardAction(item.$1),child:Text(item.$2,maxLines:1,style:const TextStyle(fontSize:12))))])))))]);}

  void pull(){
    if(widget.documentOwner){previous=source;imeListGuard=false;syncing=true;input.value=const TextEditingValue(text:'\u200B',selection:TextSelection(baseOffset:0,extentOffset:1));syncing=false;return;}
    final text=source,sel=bounded(qController.selection,text.length);
    previous=text;imeListGuard=widget.editable&&spatialListAt(qController,0)!=null;
    final prefix=imeListGuard?1:0;
    final hiddenText=imeListGuard?spatialImeListGuard+text:text;
    final hiddenSelection=TextSelection(baseOffset:sel.baseOffset+prefix,extentOffset:sel.extentOffset+prefix);
    if(input.text==hiddenText&&input.selection==hiddenSelection)return;
    syncing=true;
    input.value=TextEditingValue(text:hiddenText,selection:hiddenSelection,composing:input.text==hiddenText&&input.value.isComposingRangeValid?input.value.composing:TextRange.empty);
    syncing=false;
  }
  void modelChanged(){if(syncing)return;pull();if(mounted)setState((){});queueOverlay();revealCaret();}
  void push(){if(syncing||!widget.editable)return;
    if(widget.documentOwner){if(input.text!='\u200B'){widget.onDocumentReplace?.call(input.text.replaceAll('\u200B',''));}return;}
    final hidden=input.value;
    final hasGuard=imeListGuard&&hidden.text.startsWith(spatialImeListGuard);
    final text=hasGuard?hidden.text.substring(1):hidden.text;
    final value=hasGuard?TextEditingValue(text:text,selection:TextSelection(baseOffset:math.max(0,hidden.selection.baseOffset-1),extentOffset:math.max(0,hidden.selection.extentOffset-1))):hidden;
    if(render?.flow?.hiddenTasks.isNotEmpty==true){
      if(text!=previous){
        final selection=qController.selection;
        final removed=math.max(0,previous.length-text.length);
        final start=math.min(selection.start,value.selection.start);
        if(revealTaskRange(start,math.max(selection.end,start+removed-1))){pull();return;}
      }else if(value.selection.isValid){
        revealTaskRange(value.selection.start,value.selection.end);
      }
    }
    syncing=true;try{
      if(imeListGuard&&!hasGuard&&text==previous&&value.selection.isCollapsed&&value.selection.extentOffset==0&&spatialRemoveFirstListMarker(qController)){/* first-line marker backspaced */}
      else if(text!=previous&&spatialAutoOrderedList(qController,previous,value,continuesParagraph:widget.continuesParagraph)){/* typed list shortcut */}
      else if(text!=previous&&spatialListKey(qController,previous,value)){/* block edit handled */}else if(text!=previous){var start=0;while(start<text.length&&start<previous.length&&text.codeUnitAt(start)==previous.codeUnitAt(start))start++;var a=previous.length,b=text.length;while(a>start&&b>start&&previous.codeUnitAt(a-1)==text.codeUnitAt(b-1)){a--;b--;}
      // Keep surrogate pairs intact at replacement boundaries.
      if(start>0&&start<previous.length&&previous.codeUnitAt(start)>=0xdc00&&previous.codeUnitAt(start)<=0xdfff)start--;
      qController.replaceText(start,a-start,text.substring(start,b),bounded(value.selection,text.length));
    }else if(value.selection.isValid){qController.updateSelection(bounded(value.selection,text.length),q.ChangeSource.local);}
    previous=source;
  }finally{syncing=false;}pull();if(mounted)setState((){});queueOverlay();revealCaret();}
  void selectAt(Offset global,{bool extend=false}){if(extend&&widget.onDocumentDrag?.call(global,selectionAnchor??qController.selection.baseOffset,null)==true){queueOverlay();return;}final r=render;if(r==null)return;final p=r.globalToLocal(global);if(r.hitsObject(p)&&!extend)return;if(!extend){menuVisible=false;removeOverlay();}final at=r.hitText(p).clamp(0,source.length).toInt();widget.onTextTap?.call();qController.updateSelection(bounded(TextSelection(baseOffset:extend?selectionAnchor??at:at,extentOffset:at),source.length),q.ChangeSource.local);widget.focus.requestFocus();keyboardKey.currentState?.requestKeyboard();}
  Future<void> menu(Offset global)async{menuVisible=false;selectionOverlay?.markNeedsBuild();final r=render;if(r==null||r.hitsObject(r.globalToLocal(global)))return;final at=r.hitText(r.globalToLocal(global));final text=source;var a=at,b=at;while(a>0&&!RegExp(r'\s|\uFFFC').hasMatch(text[a-1])){a--;}while(b<text.length&&!RegExp(r'\s|\uFFFC').hasMatch(text[b])){b++;}selectionAnchor=a;widget.onTextTap?.call();qController.updateSelection(TextSelection(baseOffset:a,extentOffset:b),q.ChangeSource.local);widget.focus.requestFocus();}
  void clipboardMenu(Offset global){widget.onDocumentDragEnd?.call();if(!mounted||selectionAnchor==null)return;selectionAnchor=null;menuVisible=true;queueOverlay();selectionOverlay?.markNeedsBuild();}
  Future<void> clipboardAction(String action)async{if(await widget.onDocumentClipboard?.call(action)==true){if(mounted){menuVisible=action=='all'&&!Platform.isWindows;queueOverlay();selectionOverlay?.markNeedsBuild();}return;}menuVisible=action=='all'&&!Platform.isWindows;selectionOverlay?.markNeedsBuild();final s=bounded(qController.selection,source.length);if(action=='all'){qController.updateSelection(TextSelection(baseOffset:0,extentOffset:source.length),q.ChangeSource.local);}else if(action=='paste'){if(await widget.pasteTables?.call()==true)return;final clip=await Clipboard.getData(Clipboard.kTextPlain);if(mounted&&clip?.text!=null){final t=clip!.text!;qController.replaceText(s.start,s.end-s.start,t,TextSelection.collapsed(offset:s.start+t.length));}}else{await Clipboard.setData(ClipboardData(text:source.substring(s.start,s.end).replaceAll('\uFFFC','')));if(action=='cut'&&mounted)qController.replaceText(s.start,s.end-s.start,'',TextSelection.collapsed(offset:s.start));}if(mounted){widget.focus.requestFocus();queueOverlay();}}
  Future<void> secondaryMenu(Offset global)async{
    final r=render;if(r==null||r.hitsObject(r.globalToLocal(global)))return;
    final at=r.hitText(r.globalToLocal(global)).clamp(0,source.length).toInt();
    final selected=widget.documentSelection??qController.selection;
    if(!selected.isValid||at<selected.start||at>selected.end){widget.onTextTap?.call();qController.updateSelection(TextSelection.collapsed(offset:at),q.ChangeSource.local);}
    widget.focus.requestFocus();menuVisible=false;removeOverlay();
    final hasSelection=widget.documentOwner||!qController.selection.isCollapsed;
    final action=await showLunaPopup<String>(context,Rect.fromLTWH(global.dx,global.dy,1,1),(c,_)=>Column(mainAxisSize:MainAxisSize.min,children:[for(final entry in [('cut','Cut',Icons.content_cut,hasSelection),('copy','Copy',Icons.content_copy,hasSelection),('paste','Paste',Icons.content_paste,true),('all','Select all',Icons.select_all,true)])ListTile(dense:true,leading:Icon(entry.$3,size:19),title:Text(entry.$2),enabled:entry.$4,onTap:entry.$4?()=>Navigator.pop(c,entry.$1):null)]),width:210,focusMenu:true);
    if(mounted){widget.focus.requestFocus();if(action!=null)await clipboardAction(action);}
  }
  Widget clipboardKeys(Widget child)=>Platform.isWindows?CallbackShortcuts(bindings:{
    const SingleActivator(LogicalKeyboardKey.keyA,control:true):()=>clipboardAction('all'),
    const SingleActivator(LogicalKeyboardKey.keyC,control:true):()=>clipboardAction('copy'),
    const SingleActivator(LogicalKeyboardKey.keyX,control:true):()=>clipboardAction('cut'),
    const SingleActivator(LogicalKeyboardKey.keyV,control:true):()=>clipboardAction('paste'),
  },child:child):child;
  @override void dispose(){removeOverlay();WidgetsBinding.instance.removeObserver(this);qController.removeListener(modelChanged);widget.focus.removeListener(focusChanged);input.removeListener(push);input.dispose();super.dispose();}
  void reportMeasurement(){if(widget.onMeasured==null)return;WidgetsBinding.instance.addPostFrameCallback((_){if(!mounted)return;final r=render;if(r==null)return;final measured={for(final e in r.rects.entries)e.key:e.value.size};final old=lastMeasured;if(old!=null&&old.length==measured.length&&measured.entries.every((e)=>old[e.key]==e.value))return;lastMeasured=measured;widget.onMeasured?.call(measured);});}
  @override Widget build(BuildContext context){super.build(context);return LayoutBuilder(builder:(ctx,b){reportMeasurement();queueOverlay();final style=documentTextStyle(DefaultTextStyle.of(ctx).style.color??Theme.of(ctx).colorScheme.onSurface);final color=Theme.of(ctx).colorScheme.primary;final attrs={for(final e in qController.getSelectionStyle().attributes.entries)e.key:e.value.value};final caretStyle=widget.editable?_style(style,attrs,attrs):null;final delta=qController.document.toDelta().toJson();if(widget.preferences!=null&&delta.any((op)=>['checked','unchecked'].contains(op['attributes']?['list']))){
      final keys=widget.groupKeys??ChecklistSummary(delta,false).keys;
      delta[0]={...delta.first,'_view':{'keep':pref('tasksKeep'),'totals':widget.groupCounts,'owners':widget.groupOwners,'keys':keys,
        for(final (i,key) in keys.indexed)'$i':pref('${widget.taskKey}-$key')}};
    }
    WidgetsBinding.instance.addPostFrameCallback((_){
      if(!mounted)return;
      final next=render?.flow?.handles??<_Handle>[];
      if(!listEquals(handles,next))setState((){handles=[...next];});
    });
    final objects=spatialObjects(widget.page,delta);return Stack(children:[GestureDetector(behavior:HitTestBehavior.translucent,onTapUp:widget.editable?(d)=>selectAt(d.globalPosition):null,onLongPressStart:widget.editable?(d)=>menu(d.globalPosition):null,onLongPressMoveUpdate:widget.editable?(d){selectAt(d.globalPosition,extend:true);if(!widget.documentOwner)widget.onDragEdge?.call(d.globalPosition);}:null,onLongPressEnd:widget.editable?(d)=>clipboardMenu(d.globalPosition):null,onLongPressCancel:widget.editable?(){widget.onDocumentDragEnd?.call();selectionAnchor=null;}:null,onSecondaryTapUp:widget.editable?(d){if(Platform.isWindows){secondaryMenu(d.globalPosition);}else{menu(d.globalPosition);clipboardMenu(d.globalPosition);}}:null,child:GestureDetector(supportedDevices:const {PointerDeviceKind.mouse},behavior:HitTestBehavior.deferToChild,onPanStart:widget.editable?(d){final r=render;if(r==null||r.hitsObject(r.globalToLocal(d.globalPosition)))return;selectAt(d.globalPosition);selectionAnchor=qController.selection.extentOffset;}:null,onPanUpdate:widget.editable?(d){if(selectionAnchor!=null){selectAt(d.globalPosition,extend:true);if(!widget.documentOwner)widget.onDragEdge?.call(d.globalPosition);}}:null,onPanEnd:widget.editable?(_){widget.onDocumentDragEnd?.call();selectionAnchor=null;menuVisible=!Platform.isWindows;queueOverlay();}:null,onPanCancel:(){widget.onDocumentDragEnd?.call();selectionAnchor=null;},child:ClipRect(child:_SpatialCanvas(key:widget.surfaceKey,delta:delta,objects:objects,style:style,direction:Directionality.of(ctx),selection:widget.editable?(widget.documentSelection??qController.selection):const TextSelection.collapsed(offset:-1),showCursor:widget.editable&&widget.showCursor&&widget.focus.hasFocus&&widget.documentSelection==null,cursorColor:color,caretStyle:caretStyle,minHeight:widget.minHeight,detailScale:widget.detailScale,paintRegion:widget.paintRegion,orderedSeed:widget.orderedSeed,continuesParagraph:widget.continuesParagraph,children:[for(final object in objects)KeyedSubtree(key:ValueKey(object.id),child:_FitSpatialFrame(maxHeight:widget.minHeight,child:widget.attachment(object.id,b.maxWidth)))])))),for(final h in handles)control(h),if(widget.editable)Positioned(top:0,left:0,width:math.min(200.0,b.maxWidth),height:24,child:IgnorePointer(child:ExcludeSemantics(child:Opacity(opacity:0,child:_KeepImeScrollLocal(child:clipboardKeys(EditableText(key:keyboardKey,controller:input,focusNode:widget.focus,style:style,cursorColor:color,backgroundCursorColor:Colors.transparent,keyboardType:TextInputType.multiline,maxLines:null,showCursor:false,enableInteractiveSelection:false,scrollPadding:EdgeInsets.zero))))))) ]);});}
}

/// Keep large objects inside one sheet without truncating their contents.
class _FitSpatialFrame extends SingleChildRenderObjectWidget {
  const _FitSpatialFrame({required this.maxHeight,required super.child});final double maxHeight;
  @override _FitFrameRender createRenderObject(BuildContext context)=>_FitFrameRender(maxHeight);
  @override void updateRenderObject(BuildContext context,_FitFrameRender renderObject){renderObject.limit=maxHeight;}
}
class _FitFrameRender extends RenderProxyBox {
  _FitFrameRender(this._limit);double _limit;double scale=1;
  set limit(double v){if(v==_limit)return;_limit=v;markNeedsLayout();}
  @override void performLayout(){if(child==null){size=constraints.smallest;return;}child!.layout(BoxConstraints(maxWidth:constraints.maxWidth),parentUsesSize:true);scale=math.min(1.0,math.max(1.0,_limit)/math.max(1.0,child!.size.height));size=constraints.constrain(child!.size*scale);}
  Matrix4 get transform=>Matrix4.diagonal3Values(scale,scale,1);
  @override void paint(PaintingContext context,Offset offset){if(child==null)return;if(scale==1){context.paintChild(child!,offset);}else{context.pushTransform(needsCompositing,offset,transform,(ctx,at)=>ctx.paintChild(child!,at));}}
  @override bool hitTestChildren(BoxHitTestResult result,{required Offset position})=>child!=null&&result.addWithPaintTransform(transform:transform,position:position,hitTest:(r,p)=>child!.hitTest(r,position:p));
  @override void applyPaintTransform(RenderBox child,Matrix4 matrix){matrix.multiply(transform);}
}
