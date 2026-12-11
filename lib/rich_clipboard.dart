import 'dart:io';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:html/parser.dart' as html;
import 'package:html/dom.dart' as dom;

/// Android writes an ordinary HTML clipboard item (not a process-local
/// plain-text match). A bounded insert-only Delta preserves exact list state.
const _channel=MethodChannel('luna/clipboard');
const _limit=1024*1024;
const _escape=HtmlEscape(HtmlEscapeMode.attribute);
const _textEscape=HtmlEscape(HtmlEscapeMode.element);
const _inline={'bold','italic','underline','strike','color','background','size','font'};
Map<String,dynamic> _attrs(Object? value){
  if(value is! Map)return {};
  final out=<String,dynamic>{};
  for(final key in _inline){final v=value[key];if(v is bool||v is String&&v.length<128||v is num&&v.isFinite)out[key]=v;}
  final list=value['list'];if(['ordered','bullet','checked','unchecked'].contains(list))out['list']=list;
  final indent=value['indent'];if(indent is num&&indent.isFinite)out['indent']=indent.toInt().clamp(0,8).toInt();
  final align=value['align'];if(['left','right','center','justify'].contains(align))out['align']=align;
  final heading=value['header'];if(heading is int&&heading>=1&&heading<=6)out['header']=heading;
  return out;
}
String richClipboardHtml(Delta delta,String token){
  final json=jsonEncode(delta.toJson());
  final encoded=base64Url.encode(utf8.encode(json));
  final content=StringBuffer(),line=StringBuffer();String? listType;
  void flush(Map attrs){
    final kind=attrs['list'];final next=kind=='ordered'?'ol':kind!=null?'ul':null;
    if(next!=listType){if(listType!=null)content.write('</$listType>');listType=next;if(next!=null)content.write('<$next>');}
    final text=line.isEmpty?'&nbsp;':line.toString();line.clear();
    if(next==null){content.write('<p>$text</p>');}else{final check=kind=='checked'?' data-checked="true"':kind=='unchecked'?' data-checked="false"':'';content.write('<li$check>$text</li>');}
  }
  for(final op in delta.toJson()){final value=op['insert'];if(value is! String)continue;final attrs=_attrs(op['attributes']);final parts=value.split('\n');for(var i=0;i<parts.length;i++){var text=_textEscape.convert(parts[i]);for(final pair in [('bold','strong'),('italic','em'),('underline','u'),('strike','s')]){if(attrs[pair.$1]==true)text='<${pair.$2}>$text</${pair.$2}>'; }line.write(text);if(i<parts.length-1)flush(attrs);}}
  if(line.isNotEmpty)flush({});if(listType!=null)content.write('</$listType>');
  return '<div data-luna-copy="${_escape.convert(token)}"${encoded.length<=_limit?' data-luna-delta="${_escape.convert(encoded)}"':''}>$content</div>';
}
({Delta delta,String? token})? parseRichClipboard(String? markup){
  if(markup==null||markup.length>2*_limit||markup.toLowerCase().contains('<table'))return null;
  final root=html.parseFragment(markup);final own=root.querySelector('[data-luna-delta]');
  if(own!=null){try{final encoded=own.attributes['data-luna-delta']!;if(encoded.length>_limit)return null;final raw=jsonDecode(utf8.decode(base64Url.decode(encoded))) as List;final delta=Delta();for(final op in raw){if(op is! Map||op['insert'] is! String)return null;final attrs=_attrs(op['attributes']);delta.insert(op['insert'],attrs.isEmpty?null:attrs);}return (delta:delta,token:own.attributes['data-luna-copy']);}catch(_){return null;}}
  if(root.querySelector('ol,ul,b,strong,i,em,u,s,del,p,h1,h2,h3')==null)return null;
  final out=Delta();
  void inline(dom.Node node,Map<String,dynamic> attrs){if(node is dom.Text){final t=node.text.replaceAll(RegExp(r'[\r\n\t ]+'),' ');if(t.isNotEmpty)out.insert(t,attrs.isEmpty?null:attrs);return;}if(node is! dom.Element)return;final tag=node.localName;if(['script','style','ol','ul'].contains(tag))return;final a={...attrs};if(tag=='b'||tag=='strong')a['bold']=true;if(tag=='i'||tag=='em')a['italic']=true;if(tag=='u')a['underline']=true;if(tag=='s'||tag=='del')a['strike']=true;if(tag=='br'){out.insert(' ');return;}for(final child in node.nodes){inline(child,a);}}
  void walk(dom.Node node,int depth){if(node is dom.Text){if(node.text.trim().isNotEmpty)out.insert(node.text.trim());return;}if(node is dom.Element){final tag=node.localName;if(tag=='script'||tag=='style')return;if(tag=='ol'||tag=='ul'){for(final li in node.children.where((e)=>e.localName=='li')){for(final child in li.nodes){inline(child,{});}final checked=li.attributes['data-checked'];out.insert('\n',{'list':checked=='true'?'checked':checked=='false'?'unchecked':tag=='ol'?'ordered':'bullet',if(depth>0)'indent':depth.clamp(0,8).toInt()});for(final nested in li.children.where((e)=>e.localName=='ol'||e.localName=='ul')){walk(nested,depth+1);}}return;}if(['p','div','h1','h2','h3'].contains(tag)&&node.querySelector('ol,ul')==null){inline(node,{});out.insert('\n');return;}}for(final child in node.nodes){walk(child,depth);}}
  walk(root,0);return out.isEmpty?null:(delta:out,token:null);
}
Future<Map<String,dynamic>?> readClipboardPayload()async{
  for(var attempt=0;attempt<(Platform.isWindows?4:1);attempt++){
    try{return await _channel.invokeMapMethod<String,dynamic>('read');}
    on PlatformException catch(e){if(e.code!='CLIPBOARD'||!Platform.isWindows)return null;}
    catch(_){return null;}
    await Future<void>.delayed(Duration(milliseconds:15*(attempt+1)));
  }return null;
}
Future<void> writeRichClipboard(String text,Delta delta,String token)async{
  final markup=richClipboardHtml(delta,token);
  if(markup.length<=2*_limit){for(var attempt=0;attempt<(Platform.isWindows?4:1);attempt++){
    try{if(await _channel.invokeMethod<bool>('write',{'text':text,'html':markup})==true)return;break;}
    on PlatformException catch(e){if(e.code!='CLIPBOARD'||!Platform.isWindows)break;}
    catch(_){break;}
    await Future<void>.delayed(Duration(milliseconds:15*(attempt+1)));
  }}
  await Clipboard.setData(ClipboardData(text:text));
}
Future<({Delta delta,String? token})?> readRichClipboard()async{try{final data=await readClipboardPayload();return parseRichClipboard(data?['html'] as String?);}catch(_){return null;}}
