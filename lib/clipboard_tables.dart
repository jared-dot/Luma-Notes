import 'dart:math' as math;
import 'package:html/parser.dart' as html;
import 'package:html/dom.dart' as dom;
import 'package:flutter/material.dart';

/// Clipboard cells are normalized to the same rows and optional styles used by
/// Luna's own table editor. No foreign table widgets or HTML are persisted.
class ClipboardTable {
  ClipboardTable(this.rows,this.styles);
  final List<List<String>> rows;
  final List<List<Map<String,dynamic>>> styles;
}
class ClipboardPart {
  ClipboardPart.text(this.text):table=null;
  ClipboardPart.table(this.table):text=null;
  final String? text; final ClipboardTable? table;
}
int? _color(String? value){
  if(value==null)return null; final v=value.trim().toLowerCase();
  if(v.startsWith('#')){var s=v.substring(1);if(s.length==3)s=s.split('').map((c)=>'$c$c').join();if(s.length==6){final n=int.tryParse(s,radix:16);if(n!=null)return 0xff000000|n;}}
  final rgb=RegExp(r'^rgb\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*\)$').firstMatch(v);
  if(rgb!=null){final nums=[for(var i=1;i<=3;i++)int.parse(rgb.group(i)!).clamp(0,255).toInt()];return 0xff000000|(nums[0]<<16)|(nums[1]<<8)|nums[2];}
  return const {'black':0xff000000,'white':0xffffffff,'red':0xffff0000,'blue':0xff0000ff,'green':0xff008000,'yellow':0xffffff00,'gray':0xff808080,'grey':0xff808080}[v];
}
Map<String,dynamic> _style(dom.Element cell,{bool uniform=true}){
  final out=<String,dynamic>{};
  void apply(dom.Element e){
    final tag=e.localName;
    if(tag=='th'||tag=='b'||tag=='strong')out['bold']=true;
    if(tag=='i'||tag=='em')out['italic']=true;
    if(tag=='u')out['underline']=true;
    if(tag=='s'||tag=='strike'||tag=='del')out['strike']=true;
    final css=<String,String>{};for(final part in (e.attributes['style']??'').split(';')){final split=part.indexOf(':');if(split>0)css[part.substring(0,split).trim().toLowerCase()]=part.substring(split+1).trim().toLowerCase();}
    final weight=css['font-weight'];if(weight!=null)out['bold']=weight=='bold'||(int.tryParse(weight)??0)>=600;
    if(css['font-style']!=null)out['italic']=css['font-style']=='italic';
    final decoration=css['text-decoration'];if(decoration!=null){out['underline']=decoration.contains('underline');out['strike']=decoration.contains('line-through');}
    final color=_color(css['color']??e.attributes['color']);if(color!=null)out['color']=color;
    final bg=_color(css['background-color']??e.attributes['bgcolor']);if(bg!=null)out['background']=bg;
    final align=css['text-align']??e.attributes['align'];if(['left','center','right','justify'].contains(align))out['align']=align;
    final size=RegExp(r'^(\d+(?:\.\d+)?)(px|pt)$').firstMatch(css['font-size']??'');if(size!=null)out['size']=(double.parse(size.group(1)!)*(size.group(2)=='pt'?4/3:1)).clamp(8.0,72.0);
    final family=css['font-family'];if(family!=null&&family.isNotEmpty)out['font']=family.split(',').first.replaceAll(RegExp('["\u0027]'),'').trim();
  }
  final ancestors=<dom.Element>[];for(dom.Element? p=cell;p!=null;p=p.parent){ancestors.add(p);if(p.localName=='table')break;}
  for(final e in ancestors.reversed){apply(e);}
  // Uniform nested formatting (e.g. a whole cell wrapped in <b>) is retained.
  if(uniform){var e=cell;while(e.children.length==1&&e.children.first.text.trim()==e.text.trim()){e=e.children.first;apply(e);}}
  return out;
}
/// Keep inline styling as ranges inside the same native Luna cell, rather than
/// converting the cell into a nested editor or losing mixed bold/color runs.
(String,List<Map<String,dynamic>>) _cellContent(dom.Element cell){
  final buffer=StringBuffer();final runs=<Map<String,dynamic>>[];
  void append(String value,Map<String,dynamic> style){if(value.isEmpty)return;final start=buffer.length;buffer.write(value);runs.add({'start':start,'end':buffer.length,'style':style});}
  void walk(dom.Node node,dom.Element parent){
    if(node is dom.Text){append(node.text.replaceAll(RegExp(r'[\t\r\n ]+'),' ').replaceAll('\u00a0',' '),_style(parent,uniform:false));return;}
    if(node is! dom.Element)return;final tag=node.localName;if(tag=='script'||tag=='style')return;
    if(tag=='br'){append('\n',_style(parent,uniform:false));return;}
    for(final child in node.nodes){walk(child,node);}if(['p','div','li'].contains(tag)&&buffer.isNotEmpty&&!buffer.toString().endsWith('\n'))append('\n',_style(node,uniform:false));
  }
  for(final child in cell.nodes){walk(child,cell);}final all=buffer.toString();final text=all.trim();final leading=all.length-all.trimLeft().length;
  return (text,[for(final run in runs)if((run['end'] as int)>leading&&(run['start'] as int)<leading+text.length){'start':math.max(0,(run['start'] as int)-leading),'end':math.min(text.length,(run['end'] as int)-leading),'style':run['style']}]);
}
ClipboardTable? _table(dom.Element table){
  final rows=<List<String>>[],styles=<List<Map<String,dynamic>>>[];
  final occupied=<int,int>{};
  for(final tr in table.querySelectorAll('tr')){
    dom.Element? owner=tr.parent;while(owner!=null&&owner.localName!='table'){owner=owner.parent;}if(owner!=table)continue;
    if(rows.length>=200)return null;
    final row=<String>[],style=<Map<String,dynamic>>[];var col=0;
    void blank(){row.add('');style.add({});col++;}
    for(final cell in tr.children.where((e)=>e.localName=='td'||e.localName=='th')){
      while((occupied[col]??0)>rows.length){blank();}
      final span=(int.tryParse(cell.attributes['colspan']??'1')??1).clamp(1,50).toInt();
      final down=(int.tryParse(cell.attributes['rowspan']??'1')??1).clamp(1,200).toInt();
      if(col+span>50)return null;
      final content=_cellContent(cell);final format=_style(cell);if(content.$2.isNotEmpty)format['runs']=content.$2;
      row.add(content.$1);style.add(format);
      if(down>1)for(var j=0;j<span;j++){occupied[col+j]=rows.length+down;}
      col++;for(var j=1;j<span;j++){blank();}
    }
    while((occupied[col]??0)>rows.length){blank();}
    if(row.isNotEmpty){rows.add(row);styles.add(style);}
  }
  if(rows.isEmpty)return null;
  final n=rows.map((r)=>r.length).reduce(math.max);
  for(var i=0;i<rows.length;i++){while(rows[i].length<n){rows[i].add('');styles[i].add({});}}
  return ClipboardTable(rows,styles);
}
/// Preserve surrounding text order when the clipboard contains a mixed HTML fragment.
List<ClipboardPart> parseClipboardTables(String? markup,String? plain,{bool explicit=false}){
  if(markup!=null&&markup.length<=2*1024*1024&&markup.toLowerCase().contains('<table')){
    final fragment=html.parseFragment(markup);final parts=<ClipboardPart>[];var buffer=StringBuffer();var found=false,invalid=false;
    void flush(){final s=buffer.toString();if(s.trim().isNotEmpty)parts.add(ClipboardPart.text(s));buffer=StringBuffer();}
    void visit(dom.Node node){if(node is dom.Text){buffer.write(node.text);return;}if(node is! dom.Element){for(final child in node.nodes){visit(child);}return;}final tag=node.localName;if(tag=='script'||tag=='style')return;if(tag=='table'){flush();final parsed=_table(node);if(parsed==null){invalid=true;return;}parts.add(ClipboardPart.table(parsed));found=true;return;}if(tag=='br'){buffer.writeln();return;}for(final child in node.nodes){visit(child);}if(['p','div','li','h1','h2','h3','h4'].contains(tag))buffer.writeln();}
    visit(fragment);flush();if(found&&!invalid)return parts;if(invalid)return [];
  }
  if(plain==null||plain.length>2*1024*1024||!plain.contains('\t'))return [];
  final lines=plain.replaceAll('\r\n','\n').replaceAll('\r','\n').replaceFirst(RegExp(r'\n$'),'').split('\n');
  if(lines.length<(explicit?1:2)||lines.length>200)return [];
  final rows=lines.map((l)=>l.split('\t')).toList();final count=rows.first.length;
  if(count<2||count>50||rows.any((r)=>r.length!=count))return [];
  return [ClipboardPart.table(ClipboardTable(rows,[for(final row in rows)[for(final _ in row)<String,dynamic>{}]]))];
}
Map<String,dynamic> cellFormatting(Map item,int row,int col){final styles=item['cellStyles'];if(styles is List&&row<styles.length&&styles[row] is List&&col<(styles[row] as List).length){final v=styles[row][col];if(v is Map)return Map<String,dynamic>.from(v);}return {};}
TextStyle clipboardCellStyle(Map style)=>TextStyle(fontWeight:style['bold']==true?FontWeight.bold:null,fontStyle:style['italic']==true?FontStyle.italic:null,decoration:TextDecoration.combine([if(style['underline']==true)TextDecoration.underline,if(style['strike']==true)TextDecoration.lineThrough]),color:style['color'] is int?Color(style['color'] as int):style['background'] is int?(Color(style['background'] as int).computeLuminance()>.45?Colors.black:Colors.white):null,fontSize:(style['size'] as num?)?.toDouble(),fontFamily:style['font'] as String?);
TextAlign clipboardCellAlign(Map style)=>switch(style['align']){'center'=>TextAlign.center,'right'=>TextAlign.right,'justify'=>TextAlign.justify,_=>TextAlign.start};
Color? clipboardCellBackground(Map style)=>style['background'] is int?Color(style['background'] as int):null;

List<Map<String,dynamic>> cellRuns(Map format)=>[for(final run in format['runs'] as List? ?? [])if(run is Map&&run['start'] is int&&run['end'] is int&&run['style'] is Map)Map<String,dynamic>.from(run)];
TextSpan styledCellSpan(String text,Map format,{TextStyle? base,TextRange? composing}){
  final runs=cellRuns(format);final cuts=<int>{0,text.length};
  for(final r in runs){cuts.add((r['start'] as int).clamp(0,text.length).toInt());cuts.add((r['end'] as int).clamp(0,text.length).toInt());}
  if(composing!=null&&composing.isValid&&composing.start>=0&&composing.end<=text.length){cuts.add(composing.start);cuts.add(composing.end);}
  final points=cuts.toList()..sort();final children=<TextSpan>[];
  for(var i=0;i+1<points.length;i++){final start=points[i],end=points[i+1];final run=runs.where((r)=>(r['start'] as int)<=start&&(r['end'] as int)>=end).firstOrNull;var style=run==null?clipboardCellStyle(format):clipboardCellStyle(run['style'] as Map);
    if(composing!=null&&composing.isValid&&start>=composing.start&&end<=composing.end)style=style.merge(const TextStyle(decoration:TextDecoration.underline));
    children.add(TextSpan(text:text.substring(start,end),style:style));}
  return TextSpan(style:base,children:children);
}
/// Preserve the styling on unaffected ranges when typing inside a pasted cell.
List<Map<String,dynamic>> editCellRuns(String previous,String next,List<Map<String,dynamic>> old){
  if(old.isEmpty||previous==next)return old;
  var prefix=0,suffix=0;while(prefix<math.min(previous.length,next.length)&&previous.codeUnitAt(prefix)==next.codeUnitAt(prefix)){prefix++;}
  while(suffix<previous.length-prefix&&suffix<next.length-prefix&&previous.codeUnitAt(previous.length-1-suffix)==next.codeUnitAt(next.length-1-suffix)){suffix++;}
  final previousEnd=previous.length-suffix,nextEnd=next.length-suffix,shift=nextEnd-previousEnd;
  final result=<Map<String,dynamic>>[];
  for(final r in old){final a=r['start'] as int,b=r['end'] as int;if(a<prefix){result.add({'start':a,'end':math.min(b,prefix),'style':r['style']});}}
  if(nextEnd>prefix){final inherited=old.where((r)=>(r['start'] as int)<prefix&&(r['end'] as int)>=prefix).lastOrNull??old.where((r)=>(r['start'] as int)<=prefix&&(r['end'] as int)>prefix).firstOrNull;if(inherited!=null)result.add({'start':prefix,'end':nextEnd,'style':inherited['style']});}
  for(final r in old){final a=r['start'] as int,b=r['end'] as int;if(b>previousEnd){result.add({'start':math.max(a,previousEnd)+shift,'end':b+shift,'style':r['style']});}}
  return result;
}
class _StyledCellController extends TextEditingController{
  _StyledCellController(String text,Map<String,dynamic> style):format=Map<String,dynamic>.from(style),previous=text,super(text:text){addListener(_update);}
  final Map<String,dynamic> format;String previous;
  void _update(){if(previous==text)return;format['runs']=editCellRuns(previous,text,cellRuns(format));previous=text;}
  @override TextSpan buildTextSpan({required BuildContext context,TextStyle? style,required bool withComposing})=>styledCellSpan(text,format,base:style,composing:withComposing?value.composing:null);
}
class LunaTableCell extends StatefulWidget{
  const LunaTableCell({super.key,required this.text,required this.format,required this.readOnly,required this.onTap,required this.onChanged});
  final String text;final Map<String,dynamic> format;final bool readOnly;final VoidCallback onTap;final void Function(String,Map<String,dynamic>) onChanged;
  @override State<LunaTableCell> createState()=>_LunaTableCellState();
}
class _LunaTableCellState extends State<LunaTableCell>{
  late final _StyledCellController controller;
  @override void initState(){super.initState();controller=_StyledCellController(widget.text,widget.format);}
  @override void dispose(){controller.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>TextFormField(controller:controller,style:clipboardCellStyle(widget.format),textAlign:clipboardCellAlign(widget.format),readOnly:widget.readOnly,maxLines:null,decoration:const InputDecoration(border:InputBorder.none,isDense:true),onTap:widget.onTap,onChanged:(v)=>widget.onChanged(v,Map<String,dynamic>.from(controller.format)));
}
