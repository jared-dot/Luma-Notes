import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'attachment_layout.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'model.dart';
import 'spatial_editor.dart';

/// Split insert-only Quill deltas in UTF-16 document coordinates, retaining
/// inline and paragraph attributes. Attachment anchors are atomic units.
List<dynamic> flowSlice(List delta,int start,int end){
  final out=<dynamic>[];var at=0;
  for(final op in delta){final v=op['insert'];final n=v is String?v.length:1;
    final a=math.max(start,at),b=math.min(end,at+n);
    if(a<b){out.add({...Map<String,dynamic>.from(op as Map),'insert':v is String?v.substring(a-at,b-at):copyJsonValue(v)});}
    at+=n;if(at>=end)break;
  }return out;
}
int flowLength(List d)=>d.fold<int>(0,(n,op)=>n+(op['insert'] is String?(op['insert'] as String).length:1));
List canonicalFlow(List delta){final out=Delta();for(final op in delta){out.insert(op['insert'],(op['attributes'] as Map?)?.cast<String,dynamic>());}return out.toJson();}
class FlowParts {
  FlowParts(this.anchors,this.text,this.textOffset);
  final List<dynamic> anchors,text;final int textOffset;
}
/// Floating objects belong to the physical page, not the flowing paragraph.
/// Keep their private newlines out of the text stream.
FlowParts flowParts(List delta,{int caret=0,bool joined=false,Set<String> flowingIds=const {}}){
  final anchors=<dynamic>[],text=<dynamic>[];var skipNewline=false,offset=0,logical=0;
  for(final raw in delta){final op=Map<String,dynamic>.from(raw as Map);final v=op['insert'];
    if(lunaAnchorId(v)!=null&&!flowingIds.contains(lunaAnchorId(v))){anchors.add(op);anchors.add({'insert':'\n'});skipNewline=true;offset++;continue;}
    if(v is String){var cut=0;if(skipNewline&&v.startsWith('\n'))cut=1;skipNewline=false;
      final s=v.substring(cut);if(s.isNotEmpty)text.add({...op,'insert':s});
      logical+=math.max(0,math.min(v.length,caret-offset)-cut);offset+=v.length;
    }else{skipNewline=false;text.add(op);if(caret>offset)logical++;offset++;}
  }
  final len=flowLength(text);final s=deltaLayoutText(text);
  // The synthetic paragraph terminator on a split page is not document text.
  if((joined||(s=='\n'&&text.every((op)=>(op['attributes'] as Map? ?? const {}).isEmpty)))&&s.endsWith('\n'))return FlowParts(anchors,flowSlice(text,0,len-1),math.min(logical,len-1));
  return FlowParts(anchors,text,math.min(logical,len));
}
List<dynamic> terminateFlow(List delta,{Map? paragraph})=>[...delta,if(!deltaLayoutText(delta).endsWith('\n')){'insert':'\n',if(paragraph!=null&&paragraph.isNotEmpty)'attributes':paragraph}];
Map? paragraphAt(List delta,int offset){var at=0;for(final op in delta){final s=op['insert'];if(s is String){if(at+s.length>offset&&s.indexOf('\n',math.max(0,offset-at))>=0)return op['attributes'] as Map?;at+=s.length;}else{at++;}}return null;}

int atomicFlowBoundary(List delta,int fit){
  final text=deltaLayoutText(delta);var offset=0;
  for(final op in delta){final v=op['insert'];if(lunaAnchorId(v)!=null&&fit==offset+1&&fit<text.length&&text[fit]=='\n')return offset;offset+=v is String?v.length:1;}
  return fit;
}

/// Resolve one flow frame at a time using preceding obstacles; this prevents
/// later frames from being positioned above earlier paragraphs.
Rect flowFrameRect(List delta,int anchor,Size frame,double width,double height,List<Rect> obstacles,TextStyle style,TextDirection direction,{double x=.5,int orderedSeed=0,bool continuesParagraph=false}){
  final layout=SpatialTextLayout(terminateFlow(flowSlice(delta,0,anchor)),style,direction,orderedSeed:orderedSeed,continuesParagraph:continuesParagraph);
  try{layout.layout(width,obstacles,maxHeight:height+frame.height+100);final y=anchor==0?0.0:layout.fragments.isEmpty?0.0:layout.fragments.last.bounds.bottom;
    return spatialPlace(width,frame,Offset(x.clamp(0.0,1.0).toDouble()*math.max(0.0,width-frame.width),y),obstacles);
  }finally{layout.dispose();}
}

/// Last fully visible line determines the split. The real layout engine is
/// reused, so wraps around actual floating frames affect pagination too.
int fitFlowText(List delta,double width,double height,List<Rect> rects,TextStyle style,TextDirection direction,{int orderedSeed=0,bool continuesParagraph=false}){
  if(delta.isEmpty)return 0;final length=flowLength(delta);
  final layout=SpatialTextLayout(terminateFlow(delta),style,direction,orderedSeed:orderedSeed,continuesParagraph:continuesParagraph);
  try{layout.layout(width,rects,maxHeight:height);for(final f in layout.fragments){if(f.bounds.bottom>height+.01){return f.start.clamp(0,length).toInt();}}return (layout.overflowOffset??length).clamp(0,length).toInt();}finally{layout.dispose();}
}

/// Bounded chronological snapshots. JSON strings (including attachments)
/// are immutable; page snapshots reuse unchanged pages across transactions.
class DocumentTimeline {
  DocumentTimeline(List pages,int index):_current=_frame(pages,index,null);
  DocumentTimeline.fromSnapshot(List pages,int index):_current=(pages.cast<dynamic>(),index);
  static (List<dynamic>,int) _frame(List pages,int index,List? previous){
    return ([for(var i=0;i<pages.length;i++)if(previous!=null&&i<previous.length&&jsonValuesEqual(pages[i],previous[i]))previous[i] else copyJsonValue(pages[i])],index);
  }
  (List<dynamic>,int) _current;
  final _undo=<(List<dynamic>,int)>[],_redo=<(List<dynamic>,int)>[];
  bool get canUndo=>_undo.isNotEmpty;bool get canRedo=>_redo.isNotEmpty;
  int _compound=0;
  void beginCompound(){_compound++;}
  void endCompound(List pages,int index){if(_compound==0)return;_compound--;if(_compound==0)record(pages,index);}
  void record(List pages,int index){if(_compound>0)return;if(jsonValuesEqual(pages,_current.$1))return;_undo.add(_current);if(_undo.length>40)_undo.removeAt(0);_current=_frame(pages,index,_current.$1);_redo.clear();}
  /// Pad appends immutable ink samples. Reuse the prior history frame rather
  /// than deep-copying every old graphite stroke on each pen lift.
  void recordInkAppend(List pages,int index){
    if(_compound>0)return;
    final prior=_current.$1;
    if(index<0||index>=pages.length||pages.length!=prior.length){record(pages,index);return;}
    final old=prior[index],now=pages[index];
    if(old is! Map||now is! Map||old['ink'] is! List||now['ink'] is! List){record(pages,index);return;}
    final oldInk=old['ink'] as List,newInk=now['ink'] as List;
    if(newInk.length!=oldInk.length+1||old.length!=now.length||old.keys.any((k)=>k!='ink'&&(!now.containsKey(k)||!jsonValuesEqual(old[k],now[k])))){record(pages,index);return;}
    final next=List<dynamic>.of(prior);
    next[index]={...Map<String,dynamic>.from(old),'ink':[...oldInk,copyJsonValue(newInk.last)]};
    _undo.add(_current);if(_undo.length>40)_undo.removeAt(0);_current=(next,index);_redo.clear();
  }
  void amend(List pages,int index){if(_compound>0)return;if(!jsonValuesEqual(pages,_current.$1))_current=_frame(pages,index,_current.$1);}
  (List<dynamic>,int)? step({required bool redo}){final from=redo?_redo:_undo,to=redo?_undo:_redo;if(from.isEmpty)return null;to.add(_current);_current=from.removeLast();return (copyJsonValue(_current.$1) as List<dynamic>,_current.$2);}
}

/// Use measured geometry if available, with model estimates for lazy pages.
Size estimatedFrame(Map item,String kind,double width){
  final maxW=math.max(40.0,width-32);final minW=math.min(kind=='audio'?160.0:80.0,maxW);
  final w=((item['w'] as num? ?? .85)*maxW).clamp(minW,maxW).toDouble();
  var h=(item['h'] as num? ?? 140).toDouble();
  if(kind=='tables'){final rows=item['rows'] as List? ?? [];if(rows.isNotEmpty)h=rows.length*(h/rows.length).clamp(35.0,300.0)+2;}
  return rotatedAttachmentSize(Size(w,kind=='tables'?h:h+2),kind=='images'?(item['angle'] as num? ?? 0).toDouble():0.0);
}
Size fitFrame(Size size,double width,double height){final scale=math.min(1.0,math.min(width/math.max(1.0,size.width),height/math.max(1.0,size.height)));return size*scale;}
