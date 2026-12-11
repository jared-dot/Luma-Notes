import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'attachment_layout.dart';

/// A range in physical page order, independent of lazy viewport widgets.
typedef DocumentTextPoint = ({int page, int offset});
class DocumentTextRange {
  DocumentTextRange(DocumentTextPoint a, DocumentTextPoint b)
      : start = compare(a,b)<=0?a:b, end = compare(a,b)<=0?b:a;
  final DocumentTextPoint start,end;
  static int compare(DocumentTextPoint a,DocumentTextPoint b)=>a.page==b.page?a.offset.compareTo(b.offset):a.page.compareTo(b.page);
  TextSelection? onPage(int page,int length){
    if(page<start.page||page>end.page)return null;
    final a=(page==start.page?start.offset:0).clamp(0,length).toInt();
    final b=(page==end.page?end.offset:length).clamp(a,length).toInt();
    return TextSelection(baseOffset:a,extentOffset:b);
  }
}

/// Text-only editing deliberately excludes embedded objects and their private
/// line break. Retain the mandatory Quill terminal newline on each sheet.
List<bool> documentEditableUnits(List delta){
  final source=deltaLayoutText(delta),result=List<bool>.filled(source.length,true);
  var offset=0;
  for(final op in delta){final v=op['insert'];if(v is String){offset+=v.length;}else{
    result[offset]=false;
    if(lunaAnchorId(v)!=null){
      if(offset+1<source.length&&source[offset+1]=='\n')result[offset+1]=false;
      if(offset>0&&source[offset-1]=='\n')result[offset-1]=false;
    }
    offset++;
  }}
  if(result.isNotEmpty)result[result.length-1]=false;
  return result;
}
String documentSelectedText(List delta,TextSelection range){
  final text=deltaLayoutText(delta),units=documentEditableUnits(delta),out=StringBuffer();
  for(var i=math.max(0,range.start);i<math.min(range.end,text.length);i++){if(units[i])out.write(text[i]);}
  return out.toString();
}
/// Delta edits preserve all unselected rich-text attributes and embed anchors.
Delta documentReplaceSelection(List delta,TextSelection range,{String replacement='',Delta? richReplacement,Set<String> includeObjects=const {}}){
  final units=documentEditableUnits(delta),change=Delta();
  final a=range.start.clamp(0,math.max(0,units.length-1)).toInt(),b=range.end.clamp(a,math.max(0,units.length-1)).toInt();
  for(final id in includeObjects){final at=lunaAnchorOffset(delta,id);if(at!=null&&at>=a&&at<b){units[at]=true;final text=deltaLayoutText(delta);if(at+1<b&&at+1<units.length-1&&text[at+1]=='\n')units[at+1]=true;}}
  if(a>0)change.retain(a);
  if(richReplacement!=null){for(final op in richReplacement.toList()){change.push(op);}}else if(replacement.isNotEmpty)change.insert(replacement);
  for(var i=a;i<b;i++){if(units[i]){change.delete(1);}else{change.retain(1);}}
  return change;
}

/// Copy only editable text, retaining Quill's inline and newline attributes.
Delta documentSelectedRichText(List delta,TextSelection range){
  final units=documentEditableUnits(delta),out=Delta();var offset=0;
  for(final op in delta){final value=op['insert'];if(value is! String){offset++;continue;}
    final attrs=(op['attributes'] as Map?)?.cast<String,dynamic>();
    final start=math.max(0,range.start-offset),end=math.min(value.length,range.end-offset);
    var at=start;
    while(at<end){if(!units[offset+at]){at++;continue;}var stop=at+1;while(stop<end&&units[offset+stop]){stop++;}out.insert(value.substring(at,stop),attrs);at=stop;}
    // Quill's mandatory final newline is not selectable, but its list format is.
    if(end>start&&range.end>=units.length-1&&offset+value.length==units.length&&value.endsWith('\n')&&attrs?['list']!=null&&range.start<units.length-1){out.insert('\n',attrs);}
    // A final line can be a separate newline operation.
    if(start==end&&range.end==units.length-1&&offset==units.length-1&&value=='\n'&&attrs?['list']!=null&&range.start<range.end){out.insert('\n',attrs);}
    offset+=value.length;
  }
  return out;
}
