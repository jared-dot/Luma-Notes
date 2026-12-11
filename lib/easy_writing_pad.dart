import 'settled_tiles.dart';
import 'native_ink.dart';
import 'brush_math.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

/// Main page overview only; the precision writing panel keeps its own scale.
const easyWritingLandscapeFraction = .65;
double easyWritingOverviewZoom(double fitWidthZoom,{required Orientation orientation}) =>
    fitWidthZoom * (orientation == Orientation.landscape ? easyWritingLandscapeFraction : 1.0);

/// Converts magnified pad input to lossless document ink coordinates.
/// Horizontal coordinates are stored as a fraction of page width; y remains
/// in document pixels, consistent with the regular Notes ink model.
List<List<double>> easyWritingMapStroke({
  required List<Offset> points,
  required List<double> pressures,
  required Offset anchor,
  required double magnification,
  required double pageWidth,
  required double pageHeight,
}) {
  if (!magnification.isFinite || magnification <= 0 ||
      !pageWidth.isFinite || pageWidth <= 0 ||
      !pageHeight.isFinite || pageHeight <= 0) return [];
  return [for (var i = 0; i < points.length; i++)
    if (points[i].dx.isFinite && points[i].dy.isFinite)
      [((anchor.dx + points[i].dx / magnification) / pageWidth)
           .clamp(0.0, 1.0).toDouble(),
       (anchor.dy + points[i].dy / magnification)
           .clamp(0.0, pageHeight).toDouble(),
       (i < pressures.length && pressures[i].isFinite
         ? pressures[i] : 1.0).clamp(.08, 1.0).toDouble()]
  ];
}

/// Bounds the physical high-detail surface without changing the zoom ratio.
Size easyWritingBoundedSize(Size requested,Size maximum,double dpr){
  final w=math.max(1.0,maximum.width),h=math.max(1.0,maximum.height);
  var width=requested.width.clamp(math.min(160.0,w),w).toDouble();
  var height=requested.height.clamp(math.min(80.0,h),h).toDouble();
  final density=math.max(1.0,dpr),pixels=width*height*density*density;
  if(pixels>2000000){final ratio=math.sqrt(2000000/pixels);width*=ratio;height*=ratio;}
  return Size(width,height);
}

/// A uniform aspect ratio keeps target selection and writing coordinates exact.
/// Resizing either surface changes only that surface and effective magnification.
Size easyWritingAspectSize(double requested,Size maximum,double dpr,{double aspect=3}){
  final density=math.max(1.0,dpr);
  final maxW=math.max(1.0,math.min(math.min(maximum.width,maximum.height*aspect),math.sqrt(2000000*aspect)/density));
  final w=requested.clamp(math.min(160.0,maxW),maxW).toDouble();return Size(w,w/aspect);
}

/// Shared triangle, exclusive to the Easy Writing Pad's two windows.
class EasyResizeGrip extends StatelessWidget{
  const EasyResizeGrip({super.key,required this.onResize,required this.label,this.shieldNative=true});
  final ValueChanged<Offset> onResize;final String label;final bool shieldNative;
  @override Widget build(BuildContext context){final grip=Tooltip(message:label,child:GestureDetector(behavior:HitTestBehavior.opaque,onPanUpdate:(d)=>onResize(d.delta),child:Align(alignment:Alignment.bottomRight,child:Padding(padding:const EdgeInsets.all(3),child:CustomPaint(size:const Size(10,10),painter:_EasyTriangle(Theme.of(context).colorScheme.primary))))));return shieldNative?NativeInkUiShield(child:grip):grip;}
}
class _EasyTriangle extends CustomPainter{
  _EasyTriangle(this.color);final Color color;
  @override void paint(Canvas c,Size s){c.drawPath(Path()..moveTo(0,s.height)..lineTo(s.width,s.height)..lineTo(s.width,0)..close(),Paint()..color=color);}
  @override bool shouldRepaint(covariant _EasyTriangle old)=>old.color!=color;
}
class EasyWritingMetrics{
  static int commits=0,stylusDown=0,stylusMoves=0,nativeStrokes=0;
  static void reset(){commits=0;stylusDown=0;stylusMoves=0;nativeStrokes=0;}
  static String get report=>'Easy Writing Pad: $commits commits · $stylusDown Flutter strokes · $stylusMoves Flutter samples · $nativeStrokes native strokes';
}

/// A clipped document viewport and independent input layer. No screenshot or
/// duplicated editable document. The border and floating handles consume no row.
class EasyWritingPad extends StatefulWidget {
  const EasyWritingPad({super.key,required this.onStroke,required this.onMoveWindow,
    required this.onResizeWindow,required this.onMoveTarget,required this.color,
    required this.width,required this.magnification,required this.anchor,required this.pageSize,
    this.underlay,this.onInputBusy,this.onEraseSample,this.onEraseCancel,this.contentSize,this.zoomLabel,this.livePainter,this.nativeEnabled=false,this.nibAngle=45,this.smoothing=.65,
    this.paperColor=const Color(0xfffdfcf6),this.allowFinger=false,this.isHighlighter=false,this.isEraser=false,
    this.penTool='pen',this.opacity=1,this.pressureSensitive=true,this.onPreviousLine,this.onNextLine,
    this.onClose,this.onMagnificationChanged,this.documentImage,this.detailImage,this.detailAnchor=Offset.zero,this.detailSourceSize=Size.zero});
  final void Function(List<Offset>,List<double>,Size) onStroke;
  final ValueChanged<Offset> onMoveWindow,onResizeWindow,onMoveTarget;
  final ValueChanged<bool>? onInputBusy;
  final ValueChanged<Offset>? onEraseSample;
  final VoidCallback? onEraseCancel;
  final Size? contentSize;
  final String? zoomLabel;
  final VoidCallback? onPreviousLine,onNextLine,onClose;
  final ValueChanged<double>? onMagnificationChanged;
  final Widget? underlay;
  final CustomPainter Function(List<Offset>,List<double>,Listenable)? livePainter;
  final Color color,paperColor;
  final double width,magnification,opacity,nibAngle,smoothing;
  final Offset anchor,detailAnchor;
  final Size pageSize,detailSourceSize;
  final ui.Image? documentImage,detailImage;
  final bool allowFinger,isHighlighter,isEraser,pressureSensitive,nativeEnabled;
  final String penTool;
  @override State<EasyWritingPad> createState()=>_EasyWritingPadState();
}
class _EasyWritingPadState extends State<EasyWritingPad>{
  int? activePointer,navigationPointer;Offset? navigationLast;
  bool nativeActive=false;
  final path=<Offset>[],pressure=<double>[];Size paintSize=Size.zero;
  final strokeRepaint=ValueNotifier<int>(0);
  bool get writing=>activePointer!=null||nativeActive;
  void markStroke(){strokeRepaint.value++;}
  @override void dispose(){strokeRepaint.dispose();super.dispose();}
  bool isAllowed(PointerEvent e)=>e.kind!=ui.PointerDeviceKind.touch||widget.allowFinger;
  double pressureOf(PointerEvent e)=>BrushMath.normalizedPressure(e.pressure,e.pressureMin,e.pressureMax,enabled:widget.pressureSensitive&&(e.kind==ui.PointerDeviceKind.stylus||e.kind==ui.PointerDeviceKind.invertedStylus));
  void down(PointerDownEvent e){
    SettledTiles.interaction();if(writing)return;
    if(!isAllowed(e)){if(navigationPointer==null){navigationPointer=e.pointer;navigationLast=e.localPosition;}return;}
    if(e.kind==ui.PointerDeviceKind.stylus)EasyWritingMetrics.stylusDown++;
    navigationPointer=null;navigationLast=null;activePointer=e.pointer;widget.onInputBusy?.call(true);
    path..clear()..add(e.localPosition);pressure..clear()..add(pressureOf(e));if(widget.isEraser)widget.onEraseSample?.call(e.localPosition);markStroke();setState((){});
  }
  void move(PointerMoveEvent e){
    SettledTiles.interaction();
    if(e.pointer==navigationPointer&&!writing){final before=navigationLast;navigationLast=e.localPosition;if(before!=null)widget.onMoveTarget((before-e.localPosition)/widget.magnification);return;}
    if(e.pointer!=activePointer)return;
    if(e.kind==ui.PointerDeviceKind.stylus)EasyWritingMetrics.stylusMoves++;
    path.add(e.localPosition);pressure.add(pressureOf(e));if(widget.isEraser)widget.onEraseSample?.call(e.localPosition);markStroke();
  }
  void finish(PointerEvent e,{bool cancelled=false}){
    SettledTiles.interaction();if(e.pointer==navigationPointer){navigationPointer=null;navigationLast=null;return;}
    if(e.pointer!=activePointer)return;
    if(!cancelled&&path.isNotEmpty&&path.last!=e.localPosition){path.add(e.localPosition);pressure.add(pressure.isEmpty? .5:pressure.last);if(widget.isEraser)widget.onEraseSample?.call(e.localPosition);}
    activePointer=null;
    if(cancelled&&widget.isEraser)widget.onEraseCancel?.call();
    if(!cancelled&&path.isNotEmpty&&!paintSize.isEmpty&&(!widget.isEraser||widget.onEraseSample==null))widget.onStroke(List<Offset>.of(path),List<double>.of(pressure),paintSize);
    path.clear();pressure.clear();markStroke();widget.onInputBusy?.call(false);setState((){});
  }
  void nativeBegin(){if(!mounted)return;nativeActive=true;widget.onInputBusy?.call(true);setState((){});}
  void nativeCancel(){if(!mounted)return;nativeActive=false;widget.onInputBusy?.call(false);setState((){});}
  void nativeCommit(List<double> samples,{required bool heldAtEnd}){
    if(!mounted)return;final points=<Offset>[],forces=<double>[];
    for(var i=0;i+2<samples.length;i+=3){points.add(Offset(samples[i],samples[i+1]));forces.add(samples[i+2]);}
    if(points.isNotEmpty&&!paintSize.isEmpty){widget.onStroke(points,forces,paintSize);EasyWritingMetrics.nativeStrokes++;}
    nativeCancel();
  }
  Widget navButton(IconData icon,String label,VoidCallback? onTap)=>SizedBox.square(dimension:28,child:IconButton(tooltip:label,padding:EdgeInsets.zero,iconSize:24,onPressed:onTap,icon:Icon(icon)));
  @override Widget build(BuildContext context){
    final scheme=Theme.of(context).colorScheme,mag=widget.magnification;
    final nativeWidth=widget.width*mag,nativeColor=widget.color.withValues(alpha:widget.opacity).toARGB32();
    return LayoutBuilder(builder:(_,box){final requested=widget.contentSize;
      paintSize=Size(math.min(box.maxWidth,requested?.width??box.maxWidth),math.min(box.maxHeight,requested?.height??box.maxHeight));
      final settled=widget.underlay??CustomPaint(size:paintSize,painter:_MagnifiedPagePainter(documentImage:widget.documentImage,detailImage:widget.detailImage,detailAnchor:widget.detailAnchor,detailSourceSize:widget.detailSourceSize,sourceSize:widget.pageSize,anchor:widget.anchor,magnification:mag,points:const [],pressure:const [],version:0,repaint:strokeRepaint,color:widget.color,width:widget.width,penTool:widget.penTool,opacity:widget.opacity,pressureSensitive:widget.pressureSensitive,paperColor:widget.paperColor,highlight:widget.isHighlighter,eraser:widget.isEraser));
      return Stack(clipBehavior:Clip.none,children:[
        Positioned.fill(child:ColoredBox(color:widget.paperColor)),
        Positioned(left:0,top:0,width:paintSize.width,height:paintSize.height,child:ClipRRect(borderRadius:BorderRadius.circular(3),child:Stack(fit:StackFit.expand,children:[
          ColoredBox(color:widget.paperColor),
          IgnorePointer(child:RepaintBoundary(child:settled)),
          NativeInkRegion(enabled:widget.nativeEnabled,width:nativeWidth,color:nativeColor,pressure:widget.pressureSensitive,style:{'color':nativeColor,'width':widget.width,'brushZoom':mag,'brushOriginX':-widget.anchor.dx*mag,'brushOriginY':-widget.anchor.dy*mag,'tool':widget.penTool,'angle':widget.nibAngle,'opacity':widget.opacity,'pressureWidth':widget.pressureSensitive,'highlight':widget.isHighlighter,'smooth':widget.smoothing},onBegin:nativeBegin,onCancel:nativeCancel,onCommit:nativeCommit,child:Listener(key:const ValueKey('easy-writing-pad-input'),behavior:HitTestBehavior.opaque,onPointerDown:down,onPointerMove:move,onPointerUp:finish,onPointerCancel:(e)=>finish(e,cancelled:true),child:RepaintBoundary(child:CustomPaint(painter:widget.livePainter?.call(path,pressure,strokeRepaint)??_MagnifiedPagePainter(documentImage:null,detailImage:null,detailAnchor:Offset.zero,detailSourceSize:Size.zero,sourceSize:widget.pageSize,anchor:widget.anchor,magnification:mag,points:path,pressure:pressure,version:strokeRepaint.value,repaint:strokeRepaint,color:widget.color,width:widget.width,penTool:widget.penTool,opacity:widget.opacity,pressureSensitive:widget.pressureSensitive,paperColor:widget.paperColor,highlight:widget.isHighlighter,eraser:widget.isEraser,inkOnly:true))))),
          IgnorePointer(child:DecoratedBox(decoration:BoxDecoration(border:Border.all(color:scheme.primary),borderRadius:BorderRadius.circular(3)))),
        ]))),
        Positioned(top:0,left:0,right:0,height:18,child:Center(child:NativeInkUiShield(child:Tooltip(message:'Move writing pad',child:GestureDetector(behavior:HitTestBehavior.opaque,onPanUpdate:(d)=>widget.onMoveWindow(d.delta),child:SizedBox(width:52,height:18,child:Align(alignment:Alignment.topCenter,child:Container(width:40,height:5,decoration:BoxDecoration(color:scheme.onSurfaceVariant.withValues(alpha:.55),borderRadius:BorderRadius.circular(8)))))))))),
        Positioned.fill(child:IgnorePointer(child:DecoratedBox(decoration:BoxDecoration(border:Border.all(color:scheme.primary),borderRadius:BorderRadius.circular(3))))),
        if(!writing&&widget.onMagnificationChanged!=null)Positioned(top:3,right:5,child:NativeInkUiShield(child:Material(color:scheme.surfaceContainerHigh,borderRadius:BorderRadius.circular(10),child:InkWell(onTap:()=>widget.onMagnificationChanged!(mag),child:Padding(padding:const EdgeInsets.symmetric(horizontal:9,vertical:5),child:Text(widget.zoomLabel??'Zoom',style:const TextStyle(fontSize:12))))))),
        if(!writing)Positioned(right:3,top:0,bottom:0,child:Center(child:NativeInkUiShield(child:Material(color:scheme.surfaceContainerHigh.withValues(alpha:.94),borderRadius:BorderRadius.circular(9),child:Column(mainAxisSize:MainAxisSize.min,children:[navButton(Icons.chevron_left,'Move writing area left',()=>widget.onMoveTarget(const Offset(-32,0))),navButton(Icons.chevron_right,'Move writing area right',()=>widget.onMoveTarget(const Offset(32,0))),if(paintSize.height>=115&&widget.onNextLine!=null)navButton(Icons.keyboard_arrow_down,'Next line',widget.onNextLine)]))))),
        Positioned(right:0,bottom:0,width:28,height:28,child:EasyResizeGrip(onResize:widget.onResizeWindow,label:'Drag to resize the writing window')),
      ]);
    });
  }
}

class _MagnifiedPagePainter extends CustomPainter {
  _MagnifiedPagePainter({required this.documentImage,required this.detailImage,
    required this.detailAnchor,required this.detailSourceSize,required this.sourceSize,
    required this.anchor,required this.magnification,required this.points,
    required this.pressure,required this.color,required this.width,required this.version,
    required this.highlight,required this.eraser,required this.paperColor,
    required this.penTool,required this.opacity,required this.pressureSensitive,
    required Listenable repaint,this.inkOnly=false})
      :super(repaint:repaint);
  final ui.Image? documentImage,detailImage;
  final Offset detailAnchor;
  final Size detailSourceSize;
  final Size sourceSize;
  final Offset anchor;
  final double magnification,width;
  final List<Offset> points;
  final List<double> pressure;
  final int version;
  final Color color,paperColor;
  final bool highlight,eraser,pressureSensitive,inkOnly;
  final String penTool;
  final double opacity;
  @override void paint(Canvas canvas,Size size) {
    if(!inkOnly){
    canvas.drawRect(Offset.zero&size,Paint()..color=paperColor);
    final image=documentImage;
    if (image!=null && sourceSize.width>0 && sourceSize.height>0) {
      final src=Rect.fromLTWH(
        anchor.dx*image.width/sourceSize.width,
        anchor.dy*image.height/sourceSize.height,
        size.width/magnification*image.width/sourceSize.width,
        size.height/magnification*image.height/sourceSize.height);
      // The destination crop is bound to document pixels. Avoid stretching
      // when the writing target approaches the paper's right/bottom edges.
      final valid=src.intersect(Rect.fromLTWH(0,0,image.width.toDouble(),image.height.toDouble()));
      if (!valid.isEmpty) {
        final dst=Rect.fromLTWH((valid.left-src.left)/src.width*size.width,
          (valid.top-src.top)/src.height*size.height,
          valid.width/src.width*size.width,
          valid.height/src.height*size.height);
        canvas.drawImageRect(image,valid,dst,Paint()..filterQuality=FilterQuality.medium);
      }
    } else {
      final paper=Paint()..color=const Color(0xffd5dce8)..strokeWidth=.8;
      for(var y=30.0;y<size.height;y+=34){
        canvas.drawLine(Offset(0,y),Offset(size.width,y),paper);
      }
    }
    // Native-fidelity crop captured only for the visible writing window.
    // A cached full-page view is the immediate fallback during repositioning.
    final high=detailImage;
    if(high!=null && !detailSourceSize.isEmpty){
      final visible=Rect.fromLTWH(anchor.dx,anchor.dy,
        size.width/magnification,size.height/magnification);
      final detailBounds=detailAnchor & detailSourceSize;
      final shared=visible.intersect(detailBounds);
      if(!shared.isEmpty){
        final src=Rect.fromLTWH(
          (shared.left-detailAnchor.dx)/detailSourceSize.width*high.width,
          (shared.top-detailAnchor.dy)/detailSourceSize.height*high.height,
          shared.width/detailSourceSize.width*high.width,
          shared.height/detailSourceSize.height*high.height);
        final dst=Rect.fromLTWH(
          (shared.left-visible.left)*magnification,
          (shared.top-visible.top)*magnification,
          shared.width*magnification,shared.height*magnification);
        canvas.drawImageRect(high,src,dst,Paint()..filterQuality=FilterQuality.medium);
      }
    }
    }
    // Live pad preview uses the same base widths and pressure rule as the
    // completed ink renderer. All original pointer samples are stored; this
    // drawing path is only a transient preview until the document re-renders.
    if(points.isEmpty)return;
    final base=width*magnification;
    final tint=eraser?const Color(0xff8f8f8f):color;
    final alpha=highlight ? 0.35 * opacity : opacity;
    double factor(int i){
      final p=i<pressure.length?pressure[i].clamp(.08,1).toDouble():1.0;
      if(!pressureSensitive||highlight||eraser)return 1.0;
      if(penTool=='pencil')return .10+.90*p*p;
      return .25+.75*p;
    }
    final stroke=Paint()..style=PaintingStyle.stroke
      ..color=tint.withValues(alpha:alpha.clamp(0.0,1.0).toDouble())
      ..strokeWidth=base..strokeCap=highlight?StrokeCap.square:StrokeCap.round
      ..strokeJoin=StrokeJoin.round..isAntiAlias=true
      ..blendMode=highlight
        ?(paperColor.computeLuminance()<.1?BlendMode.screen:BlendMode.multiply)
        :BlendMode.srcOver;
    if(points.length==1){
      canvas.drawCircle(points.first,base*factor(0)/2,
        stroke..style=PaintingStyle.fill);
      return;
    }
    if(highlight||eraser){
      final p=Path()..moveTo(points.first.dx,points.first.dy);
      for(final pt in points.skip(1))p.lineTo(pt.dx,pt.dy);
      canvas.drawPath(p,stroke);
      return;
    }
    // Pressure varies along the S Pen stroke, so a single constant-width path
    // would visibly jump in thickness after committing the finished ink.
    for(var i=1;i<points.length;i++){
      final prev=points[i-1],next=points[i];
      stroke.strokeWidth=base*(factor(i-1)+factor(i))/2;
      if(penTool=='pencil'){
        stroke.color=tint.withValues(alpha:(.10+.13*(i<pressure.length?pressure[i]:1))
          .clamp(0.0,1.0).toDouble()*opacity);
      }
      canvas.drawLine(prev,next,stroke);
    }
  }
  @override bool shouldRepaint(covariant _MagnifiedPagePainter old)=>
    old.inkOnly!=inkOnly||old.documentImage!=documentImage||old.detailImage!=detailImage||
    old.detailAnchor!=detailAnchor||old.detailSourceSize!=detailSourceSize||old.anchor!=anchor||
    old.magnification!=magnification||old.version!=version||
    old.color!=color||old.width!=width||
    old.highlight!=highlight||old.eraser!=eraser||old.paperColor!=paperColor||
    old.penTool!=penTool||old.opacity!=opacity||
    old.pressureSensitive!=pressureSensitive;
}
