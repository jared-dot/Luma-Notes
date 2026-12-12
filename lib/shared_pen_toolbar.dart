// Luna Notes v1.0.6: shared stylus tray for notes and creative boards.
// This is an editor control only, never part of document content or exports.
import 'dart:math' as math;
import 'dart:async';
import 'package:flutter/material.dart';
import 'model.dart';
import 'luna_glass.dart';
import 'editor.dart' show LunaChoiceMenu;
import 'native_ink.dart';
import 'change_ink_style.dart';

/// Occupies the overlay's layout bounds, but only the tray itself accepts input.
/// Alignment is relative to the safe workspace, so rotation and resize clamp it.
class FloatingLunaPenTray extends StatefulWidget {
  const FloatingLunaPenTray({super.key,required this.builder});
  final Widget Function(ValueChanged<Offset>) builder;
  @override State<FloatingLunaPenTray> createState()=>_FloatingLunaPenTrayState();
}
class _FloatingLunaPenTrayState extends State<FloatingLunaPenTray> {
  Alignment position=Alignment.bottomCenter;
  final _trayKey=GlobalKey();
  @override Widget build(BuildContext context)=>LayoutBuilder(builder:(context,limits){
    void move(Offset delta){
      final box=_trayKey.currentContext?.findRenderObject();
      if(box is! RenderBox||!box.hasSize)return;
      final dx=math.max(0.0,limits.maxWidth-box.size.width);
      final dy=math.max(0.0,limits.maxHeight-box.size.height);
      setState(()=>position=Alignment(dx>1?(position.x+2*delta.dx/dx).clamp(-1.0,1.0).toDouble():position.x,dy>1?(position.y+2*delta.dy/dy).clamp(-1.0,1.0).toDouble():position.y));
    }
    return Align(alignment:position,child:NativeInkUiShield(child:KeyedSubtree(key:_trayKey,child:widget.builder(move))));
  });
}

/// Content-sized pen and utility geometry; the wide pen section is capped at
/// the Build 55 approved width, with proportional reduction on phones.
({double trayWidth,double penWidth,bool singleRow}) lunaPenTrayGeometry(double maxWidth,{required bool customUtilities,required bool compact,required int utilityCount}){
  final preferredPenWidth=math.min(215.6,math.max(0.0,maxWidth*.49));
  const chrome=18.0;
  final singleRow=customUtilities&&!compact&&maxWidth>=preferredPenWidth+utilityCount*38+chrome;
  final utilityWidth=customUtilities?(singleRow?utilityCount*38.0:114.0):162.0;
  final trayWidth=math.max(1.0,math.min(maxWidth,preferredPenWidth+utilityWidth+chrome));
  final penWidth=math.max(0.0,math.min(preferredPenWidth,trayWidth-utilityWidth-chrome));
  return (trayWidth:trayWidth,penWidth:penWidth,singleRow:singleRow);
}

class LunaPenTray extends StatefulWidget {
  const LunaPenTray({super.key,required this.vault,required this.onChanged,required this.onMinimize,this.compact=false,this.onClearDrawings,this.onEasyWriting,this.easyWritingActive=false,this.trailingTools,this.activeTool,this.minimized=false,this.onExpand,this.onMove,this.boardStyleSlot=false,this.utilityBuilder,this.utilityCount=6});
  final Vault vault;
  final void Function(String tool,int argb,double logicalWidth,double opacity) onChanged;
  final VoidCallback onMinimize;
  final VoidCallback? onClearDrawings,onEasyWriting;
  final bool easyWritingActive;
  final bool compact,minimized,boardStyleSlot;
  final VoidCallback? onExpand;
  final ValueChanged<Offset>? onMove;
  final Widget? trailingTools;
  final Widget Function(Widget styleButton,bool singleRow)? utilityBuilder;
  final int utilityCount;
  final String? activeTool;
  @override State<LunaPenTray> createState()=>_LunaPenTrayState();
}
class _LunaPenTrayState extends State<LunaPenTray> with SingleTickerProviderStateMixin {
  static const originalTools=['pen','fountain','pencil','highlighter','eraser'];
  List<String> get tools=>[...originalTools,changeStyleTool];
  String titleFor(String tool)=>switch(tool){'pen'=>'Ball pen','fountain'=>'Fountain pen','pencil'=>'Pencil','highlighter'=>'Highlighter','eraser'=>'Eraser',_=>'Change Style'};
  static const int defaultHighlighterYellow=0xffffeb3b;
  String current='pen',popup='',tab='palette',eraserMode='stroke';
  final _popupPortal=OverlayPortalController();
  final _popupAnchor=GlobalKey();
  late final AnimationController popupMotion;
  String displayedPopup='';
  Rect? lastPopupAnchor;
  bool disposingPopup=false;
  bool get reducedMotion=>GlassSettings.of(context).reduceMotion||MediaQuery.of(context).disableAnimations;
  void setPopup(String next){
    if(next==popup){setState((){});return;}
    setState(()=>popup=next);
    if(next.isEmpty){
      if(reducedMotion){popupMotion.value=0;_popupPortal.hide();displayedPopup='';}
      else{popupMotion.reverse().whenCompleteOrCancel((){if(!disposingPopup&&mounted&&popup.isEmpty&&popupMotion.isDismissed){_popupPortal.hide();displayedPopup='';}});}
    }else{
      displayedPopup=next;_popupPortal.show();
      if(reducedMotion){popupMotion.value=1;}else{popupMotion.forward();}
    }
  }
  Widget overlayPopup(BuildContext ctx){
    if(displayedPopup.isEmpty)return const SizedBox.shrink();
    final box=_popupAnchor.currentContext?.findRenderObject();
    if(popup.isNotEmpty&&box is RenderBox&&box.attached&&box.hasSize){final overlay=Overlay.maybeOf(_popupAnchor.currentContext!)?.context.findRenderObject();lastPopupAnchor=box.localToGlobal(Offset.zero,ancestor:overlay is RenderBox?overlay:null)&box.size;}
    final anchor=lastPopupAnchor;if(anchor==null)return const SizedBox.shrink();
    final media=MediaQuery.of(ctx);
    final safeTop=media.padding.top+8,safeBottom=media.size.height-math.max(media.padding.bottom,media.viewInsets.bottom)-8;
    final above=math.max(0.0,anchor.top-safeTop-7),below=math.max(0.0,safeBottom-anchor.bottom-7);
    final desired=displayedPopup=='color'?440.0:current==changeStyleTool?320.0:260.0;
    final useAbove=above>=desired||(below<desired&&above>=below);
    final height=math.min(desired,useAbove?above:below);
    final width=math.min(340.0,media.size.width-media.padding.horizontal-16);
    if(height<=0||width<=0)return const SizedBox.shrink();
    final x=(anchor.center.dx-width/2).clamp(media.padding.left+8,media.size.width-media.padding.right-width-8).toDouble();
    // Keep the modal dismissal surface off the tray itself: the same pen,
    // another pen, and the drag grip must remain real hit targets.
    final left=anchor.left.clamp(0.0,media.size.width).toDouble();
    final right=anchor.right.clamp(left,media.size.width).toDouble();
    final top=anchor.top.clamp(0.0,media.size.height).toDouble();
    final bottom=anchor.bottom.clamp(top,media.size.height).toDouble();
    Widget dismissRegion(double x,double y,double w,double h)=>Positioned(left:x,top:y,width:w,height:h,child:NativeInkUiShield(child:GestureDetector(behavior:HitTestBehavior.opaque,onTap:()=>setPopup(''))));
    return IgnorePointer(ignoring:popup.isEmpty,child:Stack(children:[
      if(top>0)dismissRegion(0,0,media.size.width,top),
      if(bottom<media.size.height)dismissRegion(0,bottom,media.size.width,media.size.height-bottom),
      if(left>0&&bottom>top)dismissRegion(0,top,left,bottom-top),
      if(right<media.size.width&&bottom>top)dismissRegion(right,top,media.size.width-right,bottom-top),
      Positioned(left:x,width:width,top:useAbove?null:anchor.bottom+7,bottom:useAbove?media.size.height-anchor.top+7:null,
        child:IgnorePointer(ignoring:popup.isEmpty,child:FadeTransition(opacity:popupMotion,child:ScaleTransition(alignment:useAbove?Alignment.bottomCenter:Alignment.topCenter,scale:Tween<double>(begin:.82,end:1).chain(CurveTween(curve:Curves.easeOutCubic)).animate(popupMotion),child:NativeInkUiShield(child:Material(type:MaterialType.transparency,child:ConstrainedBox(constraints:BoxConstraints(maxHeight:height),child:SingleChildScrollView(child:displayedPopup=='pen'?penPopup():current=='eraser'?eraserPopup():colorPopup())))))))),
    ]));
  }
  final Map<String,Map<String,dynamic>> presets={};
  List<int> recent=[];
  late final TextEditingController hex;
  double hue=45,saturation=.85,value=.85;
  Timer? _saveTimer;
  @override void initState(){super.initState();
    popupMotion=AnimationController(vsync:this,duration:const Duration(milliseconds:280));
    final raw=widget.vault.preferences['sharedPenPresets'];
    if(raw is Map){for(final t in tools){final p=raw[t];if(p is Map)presets[t]=Map<String,dynamic>.from(p);}}
    final defaultInk=widget.vault.preferences['darkMode']==true?0xffffffff:0xff000000;for(final t in tools){presets.putIfAbsent(t,()=>{'color':t=='highlighter'?defaultHighlighterYellow:defaultInk,'width':t=='highlighter'?13.0:2.5,'opacity':1.0,'favorite':false});}
    // Prior releases initialized highlighter to the default black/white ink.
    // Upgrade only that legacy default, preserving intentional custom colors.
    final high=presets['highlighter']!;
    if((high['color'] as num?)?.toInt()==defaultInk&&widget.vault.preferences['yellowHighlighterDefaultV107']!=true){high['color']=defaultHighlighterYellow;widget.vault.setPreference('yellowHighlighterDefaultV107',true);}
    final stored=widget.vault.preferences['sharedRecentColors'];
    if(stored is List){for(final v in stored){if(v is int&&!recent.contains(v)&&v!=0xff000000&&v!=0xffffffff)recent.add(v);}}
    recent=recent.take(5).toList();
    current=widget.vault.preferences['sharedCurrentPen'] is String&&tools.contains(widget.vault.preferences['sharedCurrentPen'])?widget.vault.preferences['sharedCurrentPen'] as String:'pen';
    if(current==changeStyleTool)current='pen';if(widget.activeTool==changeStyleTool)current=changeStyleTool;
    hex=TextEditingController();_syncHsv();WidgetsBinding.instance.addPostFrameCallback((_){if(mounted&&(widget.activeTool==null||tools.contains(widget.activeTool)||widget.activeTool=='area'))widget.onChanged(current,inkColor,thickness,opacity);});
  }
  void _flush(){widget.vault.setPreference('sharedPenPresets',presets);widget.vault.setPreference('sharedRecentColors',recent);if(current!=changeStyleTool)widget.vault.setPreference('sharedCurrentPen',current);}
  @override void dispose(){disposingPopup=true;popupMotion.dispose();_saveTimer?.cancel();_flush();hex.dispose();super.dispose();}
  Map<String,dynamic> get config=>presets[current]!;
  int get inkColor=>(config['color'] as num).toInt();
  double get thickness=>(config['width'] as num).toDouble();
  double get opacity=>(config['opacity'] as num).toDouble();
  void persist(){widget.onChanged(current=='eraser'&&eraserMode=='area'?'area':current,inkColor,thickness,opacity);_saveTimer?.cancel();_saveTimer=Timer(const Duration(milliseconds:300),_flush);}
  String get selectedPen=>widget.activeTool=='area'?'eraser':widget.activeTool??current;
  void tapPen(String next){
    if(selectedPen==next){current=next;_syncHsv();setPopup(popup.isEmpty?'pen':'');return;}
    select(next);
  }
  void select(String next){current=next;_syncHsv();setPopup('');persist();}
  @override void didUpdateWidget(covariant LunaPenTray oldWidget){super.didUpdateWidget(oldWidget);if(widget.minimized&&!oldWidget.minimized){WidgetsBinding.instance.addPostFrameCallback((_){if(mounted)setPopup('');});}if(widget.activeTool!=oldWidget.activeTool&&tools.contains(selectedPen)&&current!=selectedPen){current=selectedPen;_syncHsv();WidgetsBinding.instance.addPostFrameCallback((_){if(mounted)setPopup('');});}}
  void minimize(){setPopup('');widget.onMinimize();}
  void moveTray(Offset delta){if(popup.isNotEmpty)setPopup('');widget.onMove?.call(delta);}
  void changeColor(int color){setState((){config['color']=color|0xff000000;_syncHsv();final c=inkColor;if(c!=0xff000000&&c!=0xffffffff){recent.remove(c);recent.insert(0,c);if(recent.length>5)recent.removeRange(5,recent.length);}});persist();}
  void _syncHsv(){final hsv=HSVColor.fromColor(Color(inkColor));hue=hsv.hue;saturation=hsv.saturation;value=hsv.value;hex.text=inkColor.toRadixString(16).padLeft(8,'0').substring(2).toUpperCase();}
  void changeHsv(){changeColor(HSVColor.fromAHSV(1,hue,saturation,value).toColor().toARGB32());}
  Widget glass(Widget child,{double radius=28})=>Pill(radius:radius,padding:EdgeInsets.zero,child:child);
  Widget colorDot(int color,{double size=26})=>GestureDetector(onTap:()=>changeColor(color),child:Container(width:size,height:size,decoration:BoxDecoration(color:penPreviewColor(Color(color),Theme.of(context).colorScheme.surfaceContainerHigh),shape:BoxShape.circle,border:Border.all(color:Color(color)==Colors.white?Colors.grey:Colors.transparent,width:1),boxShadow:[if(inkColor==color)BoxShadow(color:Theme.of(context).colorScheme.primary,spreadRadius:2,blurRadius:0)])));
  Widget wheelButton()=>InkWell(key:const ValueKey('pen-color-picker-button'),onTap:()=>setPopup(popup=='color'?'':'color'),customBorder:const CircleBorder(),child:Container(width:35,height:35,decoration:const BoxDecoration(shape:BoxShape.circle,gradient:SweepGradient(colors:[Colors.red,Colors.purple,Colors.blue,Colors.cyan,Colors.green,Colors.yellow,Colors.red])),padding:const EdgeInsets.all(4),child:DecoratedBox(decoration:BoxDecoration(color:penPreviewColor(Color(inkColor),Theme.of(context).colorScheme.surfaceContainerHigh),shape:BoxShape.circle,border:Border.all(color:Theme.of(context).colorScheme.surfaceContainerHigh,width:2)))));
  Widget penPopup(){if(current=='eraser')return eraserPopup();return glass(Padding(padding:const EdgeInsets.all(16),child:Column(mainAxisSize:MainAxisSize.min,children:[
    Row(children:[const Spacer(),Text(titleFor(current),style:const TextStyle(fontSize:17,fontWeight:FontWeight.w600)),const Spacer(),IconButton(tooltip:'Favorite this pen',onPressed:(){setState(()=>config['favorite']=!(config['favorite']==true));persist();},icon:Icon(config['favorite']==true?Icons.star:Icons.star_border))]),
    SizedBox(height:68,width:double.infinity,child:CustomPaint(painter:_PenStrokePreview(Color(inkColor),thickness,opacity,Theme.of(context).colorScheme.surfaceContainerHigh))),
    if(current==changeStyleTool)Padding(padding:const EdgeInsets.only(bottom:8),child:LunaChoiceMenu<String>(isExpanded:true,value:styleBrushes.contains(widget.vault.preferences['changeStyleBrush'])?widget.vault.preferences['changeStyleBrush'] as String:'keep',items:[for(final b in styleBrushes)DropdownMenuItem(value:b,child:Text(b=='keep'?'Keep original brush':titleFor(b)))],onChanged:(b){if(b!=null)setState(()=>widget.vault.setPreference('changeStyleBrush',b));})),
    const Divider(),Row(children:[SizedBox(width:60,child:Text('${(thickness/3.78).toStringAsFixed(1)} mm',style:const TextStyle(fontSize:12))),Expanded(child:Slider(min:.38,max:24,value:thickness.clamp(.38,24).toDouble(),onChanged:(v){setState(()=>config['width']=v);persist();}))]),
    const Divider(),SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(children:[for(final c in [0xff000000,0xffffffff,...recent])Padding(padding:const EdgeInsets.only(right:13),child:colorDot(c)),wheelButton()])),
  ])));}
  Widget eraserPopup()=>glass(Padding(padding:const EdgeInsets.all(16),child:Column(mainAxisSize:MainAxisSize.min,children:[
    const Text('Eraser',style:TextStyle(fontSize:17,fontWeight:FontWeight.w600)),const SizedBox(height:16),
    SegmentedButton<String>(showSelectedIcon:false,segments:const [ButtonSegment(value:'stroke',label:Text('Stroke')),ButtonSegment(value:'area',label:Text('Area'))],selected:{eraserMode},onSelectionChanged:(v){setState(()=>eraserMode=v.first);persist();}),
    const SizedBox(height:8),Text(eraserMode=='stroke'?'Erase the whole stroke on contact.':'Erase only the touched part of a stroke.',style:Theme.of(context).textTheme.bodySmall),
    const SizedBox(height:12),OutlinedButton.icon(onPressed:widget.onClearDrawings,icon:const Icon(Icons.delete_sweep_outlined),label:const Text('Clear page drawings')),
  ])));
  Widget palette(){return Column(mainAxisSize:MainAxisSize.min,children:[for(var row=0;row<9;row++)SizedBox(height:22,child:Row(children:[for(var col=0;col<12;col++)Expanded(child:GestureDetector(onTap:()=>changeColor(HSVColor.fromAHSV(1,col*30.0,math.max(.15,.95-row*.065),math.min(1,.40+row*.075)).toColor().toARGB32()),child:SizedBox.expand(child:ColoredBox(color:HSVColor.fromAHSV(1,col*30.0,math.max(.15,.95-row*.065),math.min(1,.40+row*.075)).toColor()))))])),SizedBox(height:23,child:Row(children:[for(var i=0;i<12;i++)Expanded(child:GestureDetector(onTap:()=>changeColor(Color.fromARGB(255,(255-i*255/11).round(),(255-i*255/11).round(),(255-i*255/11).round()).toARGB32()),child:SizedBox.expand(child:ColoredBox(color:Color.fromARGB(255,(255-i*255/11).round(),(255-i*255/11).round(),(255-i*255/11).round())))))]))]);}
  Widget hueWheel(){const n=220.0;return SizedBox(width:n,height:n,child:Stack(alignment:Alignment.center,children:[
    GestureDetector(behavior:HitTestBehavior.opaque,onTapDown:(d)=>changeHue(d.localPosition,n),onPanStart:(d)=>changeHue(d.localPosition,n),onPanUpdate:(d)=>changeHue(d.localPosition,n),child:CustomPaint(size:const Size(n,n),painter:_HueRingPainter(hue))),
    SizedBox(width:128,height:128,child:GestureDetector(behavior:HitTestBehavior.opaque,onTapDown:(d)=>changeSV(d.localPosition,128),onPanStart:(d)=>changeSV(d.localPosition,128),onPanUpdate:(d)=>changeSV(d.localPosition,128),child:CustomPaint(painter:_SVSquarePainter(hue,saturation,value)))),
  ]));}
  void changeHue(Offset p,double side){final offset=p-Offset(side/2,side/2);if(offset.distance<72)return;hue=(math.atan2(offset.dy,offset.dx)*180/math.pi+90+360)%360;changeHsv();}
  void changeSV(Offset p,double side){saturation=(p.dx/side).clamp(0,1).toDouble();value=(1-p.dy/side).clamp(0,1).toDouble();changeHsv();}
  Widget colorPopup(){return glass(Padding(padding:const EdgeInsets.all(14),child:Column(mainAxisSize:MainAxisSize.min,children:[Row(children:[const Expanded(child:Text('Colour picker',style:TextStyle(fontSize:17,fontWeight:FontWeight.w600))),IconButton(onPressed:()=>setPopup(''),icon:const Icon(Icons.close))]),
    SegmentedButton<String>(showSelectedIcon:false,segments:const [ButtonSegment(value:'palette',label:Text('Palette')),ButtonSegment(value:'wheel',label:Text('Wheel')),ButtonSegment(value:'value',label:Text('Value'))],selected:{tab},onSelectionChanged:(v)=>setState(()=>tab=v.first)),const SizedBox(height:12),
    if(tab=='palette')palette() else if(tab=='wheel')hueWheel() else Row(children:[Expanded(child:TextField(controller:hex,decoration:const InputDecoration(labelText:'HEX',prefixText:'#'),maxLength:6,onSubmitted:(s){final n=int.tryParse(s,radix:16);if(n!=null&&s.length==6)changeColor(0xff000000|n);}))]),
    const SizedBox(height:10),if(current!=changeStyleTool)Row(children:[Container(width:28,height:28,decoration:BoxDecoration(color:Color(inkColor),shape:BoxShape.circle)),const SizedBox(width:8),Expanded(child:Slider(value:opacity,min:0,max:1,onChanged:(v){setState(()=>config['opacity']=v);persist();})),Text('${(opacity*100).round()}%')]),
    Row(children:[const Text('Recent'),const SizedBox(width:12),for(final c in [0xff000000,0xffffffff,...recent])Padding(padding:const EdgeInsets.only(right:8),child:colorDot(c,size:21))]),
  ])));}
  @override Widget build(BuildContext context)=>LayoutBuilder(builder:(context,limits){
    final screen=MediaQuery.sizeOf(context);
    final maxWidth=math.min(screen.width-16,limits.maxWidth);
    final maxHeight=math.min(screen.height,limits.maxHeight);
    final customUtilities=widget.utilityBuilder!=null;
    final geometry=lunaPenTrayGeometry(maxWidth,customUtilities:customUtilities,compact:widget.compact,utilityCount:widget.utilityCount);
    final trayWidth=geometry.trayWidth,penWidth=geometry.penWidth,singleRow=geometry.singleRow;
    final scale=(penWidth/230.0).clamp(.35,.85).toDouble();
    const toolHeight=80.0;
    final pen=tools.contains(selectedPen)?selectedPen:current;
    final dark=Theme.of(context).brightness==Brightness.dark;
    final collapsed=GestureDetector(
      key:const ValueKey('pen-tray-collapsed'),behavior:HitTestBehavior.opaque,
      onTap:widget.onExpand,onPanUpdate:(d)=>moveTray(d.delta),
      child:glass(SizedBox.square(dimension:54,child:Center(child:ClipRect(child:pen==changeStyleTool?Icon(Icons.brush_outlined,color:Theme.of(context).colorScheme.primary,size:26):CustomPaint(size:const Size(28,45),painter:_PenTipPainter(pen,Color((presets[pen]?['color'] as num?)?.toInt()??inkColor),dark:dark))))),radius:27));
    final styleButton=SizedBox(width:38,height:38,child:IconButton(tooltip:'Change Style',onPressed:()=>tapPen(changeStyleTool),padding:EdgeInsets.zero,icon:Icon(Icons.brush_outlined,size:24,color:selectedPen==changeStyleTool?Theme.of(context).colorScheme.primary:null),isSelected:selectedPen==changeStyleTool));
    final expanded=Column(key:const ValueKey('pen-tray-expanded'),mainAxisSize:MainAxisSize.min,children:[
      SizedBox(width:trayWidth,child:glass(Column(mainAxisSize:MainAxisSize.min,children:[
        // Inside the same glass surface: tap minimizes, drag moves.
        GestureDetector(key:const ValueKey('pen-tray-handle'),onTap:minimize,onPanUpdate:(d)=>moveTray(d.delta),behavior:HitTestBehavior.opaque,child:SizedBox(height:18,width:trayWidth,child:Center(child:Container(width:40,height:4,decoration:BoxDecoration(color:Theme.of(context).colorScheme.outline,borderRadius:BorderRadius.circular(3)))))),
        Padding(padding:const EdgeInsets.fromLTRB(6,0,6,4),child:SizedBox(height:toolHeight,child:Row(crossAxisAlignment:CrossAxisAlignment.center,children:[
          SizedBox(width:penWidth,child:Row(crossAxisAlignment:CrossAxisAlignment.end,children:[
            for(var i=0;i<originalTools.length;i++)Expanded(child:Tooltip(message:titleFor(originalTools[i]),child:InkWell(
              borderRadius:BorderRadius.circular(12),onTap:()=>tapPen(originalTools[i]),
              child:SizedBox(height:toolHeight,child:ClipRect(child:Align(alignment:Alignment.topCenter,child:AnimatedPadding(
                duration:reducedMotion?Duration.zero:const Duration(milliseconds:170),curve:Curves.easeOutCubic,
                padding:EdgeInsets.only(top:selectedPen==originalTools[i]?0:10*scale),
                child:CustomPaint(size:Size(40*scale,89*scale),painter:_PenTipPainter(originalTools[i],Color((presets[originalTools[i]]?['color'] as num?)?.toInt()??inkColor),dark:dark))))))))),
          ])),
          const SizedBox(height:40,child:VerticalDivider(width:6)),
          if(customUtilities)Expanded(child:Center(child:SingleChildScrollView(scrollDirection:Axis.horizontal,child:widget.utilityBuilder!(styleButton,singleRow)))) else ...[
          styleButton,
          if(widget.trailingTools!=null)Expanded(child:SingleChildScrollView(scrollDirection:Axis.horizontal,child:widget.trailingTools!))
          else Expanded(child:SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[
            if(widget.onEasyWriting!=null)IconButton(tooltip:'Easy Writing Pad',onPressed:widget.onEasyWriting,icon:Icon(Icons.zoom_in_map,size:24,color:widget.easyWritingActive?Theme.of(context).colorScheme.primary:null)),
            IconButton(tooltip:'Back to tools',onPressed:minimize,icon:const Icon(Icons.arrow_back,size:24)),
          ]))),
          ],
        ]))),
      ]),radius:24)),
    ]);
    return OverlayPortal(controller:_popupPortal,overlayChildBuilder:overlayPopup,child:KeyedSubtree(key:_popupAnchor,child:AnimatedSize(duration:reducedMotion?Duration.zero:const Duration(milliseconds:240),curve:Curves.easeInOutCubic,alignment:Alignment.center,child:AnimatedSwitcher(
      duration:reducedMotion?Duration.zero:const Duration(milliseconds:200),switchInCurve:Curves.easeOutCubic,switchOutCurve:Curves.easeInCubic,
      layoutBuilder:(child,previous)=>Stack(alignment:Alignment.center,children:[for(final old in previous)Positioned.fill(child:OverflowBox(minWidth:0,minHeight:0,maxWidth:maxWidth,maxHeight:maxHeight,child:IgnorePointer(child:ExcludeFocus(excluding:true,child:ExcludeSemantics(child:old))))),if(child!=null)child]),
      transitionBuilder:(child,animation)=>FadeTransition(opacity:animation,child:ScaleTransition(scale:Tween<double>(begin:.86,end:1).animate(animation),child:child)),
      child:widget.minimized?collapsed:expanded))));
  });
}
double penUiContrast(Color a,Color b){final x=a.computeLuminance(),y=b.computeLuminance();return (math.max(x,y)+.05)/(math.min(x,y)+.05);}
/// Display-only contrast correction; never write this colour into ink presets.
Color penPreviewColor(Color ink,Color background){
  if(background.computeLuminance()>=.25)return ink;
  final hsv=HSVColor.fromColor(ink);
  // Find a visible shade of the selected hue, then apply a monotonic lift
  // below the crossover so near-black presets retain different shades.
  var floor=0.0;
  while(floor<1.0&&penUiContrast(hsv.withValue(floor).toColor(),background)<2.2){floor=math.min(1.0,floor+.025);}
  final value=math.max(hsv.value,math.min(1.0,floor+.25*hsv.value));
  return hsv.withValue(value).toColor();
}
class _PenStrokePreview extends CustomPainter{
  _PenStrokePreview(this.color,this.width,this.opacity,this.background);
  final Color color,background;final double width,opacity;
  @override void paint(Canvas c,Size s){final path=Path()..moveTo(10,s.height*.66)..cubicTo(s.width*.25,5,s.width*.34,s.height*.9,s.width*.54,s.height*.47)..cubicTo(s.width*.72,0,s.width*.83,s.height*.70,s.width-12,12);final w=math.max(.7,width*1.4);final ink=penPreviewColor(color,background).withValues(alpha:opacity);c.drawPath(path,Paint()..color=ink..strokeWidth=w..style=PaintingStyle.stroke..strokeCap=StrokeCap.round);}
  @override bool shouldRepaint(covariant _PenStrokePreview o)=>o.color!=color||o.width!=width||o.opacity!=opacity||o.background!=background;
}
class _PenTipPainter extends CustomPainter {
  _PenTipPainter(this.kind,this.ink,{this.dark=false});final String kind;final Color ink;final bool dark;Color get color=>dark?penPreviewColor(ink,const Color(0xff202124)):ink;
  @override void paint(Canvas c,Size s){c.save();c.scale(s.width/40,s.height/89);final metallic=Paint()..shader=const LinearGradient(colors:[Color(0xff989ba0),Colors.white,Color(0xffdedfe1),Color(0xff8d9094)],stops:[0,.28,.73,1]).createShader(const Rect.fromLTWH(8,0,24,110));
    if(kind=='fountain'){final tip=Path()..moveTo(20,2)..lineTo(32,27)..lineTo(27,52)..lineTo(13,52)..lineTo(8,27)..close();c.drawPath(tip,metallic);c.drawPath(tip,Paint()..color=color.withValues(alpha:.72));c.drawLine(const Offset(20,6),const Offset(20,40),Paint()..color=color..strokeWidth=1.5);c.drawCircle(const Offset(20,27),2,Paint()..color=color);c.drawRect(const Rect.fromLTWH(11,52,18,65),metallic);
    }else if(kind=='pencil'){c.drawPath(Path()..moveTo(10,26)..lineTo(20,2)..lineTo(30,26)..lineTo(30,115)..lineTo(10,115)..close(),Paint()..color=const Color(0xffd9bc90));c.drawPath(Path()..moveTo(16,12)..lineTo(20,2)..lineTo(24,12)..close(),Paint()..color=color);c.drawLine(const Offset(15,27),const Offset(15,105),Paint()..color=const Color(0xffffe7b8)..strokeWidth=3);c.drawLine(const Offset(27,26),const Offset(27,105),Paint()..color=const Color(0xffad875b)..strokeWidth=2);
    }else if(kind=='highlighter'){c.drawRect(const Rect.fromLTWH(12,4,16,17),Paint()..color=color);c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(9,21,22,95),const Radius.circular(3)),metallic);c.drawRect(const Rect.fromLTWH(9,56,22,17),Paint()..color=color);
    }else if(kind=='eraser'){c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(12,4,16,38),const Radius.circular(5)),Paint()..color=const Color(0xffe9a3a8));c.drawRect(const Rect.fromLTWH(12,38,16,80),metallic);
    }else{c.drawPath(Path()..moveTo(16,18)..lineTo(20,2)..lineTo(24,18)..close(),Paint()..color=color);c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(11,18,18,100),const Radius.circular(4)),metallic);c.drawRect(const Rect.fromLTWH(11,61,18,5),Paint()..color=const Color(0xff777777));}
    c.restore();}
  @override bool shouldRepaint(covariant _PenTipPainter old)=>old.kind!=kind||old.ink!=ink||old.dark!=dark;
}
class _HueRingPainter extends CustomPainter{_HueRingPainter(this.hue);final double hue; @override void paint(Canvas c,Size s){final center=s.center(Offset.zero);final paint=Paint()..style=PaintingStyle.stroke..strokeWidth=21..shader=const SweepGradient(transform:GradientRotation(-math.pi/2),startAngle:0,endAngle:2*math.pi,colors:[Colors.red,Colors.yellow,Colors.green,Colors.cyan,Colors.blue,Colors.purple,Colors.red]).createShader(Rect.fromCircle(center:center,radius:s.width/2));c.drawCircle(center,s.width/2-12,paint);final a=(hue-90)*math.pi/180,pt=center+Offset(math.cos(a),math.sin(a))*(s.width/2-12);c.drawCircle(pt,8,Paint()..color=Colors.white..style=PaintingStyle.stroke..strokeWidth=3);c.drawCircle(pt,9.5,Paint()..color=Colors.black54..style=PaintingStyle.stroke..strokeWidth=1);} @override bool shouldRepaint(covariant _HueRingPainter old)=>old.hue!=hue;}
class _SVSquarePainter extends CustomPainter{_SVSquarePainter(this.hue,this.s,this.v);final double hue,s,v;@override void paint(Canvas c,Size z){final r=Offset.zero&z;final base=HSVColor.fromAHSV(1,hue,1,1).toColor();c.drawRect(r,Paint()..color=base);c.drawRect(r,Paint()..shader=const LinearGradient(colors:[Colors.white,Colors.transparent]).createShader(r));c.drawRect(r,Paint()..shader=const LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Colors.transparent,Colors.black]).createShader(r));final pt=Offset(s*z.width,(1-v)*z.height);c.drawCircle(pt,7,Paint()..color=Colors.white..style=PaintingStyle.stroke..strokeWidth=2);c.drawCircle(pt,8.5,Paint()..color=Colors.black45..style=PaintingStyle.stroke..strokeWidth=1);} @override bool shouldRepaint(covariant _SVSquarePainter o)=>o.hue!=hue||o.s!=s||o.v!=v;}
