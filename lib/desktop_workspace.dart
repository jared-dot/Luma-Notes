import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'model.dart';
import 'luna_glass.dart';

/// Width decisions are independent of open/closed animation progress, so a
/// reversal at a fixed window width never asks the editor for negative space.
double desktopPreferenceWidth(Object? value,double fallback,double min,double max) =>
    value is num && value.isFinite ? value.toDouble().clamp(min,max).toDouble() : fallback;

class DesktopPanePlan {
  const DesktopPanePlan({required this.nav,required this.list,required this.listCapacity,required this.compact,required this.browserOverlay});
  final double nav,list,listCapacity;
  final bool compact,browserOverlay;
  factory DesktopPanePlan.resolve(double width,{required double navWidth,required double listWidth,required bool showNav,required bool showList,required bool focus,required bool hasEditor,required bool browse}) {
    const editorMin=480.0,divider=6.0,rail=52.0;
    final compact=width<editorMin+220+rail+divider*2;
    final expandedFits=width>=(hasEditor?editorMin:0)+navWidth+220+divider*2;
    final nav=focus?0.0:showNav&&expandedFits?navWidth:math.min(rail,width);
    if(compact)return DesktopPanePlan(nav:nav,list:0,listCapacity:math.max(0.0,width-nav),compact:true,browserOverlay:!focus&&(!hasEditor||browse));
    final cap=math.max(220.0,math.min(listWidth,width-editorMin-divider-(nav>0?nav+divider:0)));
    return DesktopPanePlan(nav:nav,list:(!hasEditor||showList)&&!focus?cap:0,listCapacity:cap,compact:false,browserOverlay:false);
  }
}

/// Workspace actions travel through the existing Navigator's inherited scope;
/// visibility changes never replace its document route.
class DesktopWorkspaceActions extends InheritedWidget {
  const DesktopWorkspaceActions({super.key,required this.focusMode,required this.listHidden,required this.exitFocus,required this.restoreList,required super.child});
  final bool focusMode,listHidden;
  final VoidCallback exitFocus,restoreList;
  static DesktopWorkspaceActions? of(BuildContext context)=>context.dependOnInheritedWidgetOfExactType<DesktopWorkspaceActions>();
  Widget restorationControl(){
    if(!focusMode)return const SizedBox.shrink();
    return SizedBox.square(dimension:44,child:Stack(alignment:Alignment.center,children:[
      const IgnorePointer(child:SizedBox.square(dimension:36,child:Pill(radius:18,padding:EdgeInsets.zero,child:SizedBox.expand()))),
      Positioned.fill(child:IconButton(tooltip:'Exit editor focus',onPressed:exitFocus,padding:EdgeInsets.zero,icon:const Icon(Icons.fullscreen_exit,size:20))),
    ]));
  }
  @override bool updateShouldNotify(DesktopWorkspaceActions old)=>focusMode!=old.focusMode||listHidden!=old.listHidden;
}

/// Subtle discoverable collapse affordance; keyboard focus reveals it too.
class DesktopCollapseControl extends StatefulWidget {
  const DesktopCollapseControl({super.key,required this.onPressed});
  final VoidCallback onPressed;
  @override State<DesktopCollapseControl> createState()=>_DesktopCollapseControlState();
}
class _DesktopCollapseControlState extends State<DesktopCollapseControl>{
  bool hover=false,focused=false;
  @override Widget build(BuildContext context)=>MouseRegion(onEnter:(_)=>setState(()=>hover=true),onExit:(_)=>setState(()=>hover=false),child:Focus(canRequestFocus:false,skipTraversal:true,onFocusChange:(v){if(mounted)setState(()=>focused=v);},child:AnimatedOpacity(opacity:hover||focused?1:.58,duration:GlassSettings.of(context).reduceMotion||MediaQuery.of(context).disableAnimations?Duration.zero:const Duration(milliseconds:120),child:IconButton(tooltip:'Collapse document list',onPressed:widget.onPressed,visualDensity:VisualDensity.compact,icon:const Icon(Icons.keyboard_double_arrow_left,size:20)))));
}

/// Keep input routing and save ownership with the one mounted live editor.
/// The owning workspace waits for the route to finish disposing before
/// acquiring another lease. The callback is cleared when that editor exits.
class DesktopEditorLease {
  DesktopEditorLease(this.focused);
  final bool Function() focused;
  bool Function()? canClose;
  VoidCallback? flush;
  bool get readyToClose=>canClose?.call()??false;
  void release(){canClose=null;flush=null;}
}

List<(String,List<Json>)> desktopDocumentGroups(List<Json> items,Map preferences,String filter,{DateTime? now}){
  if(filter=='trash'||preferences['sort']=='name'||preferences['sort']=='opened'||filter=='home'){
    if(filter=='trash')return [('',items)];
    final pinned=items.where((r)=>preferences['pin-${r['id']}']==true).toList();
    return [if(pinned.isNotEmpty)('Pinned',pinned),('',items.where((r)=>preferences['pin-${r['id']}']!=true).toList())];
  }
  final current=(now??DateTime.now()).toLocal();
  final today=DateTime.utc(current.year,current.month,current.day);
  final groups=<String,List<Json>>{};
  for(final r in items){
    final stamp=DateTime.tryParse('${preferences['sort']=='created'?r['created']??r['modified']:r['modified']}')?.toLocal();
    final day=stamp==null?null:DateTime.utc(stamp.year,stamp.month,stamp.day);
    final days=day==null?999:today.difference(day).inDays;
    final group=preferences['pin-${r['id']}']==true?'Pinned':days<=0?'Today':days==1?'Yesterday':days<7?'Previous 7 days':days<30?'Previous 30 days':'Older';
    groups.putIfAbsent(group,()=>[]).add(r);
  }
  return groups.entries.map((e)=>(e.key,e.value)).toList();
}

/// Small vector previews read bounded samples from the first page; they do not
/// decode full attachments, mount an editor, or allocate raster tiles. Cache
/// belongs to the immutable library record so a new revision gets fresh data.
String desktopExcerpt(Json r){
  final pages=r['pages'];if(pages is! List)return '';
  final text=StringBuffer();
  for(final page in pages.take(3)){if(page is! Map||page['delta'] is! List)continue;for(final op in (page['delta'] as List).take(24)){if(op is! Map||op['insert'] is! String)continue;final value=op['insert'] as String;final remaining=160-text.length;if(remaining<=0)break;text.write(value.length>remaining?value.substring(0,remaining):value);}if(text.length>=160)break;}
  return text.toString().replaceAll(RegExp(r'\s+'),' ').trim();
}
class DesktopPagePreview extends StatefulWidget {
  const DesktopPagePreview({super.key,required this.record});
  final Json record;
  @override State<DesktopPagePreview> createState()=>_DesktopPagePreviewState();
}
class _DesktopPagePreviewState extends State<DesktopPagePreview>{
  static final _cache=Expando<_PreviewData>('Desktop page preview');
  _PreviewData? data;
  int generation=0;
  @override void initState(){super.initState();prepare();}
  @override void didUpdateWidget(covariant DesktopPagePreview old){super.didUpdateWidget(old);if(!identical(old.record,widget.record))prepare();}
  void prepare(){final r=widget.record;final ticket=++generation;data=_cache[r];if(data!=null)return;WidgetsBinding.instance.addPostFrameCallback((_){if(!mounted||ticket!=generation)return;final result=_cache[r]??=_prepare(r);setState(()=>data=result);});}

  static _PreviewData _prepare(Json r){
    final pages=r['pages'];
    if(pages is! List||pages.isEmpty||pages.first is! Map)return const _PreviewData([],false,false);
    final page=pages.first as Map;
    final width=(page['paperWidth'] as num? ?? 400).toDouble();
    final height=(page['height'] as num? ?? 760).toDouble();
    final paths=<List<Offset>>[];
    final ink=page['ink'];
    if(ink is List&&width>0&&height>0){
      for(final stroke in ink.take(18)){
        if(stroke is! Map||stroke['points'] is! List)continue;
        final points=stroke['points'] as List;
        final step=math.max(1,(points.length/24).ceil());
        final path=<Offset>[];
        for(var i=0;i<points.length;i+=step){final point=points[i];if(point is List&&point.length>=2&&point[0] is num&&point[1] is num){final x=(point[0] as num).toDouble(),y=(point[1] as num).toDouble()/height;if(x.isFinite&&y.isFinite)path.add(Offset(x.clamp(0.0,1.0).toDouble(),y.clamp(0.0,1.0).toDouble()));}}
        if(path.isNotEmpty)paths.add(path);
      }
    }
    final delta=page['delta'];final hasText=delta is List&&delta.take(20).any((op)=>op is Map&&op['insert'] is String&&(op['insert'] as String).trim().isNotEmpty);
    final hasImage=(page['images'] as List? ?? []).isNotEmpty||page['pdfBackground']!=null;
    return _PreviewData(paths,hasText,hasImage);
  }
  @override Widget build(BuildContext context)=>RepaintBoundary(child:CustomPaint(painter:_PreviewPainter(data??const _PreviewData([],false,false),Theme.of(context).colorScheme),child:const SizedBox.expand()));
}
class _PreviewData {
  const _PreviewData(this.paths,this.hasText,this.hasImage);
  final List<List<Offset>> paths;
  final bool hasText,hasImage;
}
class _PreviewPainter extends CustomPainter {
  _PreviewPainter(this.data,this.scheme);
  final _PreviewData data;final ColorScheme scheme;
  @override void paint(Canvas canvas,Size size){
    final r=RRect.fromRectAndRadius(Offset.zero&size,const Radius.circular(4));
    canvas.drawRRect(r,Paint()..color=scheme.surfaceContainerLow);
    canvas.drawRRect(r,Paint()..color=scheme.outlineVariant..style=PaintingStyle.stroke..strokeWidth=.8);
    canvas.save();canvas.clipRRect(r);
    final pen=Paint()..color=scheme.onSurfaceVariant.withValues(alpha:.68)..strokeWidth=.8..style=PaintingStyle.stroke..strokeCap=StrokeCap.round;
    if(data.hasText){for(var i=0;i<4;i++){final y=5.0+i*4;canvas.drawLine(Offset(4,y),Offset(size.width*(i==3 ? .60 : .84),y),pen);}}
    if(data.hasImage)canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(size.width*.52,size.height*.44,size.width*.36,size.height*.28),const Radius.circular(2)),Paint()..color=scheme.primary.withValues(alpha:.25));
    for(final path in data.paths){final p=Path()..moveTo(path.first.dx*size.width,path.first.dy*size.height);for(final point in path.skip(1)){p.lineTo(point.dx*size.width,point.dy*size.height);}canvas.drawPath(p,pen);}
    canvas.restore();
  }
  @override bool shouldRepaint(covariant _PreviewPainter old)=>old.data!=data||old.scheme!=scheme;
}


class LunaPaneTitle extends StatefulWidget {
  const LunaPaneTitle({super.key,required this.title,this.onCollapse,this.tooltip='Collapse pane',this.touch=false});
  final String title,tooltip;final VoidCallback? onCollapse;final bool touch;
  @override State<LunaPaneTitle> createState()=>_LunaPaneTitleState();
}
class _LunaPaneTitleState extends State<LunaPaneTitle>{
  bool hover=false,focused=false;
  @override Widget build(BuildContext context){
    final visible=widget.onCollapse!=null&&(widget.touch||hover||focused);
    final reduced=GlassSettings.of(context).reduceMotion||MediaQuery.of(context).disableAnimations;
    return MouseRegion(onEnter:(_)=>setState(()=>hover=true),onExit:(_)=>setState(()=>hover=false),
      child:Focus(canRequestFocus:false,skipTraversal:true,onFocusChange:(v)=>setState(()=>focused=v),
        child:GestureDetector(behavior:HitTestBehavior.opaque,onTap:null,
          child:Row(children:[if(widget.onCollapse!=null)AnimatedContainer(duration:reduced?Duration.zero:const Duration(milliseconds:180),curve:Curves.easeOutCubic,width:visible?(widget.touch?48:34):0,height:widget.touch?48:36,clipBehavior:Clip.hardEdge,decoration:const BoxDecoration(),child:OverflowBox(minWidth:widget.touch?48:34,maxWidth:widget.touch?48:34,alignment:Alignment.centerLeft,child:IconButton(tooltip:widget.tooltip,onPressed:widget.onCollapse,padding:EdgeInsets.zero,icon:const Icon(Icons.keyboard_double_arrow_left,size:20)))),Expanded(child:Text(widget.title,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:18,fontWeight:FontWeight.w600)))]))));
  }
}
