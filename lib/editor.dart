import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'png_export.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/gestures.dart';
import 'package:file_picker/file_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:image_picker/image_picker.dart';
import 'model.dart';
import 'windows_platform.dart';
import 'luna_glass.dart';
import 'smooth_wheel.dart';
export 'luna_glass.dart';
import 'brush_math.dart';
import 'shared_pen_toolbar.dart';
import 'easy_writing_pad.dart';
import 'retained_ink_path.dart';
import 'render_lod.dart';
import 'settled_tiles.dart';
import 'local_tile_cache.dart';
import 'luna_document_formats.dart';
import 'hold_to_shape.dart';
import 'audio_element.dart';
import 'native_ink.dart';
import 'native_pdf.dart';
import 'attachment_layout.dart';
import 'spatial_editor.dart';
import 'page_flow.dart';
import 'document_selection.dart';
import 'rich_clipboard.dart';
import 'photo_crop.dart';
import 'history_focus.dart';
import 'change_ink_style.dart';
import 'responsive_layout.dart';
import 'desktop_workspace.dart';
import 'paper_resize.dart';
import 'clipboard_tables.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:flutter/foundation.dart' show compute, Listenable;

const gold = Color(0xffdcb12c);
/// A single glass route for comparable anchored controls. Only the panel
/// is blurred, not the entire document behind it.
Future<T?> showLunaPopup<T>(BuildContext context, Rect anchor, Widget Function(BuildContext,StateSetter) builder,{double width=340,double? maxHeight,bool above=false,bool centered=false,bool focusMenu=false}) {
  final glass=Theme.of(context).extension<GlassSettings>()??const GlassSettings(18,.55);
  final screen=MediaQuery.sizeOf(Navigator.of(context,rootNavigator:true).context);
  final align=Alignment((anchor.center.dx/screen.width*2-1).clamp(-1.0,1.0).toDouble(),(anchor.center.dy/screen.height*2-1).clamp(-1.0,1.0).toDouble());
  return showGeneralDialog<T>(context:context,barrierDismissible:true,barrierLabel:'Dismiss popup',requestFocus:focusMenu,barrierColor:Colors.black26,transitionDuration:glass.reduceMotion||MediaQuery.of(context).disableAnimations?Duration.zero:const Duration(milliseconds:280),pageBuilder:(ctx,_,__)=>SafeArea(child:LayoutBuilder(builder:(ctx,c){
    final media=MediaQuery.of(ctx);final safe=MediaQuery.paddingOf(Navigator.of(ctx,rootNavigator:true).context);
    final keyboard=media.viewInsets.bottom;
    final area=Size(c.maxWidth,math.max(0.0,c.maxHeight-keyboard));
    final relative=anchor.translate(-safe.left,-safe.top);
    return Align(alignment:Alignment.topLeft,child:SizedBox(width:area.width,height:area.height,child:CustomSingleChildLayout(delegate:_LunaPopupLayout(relative,above,centered,width,maxHeight),child:LunaModalSurface(child:StatefulBuilder(builder:(c,update)=>focusMenu?SingleChildScrollView(child:builder(c,update)):builder(c,update))))));
  })),transitionBuilder:(_,a,__,child)=>FadeTransition(opacity:a,child:ScaleTransition(scale:Tween<double>(begin:.82,end:1).animate(CurvedAnimation(parent:a,curve:Curves.easeOutBack,reverseCurve:Curves.easeInCubic)),alignment:align,child:child)));
}
Rect lunaAnchor(BuildContext context){final box=context.findRenderObject();return box is RenderBox&&box.attached&&box.hasSize?box.localToGlobal(Offset.zero)&box.size:Rect.fromCenter(center:MediaQuery.sizeOf(context).center(Offset.zero),width:1,height:1);}
class _LunaPopupLayout extends SingleChildLayoutDelegate {
  _LunaPopupLayout(this.anchor,this.above,this.centered,this.width,this.maxHeight);
  final Rect anchor;final bool above,centered;final double width;final double? maxHeight;
  @override BoxConstraints getConstraintsForChild(BoxConstraints c){final w=math.min(width,math.max(0.0,c.maxWidth-24));final before=anchor.top-18,after=c.maxHeight-anchor.bottom-18;final preferred=above?before:after;final alternate=above?after:before;final available=math.max(0.0,math.min(c.maxHeight-24,preferred>=120?preferred:math.max(preferred,alternate)));return BoxConstraints(minWidth:w,maxWidth:w,maxHeight:math.min(maxHeight??available,available));}
  @override Offset getPositionForChild(Size size,Size child){final left=(centered?anchor.center.dx-child.width/2:anchor.left).clamp(12.0,math.max(12.0,size.width-child.width-12)).toDouble();final topCandidate=above?anchor.top-child.height-6:anchor.bottom+6;final alternate=above?anchor.bottom+6:anchor.top-child.height-6;final top=topCandidate>=12&&topCandidate+child.height<=size.height-12?topCandidate:alternate;return Offset(left,top.clamp(12.0,math.max(12.0,size.height-child.height-12)).toDouble());}
  @override bool shouldRelayout(covariant _LunaPopupLayout old)=>anchor!=old.anchor||above!=old.above||centered!=old.centered||width!=old.width||maxHeight!=old.maxHeight;
}
/// A small app-owned choice control using the existing anchored glass route.
/// Keep the current value in its owning state, including nullable board links.
class LunaChoiceMenu<T> extends StatelessWidget {
  const LunaChoiceMenu({super.key,required this.value,required this.items,required this.onChanged,
    this.isExpanded=false,this.decoration,this.hint='Select'});
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final bool isExpanded;
  final InputDecoration? decoration;
  final String hint;
  @override Widget build(BuildContext context){
    final selected=items.where((e)=>e.value==value).firstOrNull;
    final enabled=onChanged!=null&&items.isNotEmpty;
    final control=Builder(builder:(anchor)=>TextButton(
      style:TextButton.styleFrom(foregroundColor:Theme.of(context).colorScheme.onSurface,
        minimumSize:const Size(0,40),padding:const EdgeInsets.symmetric(horizontal:8,vertical:4)),
      onPressed:!enabled?null:()async{
        final choice=await showLunaPopup<T>(anchor,lunaAnchor(anchor),(ctx,_)=>Column(
          mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            for(final item in items)Semantics(selected:item.value==value,child:ListTile(
              dense:true,enabled:item.enabled,title:item.child,
              trailing:item.value==value?Icon(Icons.check,size:20,color:Theme.of(ctx).colorScheme.primary):null,
              onTap:!item.enabled?null:(){item.onTap?.call();Navigator.pop(ctx,item.value);}))]),
          width:260,focusMenu:true);
        if(choice!=null&&anchor.mounted)onChanged?.call(choice);
      },child:Row(mainAxisSize:isExpanded?MainAxisSize.max:MainAxisSize.min,children:[
        Flexible(child:selected?.child??Text(hint,maxLines:1,overflow:TextOverflow.ellipsis)),
        const SizedBox(width:6),const Icon(Icons.arrow_drop_down,size:22)])));
    return decoration==null?control:InputDecorator(decoration:decoration!.copyWith(enabled:enabled),
      isEmpty:false,child:control);
  }
}

class LunaFontSizeList extends StatefulWidget{const LunaFontSizeList({super.key,required this.options,required this.current,required this.onSelected});final List<int> options;final int current;final ValueChanged<int> onSelected;@override State<LunaFontSizeList> createState()=>_LunaFontSizeListState();}
class _LunaFontSizeListState extends State<LunaFontSizeList>{late final ScrollController scroll;@override void initState(){super.initState();scroll=ScrollController(initialScrollOffset:math.max(0.0,(widget.options.indexOf(widget.current)-1)*44.0));}@override void dispose(){scroll.dispose();super.dispose();}@override Widget build(BuildContext context)=>ListView.builder(controller:scroll,shrinkWrap:true,padding:const EdgeInsets.all(4),itemExtent:44,itemCount:widget.options.length,itemBuilder:(ctx,i){final n=widget.options[i];final selected=n==widget.current;return InkWell(borderRadius:BorderRadius.circular(24),onTap:()=>widget.onSelected(n),child:Container(decoration:BoxDecoration(color:selected?Colors.grey.withValues(alpha:.20):Colors.transparent,borderRadius:BorderRadius.circular(24)),padding:const EdgeInsets.symmetric(horizontal:12),child:Row(children:[Expanded(child:Text('$n',style:const TextStyle(fontSize:17))),if(selected)Icon(Icons.check,color:Theme.of(ctx).colorScheme.primary,size:22)])));});}
/// Keep the existing menu items and callbacks, but present them on the same
/// anchored glass route as the Sync and Style panels.
class LunaMenuButton<T> extends StatelessWidget {
  const LunaMenuButton({super.key,this.padding=const EdgeInsets.all(8),this.icon,this.iconSize,this.tooltip,this.child,this.constraints,required this.itemBuilder,required this.onSelected,this.controls,this.above=false});
  final EdgeInsetsGeometry padding;final Widget? icon,child;final double? iconSize;final String? tooltip;final BoxConstraints? constraints;final List<PopupMenuEntry<T>> Function(BuildContext) itemBuilder;final ValueChanged<T> onSelected;final Widget Function(BuildContext,StateSetter)? controls;final bool above;
  Future<void> open(BuildContext context)async{final entries=itemBuilder(context);final result=await showLunaPopup<T>(context,lunaAnchor(context),(ctx,update)=>SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[if(controls!=null)controls!(ctx,update),for(final e in entries)if(e is PopupMenuDivider)const Divider(height:10)else if(e is PopupMenuItem<T>)Semantics(button:true,enabled:e.enabled,child:InkWell(borderRadius:BorderRadius.circular(14),onTap:e.enabled?(){e.onTap?.call();Navigator.pop(ctx,e.value);}:null,child:Opacity(opacity:e.enabled?1:.45,child:Padding(padding:const EdgeInsets.symmetric(horizontal:12,vertical:10),child:Row(children:[Expanded(child:e.child??const SizedBox.shrink()),if(e is CheckedPopupMenuItem<T> && e.checked)Icon(Icons.check,size:20,color:Theme.of(ctx).colorScheme.primary)])))))])),width:controls==null?260:340,above:above);if(result!=null&&context.mounted)onSelected(result);}
  @override Widget build(BuildContext context)=>child!=null?Tooltip(message:tooltip??'Menu',child:InkWell(onTap:()=>open(context),child:child)):IconButton(padding:padding,iconSize:iconSize,tooltip:tooltip??'More options',onPressed:()=>open(context),icon:icon??const Icon(Icons.more_vert));
}
Widget lunaZoomControls(BuildContext context,{required double zoom,required VoidCallback? out,required VoidCallback? fit,required VoidCallback? inside,String fitLabel='Fit page'})=>Padding(padding:const EdgeInsets.all(10),child:Column(mainAxisSize:MainAxisSize.min,children:[Row(children:[const Expanded(child:Text('ZOOM',style:TextStyle(fontSize:12))),Text('${(zoom*100).round()}%')]),const SizedBox(height:8),Row(children:[for(final entry in [(Icons.zoom_out,'Zoom out',out),(Icons.fit_screen,fitLabel,fit),(Icons.zoom_in,'Zoom in',inside)])Expanded(child:Padding(padding:const EdgeInsets.symmetric(horizontal:2),child:Material(color:Theme.of(context).colorScheme.surfaceContainerHighest,borderRadius:BorderRadius.circular(12),child:InkWell(onTap:entry.$3,borderRadius:BorderRadius.circular(12),child:Padding(padding:const EdgeInsets.symmetric(vertical:10),child:Column(mainAxisSize:MainAxisSize.min,children:[Icon(entry.$1,size:22,color:entry.$3==null?Theme.of(context).disabledColor:null),const SizedBox(height:4),Text(entry.$2,style:const TextStyle(fontSize:11))]))))))]),const Divider()]));
Color lunaHeaderColor(BuildContext context)=>Theme.of(context).scaffoldBackgroundColor;
/// Fade only the top edge of the scrolling viewport; no extra blur or hit target.
class LunaHeaderFade extends StatelessWidget{
  const LunaHeaderFade({super.key,required this.child,this.height=22});final Widget child;final double height;
  @override Widget build(BuildContext context){final color=lunaHeaderColor(context);return Stack(fit:StackFit.passthrough,children:[child,Positioned(top:0,left:0,right:0,height:height,child:IgnorePointer(child:DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[color,color.withValues(alpha:.55),color.withValues(alpha:0)],stops:const [0,.30,1])))))]);}
}

/// Edge-only backdrop blur, with no opaque white/black band or hit targets.
class LunaGlassEdge extends StatelessWidget {
  const LunaGlassEdge({super.key,required this.height,this.bottom=false,this.tint});
  final double height;final bool bottom;
  final Color? tint;
  @override Widget build(BuildContext context){
    final tint=this.tint??lunaHeaderColor(context);
    return IgnorePointer(child:SizedBox(height:height,width:double.infinity,child:DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(
      begin:bottom?Alignment.bottomCenter:Alignment.topCenter,
      end:bottom?Alignment.topCenter:Alignment.bottomCenter,
      colors:[tint.withValues(alpha:bottom ? 0.9 : 0.95),tint.withValues(alpha:bottom ? 0.855 : 0.9025),tint.withValues(alpha:bottom ? 0.405 : 0.4275),tint.withValues(alpha:0)],stops:const [0,.35,.70,1])))));
  }
}

// Shared header: 36 dp visible circle, 44 dp hit area, independent of glass padding.
class HeaderCircle extends StatelessWidget {
  const HeaderCircle({super.key,required this.child,this.filled=false});
  final Widget child;final bool filled;
  static const diameter=36.0,hitSize=44.0;
  @override Widget build(BuildContext context)=>SizedBox.square(dimension:hitSize,child:Stack(alignment:Alignment.center,children:[IgnorePointer(child:SizedBox.square(dimension:diameter,child:GlassSettings.of(context).liquid?Pill(radius:18,padding:EdgeInsets.zero,tint:filled?Theme.of(context).colorScheme.primary:null,emphasizedTint:filled,child:const SizedBox.expand()):filled?DecoratedBox(decoration:BoxDecoration(shape:BoxShape.circle,color:Theme.of(context).colorScheme.primary)):DecoratedBox(decoration:BoxDecoration(shape:BoxShape.circle,color:Theme.of(context).colorScheme.surfaceContainerHigh.withValues(alpha:GlassSettings.of(context).alpha),border:Border.all(color:Colors.grey.withValues(alpha:.15)),boxShadow:[BoxShadow(color:Colors.black.withValues(alpha:.06),blurRadius:8,offset:const Offset(0,2))])))),Positioned.fill(child:child)]));
}
Widget headerAction(IconData icon,String label,VoidCallback? action,{bool active=false,bool filled=false})=>Builder(builder:(context)=>HeaderCircle(filled:filled,child:IconButton(tooltip:label,onPressed:action,padding:EdgeInsets.zero,iconSize:20,icon:Icon(icon,color:filled?Colors.white:active?Theme.of(context).colorScheme.primary:null))));
// Finger/mouse strokes remain uniform. Normalize actual stylus hardware pressure.
double stylusPressure(PointerEvent e){if(e.kind!=ui.PointerDeviceKind.stylus&&e.kind!=ui.PointerDeviceKind.invertedStylus)return .5;return BrushMath.normalizedPressure(e.pressure,e.pressureMin,e.pressureMax);}
class InkInputMetrics {
  static int down=0,move=0,up=0,cancel=0;static Duration? previous;static int maxGapUs=0;
  static void record(PointerEvent e){SettledTiles.interaction();if(e.kind!=ui.PointerDeviceKind.stylus&&e.kind!=ui.PointerDeviceKind.invertedStylus)return;if(e is PointerDownEvent){down++;previous=e.timeStamp;}else if(e is PointerMoveEvent){move++;if(previous!=null)maxGapUs=math.max(maxGapUs,(e.timeStamp-previous!).inMicroseconds);previous=e.timeStamp;}else if(e is PointerUpEvent){up++;previous=null;}else if(e is PointerCancelEvent){cancel++;previous=null;}}
  static void reset(){down=0;move=0;up=0;cancel=0;previous=null;maxGapUs=0;}
  static String get report=>'Flutter stylus down/move/up/cancel: $down/$move/$up/$cancel\nLargest inter-sample time: ${(maxGapUs/1000).toStringAsFixed(1)} ms';
}
double pressureWidth(double pressure)=>BrushMath.widthFactor(pressure);
Widget tool(IconData icon,String label,VoidCallback? action,{bool selected=false}) => Builder(builder:(context)=>IconButton(tooltip:label,onPressed:action,iconSize:24,icon:Icon(icon,color:selected?Theme.of(context).colorScheme.primary:null)));
/// Maps a content-space coordinate through a zoom change, leaving the outer
/// padding and inter-page gap unscaled.
double scalePageOffset(double y,double ratio,List<double> heights,{double padding=8,double gap=12}){
  if(y<=padding)return y;var from=padding,to=padding;
  for(final h in heights){if(y<=from+h)return to+(y-from)*ratio;from+=h;to+=h*ratio;if(y<=from+gap)return to+y-from;from+=gap;to+=gap;}
  return to+y-from;
}
/// Scroll offsets are in unscaled document coordinates. Centering is the
/// only horizontal inset that changes when the viewport grows/shrinks.
Offset anchoredDocumentOffset(Offset offset,Offset before,Offset after,double oldScale,double newScale,double viewportWidth,double documentWidth){
  final oldInset=math.max(0.0,(viewportWidth/oldScale-documentWidth)/2);
  final newInset=math.max(0.0,(viewportWidth/newScale-documentWidth)/2);
  return Offset(offset.dx+before.dx/oldScale-oldInset+newInset-after.dx/newScale,offset.dy+before.dy/oldScale-after.dy/newScale);
}

/// Apply a pending scroll correction during layout, before painting the new
/// viewport scale. This avoids showing a frame at the previous scroll offset.
class DocumentScrollController extends ScrollController {
  DocumentScrollController():super(keepScrollOffset:false);
  double? pendingOffset;
  double get requestedOffset=>pendingOffset??(hasClients?offset:0.0);
  void moveTo(double target){if(!hasClients)return;final p=position;LunaWheelMotion.cancelPosition(p);if(!p.hasContentDimensions)return;final clamped=target.clamp(p.minScrollExtent,p.maxScrollExtent).toDouble();if((clamped-p.pixels).abs()>1e-6)jumpTo(clamped);}
  void flush(){final target=pendingOffset;pendingOffset=null;if(target!=null)moveTo(target);}
  @override ScrollPosition createScrollPosition(ScrollPhysics physics,ScrollContext context,ScrollPosition? oldPosition)=>_DocumentScrollPosition(this,physics:physics,context:context,oldPosition:oldPosition);
}
class _DocumentScrollPosition extends ScrollPositionWithSingleContext {
  _DocumentScrollPosition(this.owner,{required ScrollPhysics physics,required ScrollContext context,ScrollPosition? oldPosition}):super(physics:physics,context:context,oldPosition:oldPosition,keepScrollOffset:false);
  final DocumentScrollController owner;
  @override bool applyContentDimensions(double minScrollExtent,double maxScrollExtent){
    final accepted=super.applyContentDimensions(minScrollExtent,maxScrollExtent);
    if(!accepted)return false;
    final requested=owner.pendingOffset;
    if(requested!=null){
      final target=requested.clamp(minScrollExtent,maxScrollExtent).toDouble();
      if((target-pixels).abs()>1e-6){correctPixels(target);return false;}
    }
    return true;
  }
}
Offset boundedInkDrag(Rect bounds,Offset delta,Size page){
  final dx=bounds.width<page.width?delta.dx.clamp(-bounds.left,math.max(-bounds.left,page.width-bounds.right)).toDouble():0.0;
  final dy=bounds.height<=page.height?delta.dy.clamp(-bounds.top,math.max(-bounds.top,page.height-bounds.bottom)).toDouble():0.0;
  return Offset(dx,dy);
}
/// Translate selected ink as a group in destination paper coordinates. Ink x
/// is normalized, y is in paper units. Reject impossible fits without mutation.
List<Json>? transferInkSelection(List<Map> strokes,double sourceWidth,Size destination,Offset Function(Offset) project){
  if(strokes.isEmpty||!sourceWidth.isFinite||sourceWidth<=0||!destination.width.isFinite||!destination.height.isFinite||destination.isEmpty)return null;
  final mapped=<Json>[];Rect? bounds;
  for(final stroke in strokes){
    final points=<List<dynamic>>[];final raw=stroke['points'];
    if(raw is! List||raw.isEmpty)return null;
    for(final p in raw){
      if(p is! List||p.length<3||p[0] is! num||p[1] is! num)return null;
      final q=project(Offset((p[0] as num).toDouble()*sourceWidth,(p[1] as num).toDouble()));
      if(!q.isFinite)return null;
      final rect=Rect.fromCenter(center:q,width:0,height:0);bounds=bounds==null?rect:bounds.expandToInclude(rect);
      points.add([q.dx,q.dy,...p.skip(2)]);
    }
    mapped.add({...Map<String,dynamic>.from(stroke),'points':points});
  }
  final b=bounds!;
  if(b.width>destination.width||b.height>destination.height)return null;
  final shift=Offset(0.0.clamp(-b.left,destination.width-b.right).toDouble(),0.0.clamp(-b.top,destination.height-b.bottom).toDouble());
  for(final stroke in mapped){for(final p in stroke['points'] as List){p[0]=((p[0] as num)+shift.dx)/destination.width;p[1]=(p[1] as num)+shift.dy;}}
  return mapped;
}
/// Copy document data and the independent initial history frame away from the UI isolate.
void migratePageEmbeds(Map rawPage){normalizeAttachmentFlow(rawPage);if(rawPage['inlineVersion']==1)return;final delta=List<dynamic>.from(rawPage['delta'] as List);for(final kind in ['images','tables','audio']){for(final item in (rawPage[kind] as List? ?? [])){item['id']??=newId();delta.add({'insert':{'custom':jsonEncode({'luna-element':item['id']})}});delta.add({'insert':'\n'});}}rawPage['delta']=delta;rawPage['inlineVersion']=1;}
Json prepareNoteOpening(Json original,{int activePage=0}){
  final note=copyJson(original), repaired=ensureDocumentPaperWidths(note), pages=note['pages'] as List;
  final warm=<List<dynamic>>[];
  if(pages.isNotEmpty){
    final active=activePage.clamp(0,pages.length-1).toInt();migratePageEmbeds(pages[active] as Map);
    var remaining=200000;
    for(final i in [active,active+1,active-1]){
      if(i<0||i>=pages.length||remaining<=0)continue;
      final ink=(pages[i] as Map)['ink'] as List;
      for(var j=0;j<ink.length&&warm.length<8192&&remaining>0;j++){
        final stroke=ink[j];if(stroke is! Map)continue;
        final count=(stroke['points'] as List? ?? const []).length;if(count>remaining)continue;
        remaining-=count;final bounds=InkPainter.measureStrokeBounds(stroke);
        // Digest is content-addressed and the prepared editable maps are used
        // directly by the editor; no repeat JSON hashing during initial bake.
        warm.add([i,j,bounds.left,bounds.top,bounds.right,bounds.bottom,tileDigest(stroke)]);
      }
    }
  }
  return {'note':note,'history':copyJsonValue(pages),'repaired':repaired,'inkWarm':warm};
}
Json prepareNoteOpeningForPage(Json args)=>prepareNoteOpening(args['record'] as Json,activePage:args['index'] as int);
class NoteEditor extends StatefulWidget {
  const NoteEditor({super.key,required this.vault,required this.record,this.prepared,this.desktopLease});
  final Vault vault; final Json record;final Json? prepared;final DesktopEditorLease? desktopLease;
  @override State<NoteEditor> createState()=>_NoteEditorState();
}
class PageSession {
  PageSession(this.controller,this.changes);final q.QuillController controller;final StreamSubscription changes;
  final focus=FocusNode();final scroll=ScrollController();final spatialKey=GlobalKey();final keyboardKey=GlobalKey<EditableTextState>();
  void dispose(){changes.cancel();controller.dispose();focus.dispose();scroll.dispose();}
}
class _NoteEditorState extends State<NoteEditor> with WidgetsBindingObserver {
  late Json note; late TextEditingController title;
  bool exportingNote=false;
  final sessions=Map<Map,PageSession>.identity(); final pageKeys=Map<Map,GlobalKey>.identity();
  // Fixed dual viewport; both views read the same page and use the Build 31 tile pool.
  final editorRootKey=GlobalKey();
  final padOverlayRevision=ValueNotifier<int>(0);
  final padLiveCache=LiveInkCache();
  final _pageScenes=Map<Map,InkHierarchyScene>.identity();
  List<dynamic> pageInkForDisplay(Map owner){final entries=owner['ink'] as List;return movingSelection&&identical(owner,rawPage)?[for(var i=0;i<entries.length;i++)if(!selectedInk.contains(i))entries[i]]:entries;}
  final _displayInk=Expando<(int,bool,List<dynamic>,List<dynamic>)>('page ink partition');
  (List<dynamic>,List<dynamic>) displayInk(Map owner){
    final revision=inkRevision(owner).value, moving=movingSelection&&identical(owner,rawPage);
    final cached=_displayInk[owner];if(cached!=null&&cached.$1==revision&&cached.$2==moving)return (cached.$3,cached.$4);
    final ordinary=<dynamic>[],highlight=<dynamic>[];
    for(final entry in pageInkForDisplay(owner)){(isHighlighterStroke(entry)?highlight:ordinary).add(entry);}
    _displayInk[owner]=(revision,moving,ordinary,highlight);return (ordinary,highlight);
  }
  final _sceneResults=Expando<(List<dynamic>,Size,bool,double,int,Object)>('page scene');
  Object padScene(Map owner,bool dark){
    final size=Size((owner['paperWidth'] as num? ?? basePageWidth).toDouble(),(owner['height'] as num? ?? 1400).toDouble());
    final strokes=displayInk(owner).$1,dpr=MediaQuery.devicePixelRatioOf(context),previous=_sceneResults[owner];
    if(previous!=null&&identical(previous.$1,strokes)&&previous.$2==size&&previous.$3==dark&&previous.$4==dpr&&previous.$5==InkPainter._generation&&_pageScenes.containsKey(owner))return previous.$6;
    final scene=_pageScenes.putIfAbsent(owner,()=>InkHierarchyScene()).update(strokes,size,dark,dpr);_sceneResults[owner]=(strokes,size,dark,dpr,InkPainter._generation,scene);return scene;
  }
  Map? padOwner;
  Rect padPanelRect=Rect.zero;
  Offset padAnchor=const Offset(36,90);
  double padPreviousZoom=1;
  bool padWriting=false;
  static const double padAspect=3.0;
  static const double padDefaultRelativeZoom=3.2;
  Size padSelectionSize=const Size(100,40);
  bool padFollowQueued=false;
  bool padEraseStarted=false;
  List<dynamic>? padBeforeErase;
  Offset? padLastErase;
  Orientation padOrientation=Orientation.portrait;
  bool padViewportRefitQueued=false;
  double? padRelativeRefit;
  double get padPageZoom=>easyWritingOverviewZoom(fitWidthZoom,orientation:padOrientation);
  void schedulePadViewportRefit(){
    if(!padOpen||padViewportRefitQueued||padWriting||nativeBusy)return;
    padViewportRefitQueued=true;
    WidgetsBinding.instance.ensureVisualUpdate();
    WidgetsBinding.instance.addPostFrameCallback((_){
      padViewportRefitQueued=false;
      if(!mounted||!padOpen||padWriting||nativeBusy)return;
      final next=padPageZoom;
      if(zoom!=next){
        // Scroll offsets are document units. Keep the vertical reading position
        // (including the header gutter correction) and center the locked page.
        pageScroll.pendingOffset=pageScroll.requestedOffset+headerGutterChange(zoom,next);
        horizontalScroll.pendingOffset=0;
        setState(()=>zoom=next);
        WidgetsBinding.instance.addPostFrameCallback((_){if(mounted){pageScroll.flush();horizontalScroll.flush();}});
      }
      final relative=padRelativeRefit;padRelativeRefit=null;
      fitEasyWindowToViewport();
      if(relative!=null&&relative.isFinite&&relative>0){setEasyTargetWidth(padPanelRect.width/(padPrecisionBase*relative));}
    });
  }
  void cyclePadZoom(double _){if(padWriting||nativeBusy)return;final relative=padMagnification/padPrecisionBase;final next=relative>3.0?2.0:relative>2.5?padDefaultRelativeZoom:3.0;setEasyTargetWidth(padPanelRect.width/(padPrecisionBase*next));}
  void setEasyTargetWidth(double requested){final maxW=math.min(padPageSize.width,padPageSize.height*padAspect);final minW=math.min(maxW,math.max(16.0,padPanelRect.width/(padPrecisionBase*6)));final bounded=math.max(minW,math.min(maxW,requested));padSelectionSize=Size(bounded,bounded/padAspect);clampEasyAnchor();refreshEasyPad();}
  // Follow only when the selected rectangle leaves the visible paper area.
  void followPadScroll(){if(!padOpen||padWriting||nativeBusy||padFollowQueued||padDragGrab!=null)return;padFollowQueued=true;WidgetsBinding.instance.addPostFrameCallback((_){padFollowQueued=false;if(!mounted||!padOpen||padWriting||nativeBusy||padDragGrab!=null)return;
    final view=viewportKey.currentContext?.findRenderObject();if(view is! RenderBox||!view.hasSize)return;
    final visible=Rect.fromLTWH(0,0,view.size.width,view.size.height);
    final old=paperKeys[padOwner]?.currentContext?.findRenderObject();
    if(old is RenderBox&&old.attached&&old.hasSize){final a=view.globalToLocal(old.localToGlobal(padAnchor));final b=view.globalToLocal(old.localToGlobal(padAnchor+Offset(padTargetSize.width,padTargetSize.height)));if(visible.overlaps(Rect.fromPoints(a,b)))return;}
    updateVisiblePage();final paper=paperKeys[padOwner]?.currentContext?.findRenderObject();if(paper is! RenderBox||!paper.attached||!paper.hasSize)return;
    final at=paper.globalToLocal(view.localToGlobal(Offset(view.size.width*.5,view.size.height*.30)));padAnchor=Offset(at.dx-padTargetSize.width/2,at.dy-padTargetSize.height/2);clampEasyAnchor();refreshEasyPad();
  });}
  bool get padOpen=>padOwner!=null;
  double get fitWidthZoom=>viewportWidth>16? (viewportWidth/(basePageWidth+16)).clamp(.15,4.0).toDouble():1;
  double pageRenderScale(double logicalWidth)=>RenderLod.fitWidthScale(padOpen?padPageZoom:zoom,basePageWidth,logicalWidth);
  Size get padPageSize=>Size((padOwner?['paperWidth'] as num? ?? basePageWidth).toDouble(),(padOwner?['height'] as num? ?? 1400).toDouble());
  double get padPrecisionBase=>RenderLod.fitWidthScale(fitWidthZoom,basePageWidth,padPageSize.width);
  double get padMagnification=>math.max(.01,padPanelRect.width/math.max(1.0,padTargetSize.width));
  Size get padTargetSize{final w=math.min(padSelectionSize.width,math.min(padPageSize.width,padPageSize.height*padAspect));return Size(w,w/padAspect);}
  void refreshEasyPad(){if(padOpen)padOverlayRevision.value++;}
  void closeEasyWritingPad(){if(Platform.isWindows)LunaWheelMotion.cancelAll();
    if(!padOpen||padWriting)return;
    final previous=padPreviousZoom;
    padRelativeRefit=null;padDragGrab=null;
    setState(()=>padOwner=null);
    padWriting=false;padLiveCache.clear();widget.vault.inkInProgress=false;
    final center=Offset(viewportWidth/2,viewportHeight/2);
    updateViewport(previous,center,center);
  }
  void clampEasyAnchor(){
    final page=padPageSize,target=padTargetSize;
    padAnchor=Offset(padAnchor.dx.clamp(0.0,math.max(0.0,page.width-target.width)).toDouble(),padAnchor.dy.clamp(0.0,math.max(0.0,page.height-target.height)).toDouble());
  }
  Offset? padDragGrab;
  void startPadTargetDrag(Offset global){
    final p=paperKeys[padOwner]?.currentContext?.findRenderObject();
    if(p is RenderBox&&p.attached&&p.hasSize)padDragGrab=global-p.localToGlobal(padAnchor);
  }
  void dragPadTarget(Offset global){
    final grab=padDragGrab;if(grab==null||!padOpen||padWriting||nativeBusy)return;
    final view=viewportKey.currentContext?.findRenderObject();
    if(view is! RenderBox||!view.hasSize||!(Offset.zero&view.size).contains(view.globalToLocal(global)))return;
    final top=global-grab;
    final destination=paperAtGlobal(global);
    final target=paperKeys[destination]?.currentContext?.findRenderObject();
    if(destination==null||target is! RenderBox||!target.hasSize)return;
    final nextIndex=pages.indexOf(destination);if(nextIndex<0)return;
    SettledTiles.interaction();
    if(!identical(destination,padOwner)){setState((){index=nextIndex;padOwner=destination;selectedElement=null;loadPage();});padLiveCache.clear();}
    padAnchor=target.globalToLocal(top);clampEasyAnchor();refreshEasyPad();
  }
  void endPadTargetDrag(){padDragGrab=null;}
  void moveEasyTarget(Offset delta){
    if(!padOpen||padWriting||nativeBusy)return;
    SettledTiles.interaction();padAnchor+=delta;clampEasyAnchor();refreshEasyPad();
  }
  void moveEasyWindow(Offset delta){
    if(padWriting||nativeBusy)return;
    final bounds=MediaQuery.sizeOf(context),safe=MediaQuery.paddingOf(context);
    padPanelRect=Rect.fromLTWH((padPanelRect.left+delta.dx).clamp(4.0,math.max(4.0,bounds.width-padPanelRect.width-4)).toDouble(),(padPanelRect.top+delta.dy).clamp(safe.top+54,math.max(safe.top+54,bounds.height-safe.bottom-76-padPanelRect.height)).toDouble(),padPanelRect.width,padPanelRect.height);
    refreshEasyPad();
  }
  Size easyWindowLimit(Offset position){
    final screen=MediaQuery.sizeOf(context),safe=MediaQuery.paddingOf(context);
    final w=math.max(1.0,math.min(math.min(screen.width*.95,viewportWidth*.95),screen.width-position.dx-4));
    final h=math.max(1.0,math.min(viewportHeight*.4,screen.height-safe.bottom-76-position.dy));
    return Size(w,h);
  }
  void resizeEasyWindow(Offset delta){
    if(!padOpen||padWriting||nativeBusy)return;
    SettledTiles.interaction();
    final maxSize=easyWindowLimit(padPanelRect.topLeft);
    final size=easyWritingAspectSize(padPanelRect.width+(delta.dx+delta.dy*padAspect)/2,maxSize,MediaQuery.devicePixelRatioOf(context),aspect:padAspect);
    padPanelRect=padPanelRect.topLeft&size;
    clampEasyAnchor();refreshEasyPad();
  }
  void resizeEasyTarget(Offset sourceDelta){if(!padOpen||padWriting||nativeBusy)return;SettledTiles.interaction();setEasyTargetWidth(padTargetSize.width+(sourceDelta.dx+sourceDelta.dy*padAspect)/2);}
  void fitEasyWindowToViewport(){
    if(!mounted||!padOpen)return;
    final safe=MediaQuery.paddingOf(context);
    final size=easyWritingAspectSize(padPanelRect.width,easyWindowLimit(Offset(4,safe.top+54)),MediaQuery.devicePixelRatioOf(context),aspect:padAspect);
    padPanelRect=padPanelRect.topLeft&size;
    moveEasyWindow(Offset.zero);clampEasyAnchor();refreshEasyPad();
  }
  void padInputBusy(bool busy){
    if(busy&&(flowDirty.isNotEmpty||flowRecord))flushFlow();
    padWriting=busy;widget.vault.inkInProgress=busy;
    if(busy){timer?.cancel();padEraseStarted=false;padBeforeErase=null;padLastErase=null;}else{if(padEraseStarted){timeline.record(pages,index);changed(needsFlow:false);padEraseStarted=false;}padBeforeErase=null;padLastErase=null;if(pending)scheduleSave();if(padRelativeRefit!=null||zoom!=padPageZoom)schedulePadViewportRefit();}
  }
  void eraseEasySample(Offset local){if(!padOpen||!eraser||!identical(padOwner,rawPage))return;if(!padEraseStarted){padBeforeErase=List<dynamic>.of(ink);rawPage['ink']=List<dynamic>.of(ink);padEraseStarted=true;}final p=padAnchor+local/padMagnification;final previous=padLastErase??p;final steps=math.max(1,((p-previous).distance/5).ceil());for(var i=1;i<=steps;i++){eraseAt(Offset.lerp(previous,p,i/steps)!,padPageSize.width);}padLastErase=p;inkRevision(rawPage).value++;

  }
  void cancelEasyErase(){
    if(!padEraseStarted)return;
    if(padBeforeErase!=null&&padOwner!=null){padOwner!['ink']=padBeforeErase!;inkRevision(padOwner!).value++;}
    padEraseStarted=false;padBeforeErase=null;padLastErase=null;
  }
  void writeEasyStroke(List<Offset> samples,List<double> pressures,Size area){
    final owner=padOwner;
    if(!mounted||owner==null||!identical(owner,rawPage)||samples.isEmpty)return;
    final pageSize=padPageSize;
    final mapped=easyWritingMapStroke(points:samples,pressures:pressures,anchor:padAnchor,magnification:padMagnification,pageWidth:pageSize.width,pageHeight:pageSize.height);
    if(mapped.isEmpty)return;
    if(eraser){detachInk();for(final p in mapped)eraseAt(Offset(p[0]*pageSize.width,p[1]),pageSize.width);}
    else{ink.add({'color':inkColor,'width':width,'highlight':highlighter,'tool':penTool,'angle':nibAngle,'opacity':penOpacity,'pressureWidth':widget.vault.preferences['stylusPressure']!=false,'points':mapped,'smooth':(widget.vault.preferences['strokeSmoothing'] as num? ?? .65).toDouble()});}
    // Append-only edits retain the old tiles and stroke pictures. Erasing
    // replaces stroke identities, which invalidates just affected tile content.
    if(eraser){timeline.record(pages,index);}else{timeline.recordInkAppend(pages,index);}
    inkRevision(owner).value++;if(eraser)refreshEasyPad();changed(needsFlow:false);
    EasyWritingMetrics.commits++;

  }
  Widget easyTargetWindow(){
    if(!padOpen||!identical(padOwner,rawPage))return const SizedBox.shrink();
    return Positioned.fill(child:AnimatedBuilder(animation:Listenable.merge([pageScroll,horizontalScroll,padOverlayRevision]),builder:(ctx,_){
      final paper=paperKeys[padOwner]?.currentContext?.findRenderObject(),host=editorRootKey.currentContext?.findRenderObject();
      if(paper is! RenderBox||host is! RenderBox||!paper.attached||!host.attached||!paper.hasSize||!host.hasSize)return const SizedBox.shrink();
      final a=host.globalToLocal(paper.localToGlobal(padAnchor)),b=host.globalToLocal(paper.localToGlobal(padAnchor+Offset(padTargetSize.width,padTargetSize.height)));
      if(!a.dx.isFinite||!a.dy.isFinite||!b.dx.isFinite||!b.dy.isFinite||b.dx<=a.dx||b.dy<=a.dy)return const SizedBox.shrink();
      final factor=(b.dx-a.dx)/padTargetSize.width;
      final hitW=math.max(44.0,b.dx-a.dx),hitH=math.max(44.0,b.dy-a.dy);
      return Stack(children:[Positioned(key:const ValueKey('easy-target-drag'),left:a.dx-(hitW-(b.dx-a.dx))/2,top:a.dy-(hitH-(b.dy-a.dy))/2,width:hitW,height:hitH,child:Stack(fit:StackFit.expand,children:[
        GestureDetector(behavior:HitTestBehavior.opaque,onPanStart:(d)=>startPadTargetDrag(d.globalPosition),onPanUpdate:(d)=>dragPadTarget(d.globalPosition),onPanEnd:(_)=>endPadTargetDrag(),onPanCancel:endPadTargetDrag,child:Center(child:SizedBox(width:b.dx-a.dx,height:b.dy-a.dy,child:DecoratedBox(decoration:BoxDecoration(border:Border.all(color:Theme.of(context).colorScheme.primary),borderRadius:BorderRadius.circular(3)))))),
        Positioned(right:(hitW-(b.dx-a.dx))/2,bottom:(hitH-(b.dy-a.dy))/2,width:math.min(26.0,(b.dx-a.dx)*.5),height:math.min(26.0,(b.dy-a.dy)*.65),child:EasyResizeGrip(onResize:(d)=>resizeEasyTarget(d/factor),label:'Resize writing selection',shieldNative:false)),
      ]))]);
    }));
  }
  Widget easyFloatingPad(){
    if(!padOpen)return const SizedBox.shrink();
    return Positioned.fill(child:AnimatedBuilder(animation:padOverlayRevision,builder:(ctx,_){
      final owner=padOwner;if(owner==null)return const SizedBox.shrink();
      final rect=padPanelRect,scale=padMagnification;
      final visibleSize=padTargetSize;final source=padAnchor & visibleSize;
      final pdf=owner['pdfBackground'] as String?,dark=Theme.of(context).brightness==Brightness.dark&&(pdf==null||darkPdf);
      final paper=pdf!=null?(dark?Colors.black:Colors.white):paperFor(owner,dark);
      final color=Color(dark&&Color(inkColor).computeLuminance()<.025?0xffeeeeee:inkColor);
      final data=<String,dynamic>{...Map<String,dynamic>.from(owner),'viewOrderedSeed':orderedSeedFor(documentPageIndex(owner)),'viewContinuesParagraph':continuesParagraphAt(documentPageIndex(owner)),if(pdf!=null)'viewPdfSource':pdfSourceFor(note,pdf)};
      return Stack(children:[Positioned(left:rect.left,top:rect.top,width:rect.width,height:rect.height,child:EasyWritingPad(
        key:const ValueKey('easy-writing-pad'),color:color,width:width,magnification:scale,anchor:padAnchor,pageSize:padPageSize,paperColor:paper,
        underlay:ClipRect(child:OverflowBox(alignment:Alignment.topLeft,minWidth:padPageSize.width,maxWidth:padPageSize.width,minHeight:padPageSize.height,maxHeight:padPageSize.height,child:Transform.translate(offset:-padAnchor*scale,child:Transform.scale(scale:scale,alignment:Alignment.topLeft,child:ReadPage(key:ObjectKey(owner),data:data,paper:paper,dark:dark,pattern:paperPattern(owner),precisionScale:math.max(1.0,scale),precisionRegion:source,sharedController:session(owner).controller,inkChanges:inkRevision(owner),precisionScene:()=>padScene(owner,dark),inkSource:()=>owner['ink'] as List,precisionAttachment:(id,w)=>renderSingleElement(id,owner,w,preview:true),isInkBusy:()=>padWriting||nativeBusy))))),
        isHighlighter:highlighter,isEraser:eraser,allowFinger:fingerDrawingEnabled,penTool:penTool,opacity:penOpacity,pressureSensitive:widget.vault.preferences['stylusPressure']!=false,
        contentSize:Size(visibleSize.width*scale,visibleSize.height*scale),zoomLabel:'${(scale/padPrecisionBase).toStringAsFixed(1)}×',onMagnificationChanged:cyclePadZoom,onEraseSample:eraseEasySample,onEraseCancel:cancelEasyErase,onStroke:writeEasyStroke,onMoveWindow:moveEasyWindow,onResizeWindow:resizeEasyWindow,onMoveTarget:moveEasyTarget,onInputBusy:padInputBusy,
        livePainter:eraser?(points,pressures,repaint)=>_EmptyPadInk(repaint):(points,pressures,repaint)=>_EasyLiveInkPainter(points,pressures,repaint,padLiveCache,source.topLeft,scale,padPageSize,dark,<String,dynamic>{'color':inkColor,'width':width,'highlight':highlighter,'tool':penTool,'angle':nibAngle,'opacity':penOpacity,'pressureWidth':widget.vault.preferences['stylusPressure']!=false,'smooth':(widget.vault.preferences['strokeSmoothing'] as num? ?? .65).toDouble()}),
        onPreviousLine:()=>moveEasyTarget(const Offset(0,-32)),onNextLine:()=>moveEasyTarget(Offset(-padAnchor.dx+30,32)),
        nativeEnabled:widget.vault.preferences['nativeInk']!=false&&['pen','fountain','pencil','calligraphy','highlighter'].contains(penTool),nibAngle:nibAngle,smoothing:(widget.vault.preferences['strokeSmoothing'] as num? ?? .65).toDouble(),
      ))]);
    }));
  }

  q.QuillController get controller=>session(rawPage).controller;
  FocusNode get focus=>session(rawPage).focus;
  final _pinchCamera=ValueNotifier<int>(0);
  final pageScroll=DocumentScrollController(), horizontalScroll=DocumentScrollController();
  final desktopFormatScroll=ScrollController();
  final desktopFormatOverflow=ValueNotifier<bool>(true);
  final inkRepaint=ValueNotifier<int>(0);final completedInkRefresh=Map<Map,ValueNotifier<int>>.identity();final liveInkCache=LiveInkCache();final touches=<int,Offset>{}; bool pinching=false; bool strokeIsTouch=false; double pinchStartZoom=1,pinchStartDistance=0;Offset pinchStartCenter=Offset.zero,pinchStartScroll=Offset.zero;
  double viewportWidth=0,viewportHeight=0; bool viewportUpdateScheduled=false;
  double zoom=1; Map? scrollAnchorPage; int scrollGeneration=0;
  static const forwardPagesKey=ValueKey('forward-pages');
  void resetDocumentAnchor(){scrollAnchorPage=rawPage;scrollGeneration++;pageScroll.pendingOffset=null;}
  double get basePageWidth=>math.min(720.0,math.max(100.0,viewportWidth-16));
  final pdfRetryRevisions=<String,int>{};
  Future<void> pdfPageDiagnostics()async{
    final ref=PdfSourceRef.parse(rawPage['pdfBackground']);if(ref==null)return;
    final failure=NativePdfCache.instance.failureFor(ref);
    final text=failure==null?'PDF page ${ref.page+1}: no render failure has been reported yet.':'PDF page ${ref.page+1}\n$failure';
    final retry=await showDialog<bool>(context:context,builder:(c)=>LunaAlertDialog(title:const Text('PDF page diagnostics'),content:SelectableText(text),actions:[TextButton(onPressed:()=>Clipboard.setData(ClipboardData(text:text)),child:const Text('Copy diagnostics')),TextButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Retry page')),TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Close'))]));
    if(retry==true&&mounted)setState(()=>pdfRetryRevisions.update(ref.encoded,(value)=>value+1,ifAbsent:()=>1));
  }
  bool get darkPdf=>widget.vault.preferences['darkPdf']!=false;
  bool get separateEditorHeader=>widget.desktopLease!=null||LunaLayoutSpec.of(context).separateEditorHeader;
  double topPageGutter(double scale){if(separateEditorHeader)return 12/scale;final safe=MediaQuery.paddingOf(context).top;return math.max(64+safe/scale,(safe+88)/scale);}
  double headerGutterChange(double before,double after)=>!continuous||identical(scrollAnchorPage,pages.first)?topPageGutter(after)-topPageGutter(before):0.0;
  void updateViewport(double value,Offset oldFocal,Offset newFocal){if(padOpen)return;LunaWheelMotion.cancelAll();SettledTiles.interaction();
    final previous=zoom;final next=value.clamp(.15,4.0).toDouble();
    if(viewportWidth<=0||viewportHeight<=0)return;
    final old=Offset(horizontalScroll.requestedOffset,pageScroll.requestedOffset);
    final anchor=anchoredDocumentOffset(old,oldFocal,newFocal,previous,next,viewportWidth,basePageWidth+16);final target=anchor+Offset(0,headerGutterChange(previous,next));
    if((next-previous).abs()<1e-9&&!viewportUpdateScheduled){
      horizontalScroll.moveTo(target.dx);pageScroll.moveTo(target.dy);return;
    }
    horizontalScroll.pendingOffset=target.dx;pageScroll.pendingOffset=target.dy;
    if((next-previous).abs()>1e-6)SettledTiles.zoomInteraction(next<previous);
    setState(()=>zoom=next);
    if(viewportUpdateScheduled)return;viewportUpdateScheduled=true;
    WidgetsBinding.instance.addPostFrameCallback((_){viewportUpdateScheduled=false;if(!mounted)return;horizontalScroll.flush();pageScroll.flush();});
  }
  // The viewport is scaled in a FittedBox. Only wheel input is animated;
  // jumpTo/moveTo remain immediate for cursor correction, ink and selection.
  VoidCallback? documentWheelAction(PointerScrollEvent event){
    if(!desktop||padOpen)return null;
    final keyboard=HardwareKeyboard.instance;
    final safe=!canvasLocked&&!resizing&&!pinching&&pointer==null&&!nativeBusy;
    if(keyboard.isControlPressed){return (){LunaWheelMotion.cancelAll();if(safe&&event.scrollDelta.dy!=0){final at=event.localPosition;updateViewport(zoom*(event.scrollDelta.dy>0 ? .9 : 1.1),at,at);}};}
    if(mode!='ink')return null;
    return (){
      if(!safe)return;
      SettledTiles.interaction();
      final smooth=wheelMotionAllowed(context)&&discreteWheel(event);
      final shift=keyboard.isShiftPressed&&event.kind==ui.PointerDeviceKind.mouse;
      final dx=(shift?event.scrollDelta.dy:event.scrollDelta.dx)/zoom;
      final dy=(shift?event.scrollDelta.dx:event.scrollDelta.dy)/zoom;
      if(!smooth)LunaWheelMotion.cancelAll();
      if(Platform.isWindows){LunaWheelMotion.controller(pageScroll,dy,smooth:smooth);LunaWheelMotion.controller(horizontalScroll,dx,smooth:smooth);}
      else{pageScroll.moveTo(pageScroll.requestedOffset+dy);horizontalScroll.moveTo(horizontalScroll.requestedOffset+dx);}
    };
  }
  double desktopPinchScale=1;
  void desktopPanZoomStart(PointerPanZoomStartEvent e){if(Platform.isWindows)LunaWheelMotion.cancelAll();if(!desktop||padOpen||pointer!=null||nativeBusy||resizing)return;desktopPinchScale=1;}
  void desktopPanZoomUpdate(PointerPanZoomUpdateEvent e){if(!desktop||padOpen||pointer!=null||nativeBusy||resizing)return;
    final scale=e.scale;if(!scale.isFinite||scale<=0)return;final factor=scale/desktopPinchScale;desktopPinchScale=scale;
    final focal=e.localPosition;updateViewport(zoom*factor,focal,focal+e.panDelta);
  }
  void desktopPanZoomEnd(PointerPanZoomEndEvent e){if(!desktop)return;desktopPinchScale=1;if(!padOpen)widget.vault.rememberView(note['id'] as String,index,zoom);}
  void touchDown(PointerDownEvent e){SettledTiles.interaction();if(padOpen)return;
    if(e.kind!=ui.PointerDeviceKind.touch||nativeBusy||(pointer!=null&&!strokeIsTouch))return;
    touches[e.pointer]=e.localPosition;
    if(touches.length==2&&!canvasLocked&&!resizing&&(pointer==null||strokeIsTouch)){
      if(pointer!=null)cancelStroke();scrollPointer=null;
      if(pageScroll.hasClients)pageScroll.jumpTo(pageScroll.offset);
      if(horizontalScroll.hasClients)horizontalScroll.jumpTo(horizontalScroll.offset);
      final first=touches.values.first,second=touches.values.elementAt(1);pinchStartDistance=(first-second).distance;
      pinchStartCenter=(first+second)/2;pinchStartScroll=Offset(horizontalScroll.requestedOffset,pageScroll.requestedOffset);pinchStartZoom=zoom;
      setState(()=>pinching=true);
    }
  }
  void touchMove(PointerMoveEvent e){SettledTiles.interaction();if(padOpen)return;
    if(!touches.containsKey(e.pointer))return;touches[e.pointer]=e.localPosition;
    if(!pinching||touches.length<2||pinchStartDistance<12)return;
    final first=touches.values.first,second=touches.values.elementAt(1);final distance=(first-second).distance;
    final next=(pinchStartZoom*distance/pinchStartDistance).clamp(.15,4.0).toDouble();
    final midpoint=(first+second)/2;
    final anchor=anchoredDocumentOffset(pinchStartScroll,pinchStartCenter,midpoint,pinchStartZoom,next,viewportWidth,basePageWidth+16);
    final target=anchor+Offset(0,headerGutterChange(pinchStartZoom,next));
    horizontalScroll.pendingOffset=target.dx;pageScroll.pendingOffset=target.dy;
    if((next-zoom).abs()>1e-6){SettledTiles.zoomInteraction(next<zoom);zoom=next;_pinchCamera.value++;}else if(!viewportUpdateScheduled){horizontalScroll.flush();pageScroll.flush();}
    if(!viewportUpdateScheduled){viewportUpdateScheduled=true;WidgetsBinding.instance.addPostFrameCallback((_){viewportUpdateScheduled=false;if(!mounted)return;horizontalScroll.flush();pageScroll.flush();});}
  }
  void touchEnd(PointerEvent e){if(e.pointer==attachmentPointer)attachmentPointer=null;if(touches.remove(e.pointer)==null)return;if(pinching&&touches.isEmpty){setState(()=>pinching=false);WidgetsBinding.instance.addPostFrameCallback((_){if(!mounted)return;updateVisiblePage();widget.vault.rememberView(note['id'] as String,index,zoom);});}}
  void fitWidth(){if(padOpen)return;final center=Offset(viewportWidth/2,viewportHeight/2);updateViewport(fitWidthZoom,center,center);widget.vault.rememberView(note['id'] as String,index,zoom);}
  // The visible page is calculated from actual painted page bounds, not a
  // guessed height or the page last tapped. Never steal the keyboard focus.
  final viewportKey=GlobalKey();
  void updateVisiblePage(){
    if(hasDocumentSelection||!continuous||pinching||viewportUpdateScheduled||pointer!=null||nativeBusy||padWriting||padDragGrab!=null||resizing||!mounted)return;
    final view=viewportKey.currentContext?.findRenderObject();if(view is! RenderBox||!view.attached||!view.hasSize)return;
    final mid=view.size.height/2;int? best;double distance=double.infinity;
    for(var i=0;i<pages.length;i++){
      final r=pageKeys[pages[i]]?.currentContext?.findRenderObject();if(r is! RenderBox||!r.attached||!r.hasSize)continue;
      final top=view.globalToLocal(r.localToGlobal(Offset.zero)).dy;final bottom=view.globalToLocal(r.localToGlobal(Offset(0,r.size.height))).dy;
      if(bottom<=0||top>=view.size.height)continue;
      final d=mid<top?top-mid:mid>bottom?mid-bottom:0.0;if(d<distance){best=i;distance=d;}
    }
    if(best!=null&&best!=index&&!focus.hasFocus)switchPage(best,reveal:false);
  }

  Timer? timer; bool pending=false,idleSaving=false,nativeBusy=false;int editSerial=0,saveGeneration=0; int index=0;
  String mode='text'; String penTool='pen'; bool penTrayVisible=false; bool penTrayMinimized=false; String lastInkPen='pen'; bool rectangleLasso=false;DateTime lastInkMotion=DateTime.now();Offset? lastInkMotionAt; Timer? holdShapeTimer;List<dynamic>? freehandBeforeShape;bool shapePreviewActive=false; bool stylusOnly=false;
  bool get eraser=>penTool=='eraser'||penTool=='area'; bool get highlighter=>penTool=='highlighter';
  bool get fingerDrawingEnabled=>widget.vault.preferences['fingerDrawing']==true;
  final Set<int> selectedInk={}; final List<Offset> lasso=[]; Offset? shapeStart; bool movingSelection=false; Offset? lassoGlobalOrigin; Offset lassoTranslation=Offset.zero; bool get isShape=>['line','rectangle','ellipse'].contains(penTool); double selectionWidth=1; int? scrollPointer;
  final elementRefresh=ValueNotifier<int>(0);final geometryRefresh=<String,ValueNotifier<int>>{};ValueNotifier<int> geometryRevision(String id)=>geometryRefresh.putIfAbsent(id,()=>ValueNotifier<int>(0));final paperKeys=Map<Map,GlobalKey>.identity(); Offset? dragPreview;String? dragId;final attachmentDrag=AttachmentDrag();int? attachmentPointer;
  void hideKeyboard(){clearDocumentSelection();FocusManager.instance.primaryFocus?.unfocus();unawaited(SystemChannels.textInput.invokeMethod<void>('TextInput.hide'));}
  void blockTextFocus(Map owner){final ps=session(owner);ps.focus.canRequestFocus=false;ps.controller.skipRequestKeyboard=true;}
  void allowTextFocus(){for(final p in sessions.values){p.focus.canRequestFocus=true;p.controller.skipRequestKeyboard=false;}}
  final tableCells=<String,(int,int)>{};final tableVersions=<String,int>{}; final elementKeys=<String,GlobalKey>{};
  bool continuous=true; String beforeView='text';
  void chooseElement(String? id,{bool hide=true}){if(id!=null)clearDocumentSelection();if(id==null){allowTextFocus();}else{blockTextFocus(rawPage);if(hide)hideKeyboard();}if(selectedElement==id)return;setState(()=>selectedElement=id);elementRefresh.value++;}
  void clearOutside(PointerDownEvent e){if(e.kind==ui.PointerDeviceKind.mouse&&(e.buttons&kPrimaryButton)==0)return;if(e.pointer==attachmentPointer||resizing||mode!='text'||selectedElement==null)return;final box=elementKeys['${identityHashCode(rawPage)}:$selectedElement']?.currentContext?.findRenderObject();if(box is RenderBox&&box.attached&&box.hasSize&&(Offset.zero&box.size).contains(box.globalToLocal(e.position)))return;if(resizing)return;chooseElement(null);}
  void toggleView(){if(mode=='scroll'){changeMode(beforeView);}else{if(padOpen)closeEasyWritingPad();beforeView=mode;changeMode('scroll');}}
  void setView(bool value){if(continuous==value)return;clearDocumentSelection();setState((){continuous=value;resetDocumentAnchor();});widget.vault.setPreference('continuous-${note['id']}',value);}
  List<dynamic>? transformOriginal;Rect? transformStart;Offset transformDelta=Offset.zero;Offset transformHandle=Offset.zero;String? selectedElement; bool pageSidebar=false,pageSidebarVisited=false; bool resizing=false; Offset? rotationCenter;double rotationStart=0,angleStart=0; double? liveRotation; double nibAngle=45,penOpacity=1;bool canvasLocked=false; final Map<String,List<num>> penPresets={};
  void savePens(){penPresets[penTool]=[inkColor,width,penOpacity,nibAngle];widget.vault.setPreference('penPresets',penPresets);}
  Future<int?> customColor(BuildContext ctx,int initial)async{var value=initial.toRadixString(16).padLeft(8,'0').substring(2);return showDialog<int>(context:ctx,builder:(c)=>LunaAlertDialog(title:const Text('Custom color'),content:TextFormField(initialValue:value,maxLength:6,decoration:const InputDecoration(prefixText:'#',hintText:'RRGGBB'),onChanged:(v)=>value=v),actions:[TextButton(onPressed:(){final n=int.tryParse(value,radix:16);if(n!=null&&value.length==6)Navigator.pop(c,0xff000000|n);},child:const Text('Apply'))]));} final styleKey=GlobalKey(),penKey=GlobalKey();
  int inkColor=0xff202124; double width=2.5; int? pointer; Json? currentStroke; List<dynamic>? beforeStroke;
  List get pages=>note['pages'] as List;
  Json get page=>Map<String,dynamic>.from(pages[index] as Map);
  Map get rawPage=>pages[index] as Map;
  List get ink=>rawPage['ink'] as List;
  StreamSubscription<List<String>>? dropSubscription;
  bool handlingDrop=false;
  Future<void> handleNoteDrop(List<String> paths)async{
    if(!mounted||ModalRoute.of(context)?.isCurrent!=true||handlingDrop||exportingNote||pointer!=null||padWriting||nativeBusy)return;
    if(widget.desktopLease!=null){paths=paths.where((p)=>notesDropKind(p)==NotesDropKind.image||notesDropKind(p)==NotesDropKind.audio).toList();if(paths.isEmpty)return;}
    handlingDrop=true;final owner=rawPage;
    try{for(final path in paths){if(!mounted||!identical(rawPage,owner)||ModalRoute.of(context)?.isCurrent!=true)break;
      switch(notesDropKind(path)){
        case NotesDropKind.image:await addImage(droppedPath:path);break;
        case NotesDropKind.audio:await addAudio(droppedPath:path);break;
        default:ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Drop images or audio into a note. Import PDFs from the library.')));break;
      }
    }}finally{handlingDrop=false;}
  }
  @override void initState(){super.initState();widget.desktopLease?.canClose=()=>mounted&&!closing&&!handlingDrop&&!exportingNote&&pointer==null&&!padWriting&&!nativeBusy&&!resizing&&!pinching;widget.desktopLease?.flush=save;if(Platform.isWindows)dropSubscription=WindowsPlatform.drops.listen((paths)=>unawaited(handleNoteDrop(paths))); horizontalScroll.addListener(followPadScroll); WidgetsBinding.instance.addObserver(this);HardwareKeyboard.instance.addHandler(desktopKey); note=widget.prepared?['note'] as Json? ?? copyJson(widget.record); InkPainter.seedPreparedBounds(note,widget.prepared?['inkWarm'] as List? ?? const []); final repairedWidths=widget.prepared?['repaired'] as bool? ?? ensureDocumentPaperWidths(note); if(repairedWidths)pending=true; title=TextEditingController(text:note['title'] as String); title.addListener(changed); mode='text'; continuous=(widget.vault.preferences['continuous-${note['id']}']??note['continuous']??true)==true; stylusOnly=note['stylusOnly']==true; index=(widget.vault.lastPages[note['id']]??note['lastPage'] as int? ?? 0).clamp(0,pages.length-1).toInt();zoom=(widget.vault.zooms[note['id']]??1.0).clamp(.15,4.0).toDouble();final presets=widget.vault.preferences['penPresets'];if(presets is Map){for(final e in presets.entries){penPresets[e.key as String]=(e.value as List).cast<num>();}final saved=penPresets[penTool];if(saved!=null){inkColor=saved[0].toInt();width=saved[1].toDouble();if(saved.length>2)penOpacity=saved[2].toDouble();if(saved.length>3)nibAngle=saved[3].toDouble();}}loadPage();timeline=widget.prepared==null?DocumentTimeline(pages,index):DocumentTimeline.fromSnapshot(widget.prepared!['history'] as List,index);scrollAnchorPage=rawPage; WidgetsBinding.instance.addPostFrameCallback((_){if(!mounted)return;if(repairedWidths){flowDirty.add(rawPage);scheduleFlow(record:false);scheduleSave();}if(rawPage['pdfBackground']==null&&pages.length==1&&controller.document.toPlainText().trim().isEmpty&&['ink','images','tables','audio'].every((k)=>(rawPage[k] as List? ?? []).isEmpty))focus.requestFocus();});}
  final removedAttachmentAnchors=Map<Map,Set<String>>.identity();
  void updatePageDelta(Map raw,List next){if(['images','tables','audio'].every((k)=>(raw[k] as List? ?? []).isEmpty)){raw['delta']=next;return;}final previous=attachmentAnchorIds(raw);raw['delta']=next;final removed=previous.difference(attachmentAnchorIds(raw));if(removed.isNotEmpty)removedAttachmentAnchors.putIfAbsent(raw,()=>{}).addAll(removed);}
  PageSession session(Map raw){return sessions.putIfAbsent(raw,(){migrateEmbeds(raw);final c=SpatialQuillController(document:q.Document.fromJson(raw['delta'] as List),selection:const TextSelection.collapsed(offset:0),config:q.QuillControllerConfig(clipboardConfig:q.QuillClipboardConfig(onClipboardPaste:()=>pasteTables(raw))));c.documentUndo=undo;c.documentRedo=redo;c.documentCanUndo=()=>timeline.canUndo||flowRecord;c.documentCanRedo=()=>timeline.canRedo&&!flowRecord;c.document.history.ignoreChange=true;final sub=c.changes.listen((_){if(flowApplying||!pages.any((p)=>identical(p,raw))||jsonValuesEqual(raw['delta'],c.document.toDelta().toJson()))return;flowDirty.add(raw);if(attachmentKinds.every((k)=>(raw[k] as List? ?? []).isEmpty)){raw['delta']=c.document.toDelta().toJson();changed();return;}final previous=attachmentAnchorIds(raw);updatePageDelta(raw,c.document.toDelta().toJson());final current=attachmentAnchorIds(raw);if(previous.length!=current.length||!previous.containsAll(current)){if(identical(raw,rawPage)&&selectedElement!=null&&!current.contains(selectedElement))chooseElement(null);elementRefresh.value++;}changed();});return PageSession(c,sub);});}
  late DocumentTimeline timeline;
  final flowDirty=Set<Map>.identity();Timer? flowTimer;bool flowApplying=false,closing=false,flowRecord=false;
  void scheduleFlow({bool record=true}){flowRecord=flowRecord||record;if(flowTimer?.isActive==true)return;flowTimer=Timer(const Duration(milliseconds:35),(){if(!mounted||closing||hasDocumentSelection)return;if(pointer!=null||nativeBusy||padWriting||resizing||pinching||viewportUpdateScheduled||SettledTiles.interacting){scheduleFlow(record:flowRecord);return;}flushFlow();});}
  void flushFlow(){
    if(hasDocumentSelection||flowApplying||closing||viewportWidth<=0||pointer!=null||nativeBusy||padWriting||resizing||pinching)return;
    flowTimer?.cancel();final record=flowRecord;flowRecord=false;
    // Capture edits even if the Quill change stream is still queued.
    for(final entry in sessions.entries){if(!pages.any((p)=>identical(p,entry.key)))continue;final d=entry.value.controller.document.toDelta().toJson();if(!jsonValuesEqual(entry.key['delta'],d)){updatePageDelta(entry.key,d);flowDirty.add(entry.key);}}
    if(flowDirty.isEmpty&&!record)return;if(flowDirty.isEmpty)flowDirty.add(rawPage);
    if(record)timeline.record(pages,index);
    final targets=flowDirty.toList();flowDirty.clear();flowApplying=true;var altered=false;
    try{for(final target in targets){if(!pages.any((p)=>identical(p,target)))continue;altered=reflowGroup(target)||altered;}}
    finally{flowApplying=false;}
    if(record||altered){timeline.amend(pages,index);if(altered){pending=true;editSerial++;scheduleSave();if(mounted){setState((){});elementRefresh.value++;}}}
  }
  void writeFlowDelta(Map raw,List delta){
    if(jsonValuesEqual(raw['delta'],delta))return;
    raw['delta']=delta;final ps=sessions[raw];if(ps==null)return;
    final next=Delta.fromJson(delta),diff=ps.controller.document.toDelta().diff(next);
    if(diff.isEmpty)return;final history=ps.controller.document.history,was=history.ignoreChange;history.ignoreChange=true;
    try{ps.controller.compose(diff,TextSelection.collapsed(offset:ps.controller.selection.extentOffset.clamp(0,math.max(0,flowLength(delta)-1)).toInt()),q.ChangeSource.remote);}finally{history.ignoreChange=was;}
    raw['delta']=ps.controller.document.toDelta().toJson();
  }
  final _taskSummaries=Expando<(bool,ChecklistSummary)>();
  ({String key,int base,List<int>? counts,List<bool>? owners,List<String>? keys}) taskScope(int i){
    int first=i;
    while(first>0&&pages[first]['flowContinuation']==true){first--;}
    final key='tasks-${note['id']}-$first';
    if(first==i&&(i+1==pages.length||pages[i+1]['flowContinuation']!=true))return (key:key,base:0,counts:null,owners:null,keys:null);
    var previous=false,base=0,size=0;
    final totals=<int>[],owners=<int>[],keys=<String>[];
    for(int j=first;j<pages.length&&(j==first||pages[j]['flowContinuation']==true);j++){
      final d=pages[j]['delta'] as List,joined=pages[j]['flowJoin']==true;
      final cache=_taskSummaries[d];
      final summary=cache!=null&&cache.$1==joined?cache.$2:ChecklistSummary(d,joined);
      _taskSummaries[d]=(joined,summary);
      final start=totals.length-(previous&&summary.starts?1:0);
      if(i==j){base=start;size=summary.counts.length;}
      for(final (k,count) in summary.counts.indexed){
        if(start+k==totals.length){
          totals.add(0);owners.add(-1);
          final name=summary.keys[k];
          keys.add(keys.contains(name)?'$name.$j':name);
        }
        if(count>0&&owners[start+k]<0)owners[start+k]=j;
        totals[start+k]+=count;
      }
      previous=summary.ends;
    }
    return (key:key,base:base,counts:totals.sublist(base,base+size),owners:owners.sublist(base,base+size).map((owner)=>owner==i).toList(),keys:keys.sublist(base,base+size));
  }
  bool editAcrossPages(Map raw,String action,int offset,int? destination){
    final i=pages.indexOf(raw);
    if(i<0||flowApplying||closing||pointer!=null||hasDocumentSelection)return true;
    if(raw['flowContinuation']!=true&&(i+1==pages.length||pages[i+1]['flowContinuation']!=true))return false;
    final before=raw['delta'];
    flushFlow();
    if(!pages.contains(raw)||!identical(raw['delta'],before))return true;
    flowApplying=true;
    try{
      if(reflowGroup(raw,task:(action,offset,destination))){
        timeline.record(pages,index);
        changed(needsFlow:false);
        setState((){});elementRefresh.value++;
      }
    }finally{flowApplying=false;}
    return true;
  }
  bool reflowGroup(Map target,{(String,int,int?)? task}){
    final originalIndex=pages.indexWhere((p)=>identical(p,target));if(originalIndex<0)return false;
    var first=originalIndex;while(first>0&&(pages[first] as Map)['flowContinuation']==true)first--;
    var end=first+1;while(end<pages.length&&(pages[end] as Map)['flowContinuation']==true)end++;
    final group=pages.sublist(first,end).cast<Map>();final active=rawPage;final activeSession=sessions[active];final focused=activeSession?.focus.hasFocus==true&&mode=='text'&&selectedElement==null;
    final stream=<dynamic>[];var caret=-1,taskStart=-1;int? taskDestination;final anchors=Map<Map,List<dynamic>>.identity();
    final measured=<String,Size>{};bool anchored=false;final flowItems=<String,({Map owner,Map item,String kind})>{};
    for(final raw in group){for(final kind in attachmentKinds){for(final value in raw[kind] as List? ?? []){if(value is Map&&value['anchorMode']=='flow'&&value['id'] is String)flowItems[value['id'] as String]=(owner:raw,item:value,kind:kind);}}}
    for(final raw in group){
      migrateEmbeds(raw);final d=raw['delta'] as List;
      final ps=sessions[raw],render=ps?.spatialKey.currentContext?.findRenderObject();
      if(render is SpatialRender&&render.hasSize){for(final e in render.rects.entries){measured[e.key]=e.value.size;}}
      final parts=flowParts(d,caret:identical(raw,active)?activeSession?.controller.selection.extentOffset??0:0,joined:raw['flowJoin']==true,flowingIds:flowItems.keys.toSet());
      if(identical(raw,active)&&focused)caret=flowLength(stream)+parts.textOffset;
      if(task!=null&&identical(raw,target)){
        int logical(int at)=>flowLength(stream)+flowParts(d,caret:at,joined:raw['flowJoin']==true,flowingIds:flowItems.keys.toSet()).textOffset;
        taskStart=logical(task.$2);
        if(task.$3!=null)taskDestination=logical(task.$3!);
      }
      anchors[raw]=parts.anchors;stream.addAll(parts.text);
      // Freeze legacy anchors at their actual visual location before moving their markers.
      for(final kind in attachmentKinds){for(final item in raw[kind] as List? ?? []){if(item['anchorMode']=='flow'||item['spatialY']!=null)continue;final rect=render is SpatialRender?render.rects[item['id']]:null; if(rect!=null){item['spatialY']=rect.top;anchored=true;}}}
    }
    if(task!=null){
      final after=editFlowChecklist(stream,taskStart,task.$1,widget.vault.preferences['tasksTop']==true,destination:taskDestination);
      if(after==null)return false;
      if(focused&&task.$1!='toggle')caret=after;
    }
    final textLength=flowLength(stream);var consumed=0,at=0;bool altered=anchored;Map? caretPage;int caretOffset=0;
    Map appendPage(Map source){final p=newPage();for(final k in ['paper','pattern','paperMode']){if(source.containsKey(k))p[k]=source[k];}p['height']=source['height'];p['paperWidth']=source['paperWidth']??basePageWidth;p['inlineVersion']=1;p['flowContinuation']=true;group.add(p);anchors[p]=[];pages.insert(first+group.length-1,p);altered=true;return p;}
    while(at<group.length||consumed<textLength){
      if(at==group.length)appendPage(group.last);
      final raw=group[at];final w=math.max(40.0,(raw['paperWidth'] as num? ?? basePageWidth).toDouble()-30),h=math.max(1.0,(raw['height'] as num).toDouble()-30);
      final rects=<Rect>[];final localAnchors=anchors[raw]!;bool extendForObject=false;
      for(final op in List<dynamic>.of(localAnchors)){
        final id=lunaAnchorId(op['insert']);if(id==null)continue;
        Map? item;String? kind;for(final k in attachmentKinds){for(final v in raw[k] as List? ?? []){if(v['id']==id){item=v as Map;kind=k;break;}}}
        if(item==null||kind==null)continue;
        final size=fitFrame(measured[id]??estimatedFrame(item,kind,w),w,h);
        final x=(item['x'] as num? ?? .5).toDouble()*math.max(0.0,w-size.width);
        final y=(item['spatialY'] as num? ?? 0).toDouble().clamp(0.0,math.max(0.0,h-size.height)).toDouble();
        final rect=spatialPlace(w,size,Offset(x,y),rects);
        if(rect.bottom>h+.01){
          if(raw['paperMode']=='long'&&(raw['height'] as num)<16000){raw['height']=math.min(16000.0,math.max(rect.bottom+30,(raw['height'] as num).toDouble()*1.5));altered=true;extendForObject=true;break;}
          final next=at+1<group.length?group[at+1]:appendPage(raw);
          (raw[kind] as List).remove(item);next[kind]??=[];(next[kind] as List).add(item);item['spatialY']=0.0;
          final n=localAnchors.indexOf(op);localAnchors.removeRange(n,math.min(n+2,localAnchors.length));anchors[next]!.addAll([op,{'insert':'\n'}]);altered=true;continue;
        }
        rects.add(rect);
      }
      if(extendForObject)continue;
      final remaining=flowSlice(stream,consumed,textLength);
      final r=sessions[raw]?.spatialKey.currentContext?.findRenderObject();final style=r is SpatialRender?r.style:documentTextStyle(const Color(0xff202124));
      final continuesParagraph=at>0&&(group[at-1]['flowJoin']==true);
      final direction=Directionality.of(context),seed=orderedSeedFor(first+at);
      var fit=fitFlowText(remaining,w,h,rects,style,direction,orderedSeed:seed,continuesParagraph:continuesParagraph);
      final flowRects=<Rect>[];var streamOffset=0;
      for(final op in remaining){final value=op['insert'];final id=lunaAnchorId(value);final entry=flowItems[id];
        if(entry!=null){if(streamOffset>=fit&&streamOffset>0)break;
          final size=fitFrame(measured[id]??estimatedFrame(entry.item,entry.kind,w),w,h);
          var rect=flowFrameRect(remaining,streamOffset,size,w,h,[...rects,...flowRects],style,direction,x:(entry.item['x'] as num? ?? .5).toDouble(),orderedSeed:seed,continuesParagraph:continuesParagraph);
          if(streamOffset==0&&rects.isEmpty&&flowRects.isEmpty&&rect.bottom>h)rect=Rect.fromLTWH(rect.left,0,size.width,size.height);
          if(rect.bottom>h+.01){fit=math.min(fit,streamOffset);break;}
          flowRects.add(rect);
          final nextFit=fitFlowText(remaining,w,h,[...rects,...flowRects],style,direction,orderedSeed:seed,continuesParagraph:continuesParagraph);
          fit=math.max(streamOffset+2,math.min(fit,nextFit)).clamp(0,flowLength(remaining)).toInt();
        }
        streamOffset+=value is String?value.length:1;
      }
      fit=atomicFlowBoundary(remaining,fit);
      if(raw['paperMode']=='long'&&fit<flowLength(remaining)&&(raw['height'] as num)<16000){
        raw['height']=math.min(16000.0,math.max((raw['height'] as num).toDouble()+240,(raw['height'] as num).toDouble()*1.5));altered=true;continue;
      }
      if(fit==0&&remaining.isNotEmpty&&rects.isEmpty&&flowRects.isEmpty){ // guarantee progress on malformed/tiny sheets
        final text=deltaLayoutText(remaining);fit=text.startsWith('\uFFFC\n')?2:text.codeUnitAt(0)>=0xd800&&text.codeUnitAt(0)<=0xdbff&&text.length>1?2:1;
      }
      final chunk=flowSlice(stream,consumed,consumed+fit);
      var rectIndex=0;
      for(final op in chunk){final id=lunaAnchorId(op['insert']);final entry=flowItems[id];if(entry==null)continue;
        if(!identical(entry.owner,raw)){(entry.owner[entry.kind] as List).remove(entry.item);raw[entry.kind]??=[];(raw[entry.kind] as List).add(entry.item);altered=true;}
        final y=rectIndex<flowRects.length?flowRects[rectIndex].top:0.0;rectIndex++;
        if(entry.item['spatialY']!=y){entry.item['spatialY']=y;altered=true;}
      }
      final joined=chunk.isNotEmpty&&!deltaLayoutText(chunk).endsWith('\n')&&consumed+fit<textLength;
      final nextDelta=terminateFlow([...localAnchors,...chunk],paragraph:paragraphAt(stream,consumed+fit));
      // An object-only sheet still needs a trailing editable paragraph.
      if(chunk.isEmpty&&localAnchors.isNotEmpty)nextDelta.add({'insert':'\n'});
      if(raw['flowJoin']!=joined){if(joined){raw['flowJoin']=true;altered=true;}else if(raw.containsKey('flowJoin')){raw.remove('flowJoin');altered=true;}}
      final normalized=canonicalFlow(nextDelta);if(!jsonValuesEqual(raw['delta'],normalized)){writeFlowDelta(raw,normalized);altered=true;}
      if(caret>=0&&caretPage==null&&caret>=consumed&&(caret<consumed+fit||(caret==textLength&&caret==consumed+fit))){caretPage=raw;caretOffset=flowLength(localAnchors)+caret-consumed;}
      consumed+=fit;at++;
    }
    // Keep pages containing ink or attachments, and preserve explicit page breaks.
    while(group.length>1){final last=group.last;if(last['flowContinuation']!=true||identical(last,caretPage)||identical(last,active)&&!focused||attachmentKinds.any((k)=>(last[k] as List? ?? []).isNotEmpty)||(last['ink'] as List).isNotEmpty||deltaLayoutText(last['delta'] as List)!='\n')break;group.removeLast();pages.removeAt(first+group.length);altered=true;}
    if(altered){
      final targetPage=focused&&caretPage!=null?caretPage:active;
      final newIndex=pages.indexWhere((p)=>identical(p,targetPage));final nextIndex=newIndex<0?math.min(first,pages.length-1):newIndex;
      final switched=!identical(active,pages[nextIndex]);index=nextIndex;
      if(switched){selectedElement=null;selectedInk.clear();lasso.clear();resetDocumentAnchor();}
      if(focused&&caretPage!=null){final ps=session(caretPage);ps.controller.updateSelection(TextSelection.collapsed(offset:caretOffset.clamp(0,ps.controller.document.length-1).toInt()),q.ChangeSource.local);if(switched){activeSession?.focus.unfocus();allowTextFocus();WidgetsBinding.instance.addPostFrameCallback((_){if(mounted&&identical(rawPage,caretPage))ps.focus.requestFocus();});}}
      releaseRemovedSessions();
    }
    return altered;
  }
  void releaseRemovedSessions(){final removed=sessions.keys.where((p)=>!pages.any((x)=>identical(x,p))).toList();for(final p in removed){final ps=sessions.remove(p);_orderedCountCache.remove(p);_pageScenes.remove(p);final ink=completedInkRefresh.remove(p);pageKeys.remove(p);paperKeys.remove(p);removedAttachmentAnchors.remove(p);previewCache.remove(p);WidgetsBinding.instance.addPostFrameCallback((_){ps?.dispose();ink?.dispose();});}}
  void restoreTimeline(bool redo){
    clearDocumentSelection();
    if(pointer!=null||nativeBusy||padWriting||resizing||pinching)return;
    flushFlow();
    final previousPages=pages,previousPage=index;
    final previousAnchor=previousPages.indexOf(scrollAnchorPage);
    final previousOffset=pageScroll.requestedOffset;
    final frame=timeline.step(redo:redo);if(frame==null)return;
    final target=lunaHistoryFocus(previousPages,frame.$1,previousPage);
    final wasFocused=mode=='text'&&focus.hasFocus;
    final retainIme=wasFocused&&previousPages.length==frame.$1.length&&
      (target?.pageIndex??frame.$2)==previousPage;
    final retained=retainIme?rawPage:null;
    if(!retainIme)hideKeyboard();flowApplying=true;
    try{
      flowDirty.clear();flowRecord=false;flowTimer?.cancel();
      if(retained!=null){
        final replacement=frame.$1[previousPage] as Map;
        final nextDelta=replacement['delta'] as List;
        writeFlowDelta(retained,nextDelta);
        retained.clear();retained.addAll(replacement);
        frame.$1[previousPage]=retained;
        for(var i=0;i<previousPages.length;i++){if(i!=previousPage&&jsonValuesEqual(previousPages[i],frame.$1[i]))frame.$1[i]=previousPages[i];}
        _pageScenes.remove(retained);_orderedCountCache.remove(retained);
        previewCache.remove(retained);inkRevision(retained).value++;
      }
      note['pages']=frame.$1;
      // Snapshots record the previously selected page, which is not always the
      // page whose contents changed. Follow the actual transaction instead.
      index=(target?.pageIndex??frame.$2).clamp(0,pages.length-1).toInt();
      selectedElement=null;selectedInk.clear();lasso.clear();
      removedAttachmentAnchors.clear();
      elementKeys.clear();tableCells.clear();releaseRemovedSessions();
      loadPage();if(padOpen){padOwner=rawPage;clampEasyAnchor();}if(!retainIme)resetDocumentAnchor();
      if(index==previousPage&&previousPages.length==pages.length&&previousAnchor>=0&&previousAnchor<pages.length){scrollAnchorPage=pages[previousAnchor] as Map;pageScroll.pendingOffset=previousOffset;}
      setState((){});elementRefresh.value++;
      pending=true;editSerial++;scheduleSave();
    }finally{flowApplying=false;}
    if(wasFocused&&!retainIme)WidgetsBinding.instance.addPostFrameCallback((_) {
      if(mounted&&mode=='text')focus.requestFocus();
    });
    WidgetsBinding.instance.addPostFrameCallback((_){
      if(!mounted)return;pageScroll.flush();
      if(target!=null)WidgetsBinding.instance.addPostFrameCallback((_){if(mounted)revealHistoryChange(target);});
      WidgetsBinding.instance.ensureVisualUpdate();
    });
  }

  void revealHistoryChange(LunaHistoryFocus target){
    if(!mounted||pinching||resizing||index!=target.pageIndex)return;
    final viewport=selectionViewport();
    final box=paperKeys[rawPage]?.currentContext?.findRenderObject();
    if(viewport==null||box is! RenderBox||!box.attached||!box.hasSize||
        !pageScroll.hasClients)return;
    final local=Offset(box.size.width*target.x,
        target.y.clamp(0.0,box.size.height).toDouble());
    final onScreen=box.localToGlobal(local);
    // Already visible? Don't force a distracting recenter for nearby edits.
    final safe=viewport.deflate(math.min(32.0,math.min(viewport.width,viewport.height)*.15));
    if(safe.contains(onScreen))return;
    final dy=onScreen.dy<safe.top||onScreen.dy>safe.bottom?onScreen.dy-viewport.center.dy:0.0;
    final scroll=pageScroll.position;
    final desired=(pageScroll.offset+dy/math.max(.01,zoom))
        .clamp(scroll.minScrollExtent,scroll.maxScrollExtent).toDouble();
    if((desired-pageScroll.offset).abs()>1) {
      unawaited(pageScroll.animateTo(desired,duration:const Duration(milliseconds:220),curve:Curves.easeOutCubic));
    }
    if(horizontalScroll.hasClients){
      final dx=onScreen.dx<safe.left||onScreen.dx>safe.right?onScreen.dx-viewport.center.dx:0.0;
      final horizontal=horizontalScroll.position;
      final wanted=(horizontalScroll.offset+dx/math.max(.01,zoom))
          .clamp(horizontal.minScrollExtent,horizontal.maxScrollExtent).toDouble();
      if((wanted-horizontalScroll.offset).abs()>24) {
        unawaited(horizontalScroll.animateTo(wanted,duration:const Duration(milliseconds:220),curve:Curves.easeOutCubic));
      }
    }
  }
  ValueNotifier<int> inkRevision(Map page)=>completedInkRefresh.putIfAbsent(page,()=>ValueNotifier<int>(0));
  void loadPage(){session(rawPage);selectedInk.clear();lasso.clear();}
  void changed({bool needsFlow=true}){if(Platform.isWindows)LunaWheelMotion.cancelAll();widget.vault.observeDraftEdit({...note,'title':title.text});if(padOpen&&needsFlow)refreshEasyPad();pending=true;editSerial++;widget.vault.lastEdit=DateTime.now();scheduleSave();if(needsFlow&&!flowApplying&&!closing){flowDirty.add(rawPage);scheduleFlow();}}
  void scheduleSave(){timer?.cancel();timer=Timer(const Duration(milliseconds:1200),(){if(pointer!=null||nativeBusy||padWriting||resizing||pinching||idleSaving||SettledTiles.interacting){scheduleSave();return;}unawaited(saveIdle());});}
  void captureDocument(){note['title']=title.text;updatePageDelta(rawPage,controller.document.toDelta().toJson());}
  Future<void> saveIdle()async{if(!pending||idleSaving||!mounted)return;flushFlow();idleSaving=true;final serial=editSerial,generation=saveGeneration;PreparedEditorSave? prepared;final sw=Stopwatch()..start();try{captureDocument();prepared=await widget.vault.prepareSave(pruneInactiveAttachments(note,removedAttachmentAnchors));if(!mounted||generation!=saveGeneration)return;if(pointer!=null||nativeBusy||padWriting||resizing||pinching||serial!=editSerial){scheduleSave();return;}if(prepared!=null&&!widget.vault.commitPrepared(prepared)){scheduleSave();return;}pending=false;}catch(_){if(mounted&&generation==saveGeneration){ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content:Text('Could not save the note yet. Your edits are retained; retrying.')));scheduleSave();}}finally{prepared?.discard();idleSaving=false;StorageMetrics.record(sw.elapsed);}}
  void save(){timer?.cancel();if(!closing&&(pointer!=null||nativeBusy||padWriting||resizing||pinching)){scheduleSave();return;}if(!closing)flushFlow();saveGeneration++;if(!pending)return;final sw=Stopwatch()..start();captureDocument();try{widget.vault.save(pruneInactiveAttachments(note,removedAttachmentAnchors));pending=false;}catch(_){widget.vault.protectDraft(note['id'] as String);rethrow;}StorageMetrics.record(sw.elapsed);}
  @override void didHaveMemoryPressure(){_pageScenes.clear();SettledTiles.clear();_AttachmentImagePool.clear();InkPainter.clearCache();widget.vault.clearHydrationCache();previewCache.clear();final unused=sessions.keys.where((p)=>!identical(p,rawPage)&&pageKeys[p]?.currentContext==null).toList();for(final p in unused){final old=sessions.remove(p);old?.dispose();} }
  @override void didChangeAppLifecycleState(AppLifecycleState state){if(state==AppLifecycleState.paused||state==AppLifecycleState.inactive||state==AppLifecycleState.detached){if(Platform.isWindows)LunaWheelMotion.cancelAll();finishStroke();nativeBusy=false;widget.vault.inkInProgress=false;save();}}
  void switchPage(int i,{bool reveal=true}){if(reveal&&Platform.isWindows)LunaWheelMotion.cancelAll();
    if(i<0||i>=pages.length||resizingPaper!=null)return;clearDocumentSelection();
    final target=pages[i] as Map;
    if(i!=index){if(padWriting||nativeBusy)return;final keepPad=padOpen;focus.unfocus();allowTextFocus();finishStroke();if(pending){captureDocument();scheduleSave();}setState((){index=i;selectedElement=null;loadPage();if(keepPad){padOwner=rawPage;padAnchor=const Offset(30,90);}});if(keepPad)WidgetsBinding.instance.addPostFrameCallback((_){if(mounted&&padOpen){clampEasyAnchor();refreshEasyPad();}});elementRefresh.value++;widget.vault.rememberView(note['id'] as String,index,padOpen?padPreviousZoom:zoom);}
    if(!reveal)return;
    final render=pageKeys[target]?.currentContext?.findRenderObject();
    if(!continuous||render is! RenderBox||!render.attached||!render.hasSize){
      setState(resetDocumentAnchor);return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_){if(!mounted||!identical(rawPage,target)||!pageScroll.hasClients||pinching)return;final r=pageKeys[target]?.currentContext?.findRenderObject();if(r is RenderBox&&r.attached&&r.hasSize){unawaited(pageScroll.position.ensureVisible(r,duration:const Duration(milliseconds:180)));}});
  }

  Json duplicatePage(Map raw){final p=copyJson(Map<String,dynamic>.from(raw));p.remove('flowContinuation');p.remove('flowJoin');final ids=<String,String>{};for(final kind in ['images','tables','audio']){for(final item in (p[kind] as List? ?? [])){final old=item['id'];if(old is String){final fresh=newId();ids[old]=fresh;item['id']=fresh;}}}for(final op in p['delta'] as List){final insert=op['insert'];if(insert is Map&&insert['custom'] is String){try{final data=jsonDecode(insert['custom'] as String) as Map;final id=data['luna-element'];if(ids.containsKey(id)){data['luna-element']=ids[id];insert['custom']=jsonEncode(data);}}catch(_){}}}return p;}
  void addPage(){if(resizingPaper!=null)return;clearDocumentSelection();save();pages.add(freshPage(rawPage));pending=true;switchPage(pages.length-1);changed();}
  void changeMode(String next){if(Platform.isWindows)LunaWheelMotion.cancelAll();if(padWriting||resizingPaper!=null)return;clearDocumentSelection();if(padOpen&&next!='ink')closeEasyWritingPad();finishStroke();flushFlow();if(pending)scheduleSave();if(next!='text')hideKeyboard();allowTextFocus();setState((){mode=next;if(next=='ink'){penTrayVisible=true;penTrayMinimized=false;}selectedElement=null;selectedInk.clear();lasso.clear();});elementRefresh.value++;if(next=='text')WidgetsBinding.instance.addPostFrameCallback((_){if(mounted&&mode=='text'){focus.requestFocus();session(rawPage).keyboardKey.currentState?.requestKeyboard();}});}
  @override void dispose(){paperResizeTicker?.dispose();widget.desktopLease?.release();dropSubscription?.cancel();holdShapeTimer?.cancel();HardwareKeyboard.instance.removeHandler(desktopKey);endDocumentDrag();closing=true;if(resizingPaper!=null){timeline.record(pages,index);if(resizingPaper!['height']!=paperResizeStart)pending=true;resizingPaper=null;resizing=false;}flowTimer?.cancel();WidgetsBinding.instance.removeObserver(this);finishStroke(notify:false);nativeBusy=false;widget.vault.inkInProgress=false;save();padOverlayRevision.dispose();padLiveCache.clear();_pageScenes.clear();widget.vault.rememberView(note['id'] as String,index,padOpen?padPreviousZoom:zoom,immediate:true);for(final p in sessions.values){p.dispose();}title.dispose();_pinchCamera.dispose();pageScroll.dispose();horizontalScroll.dispose();desktopFormatScroll.dispose();desktopFormatOverflow.dispose();elementRefresh.dispose();for(final n in geometryRefresh.values){n.dispose();}inkRepaint.dispose();for(final notifier in completedInkRefresh.values){notifier.dispose();}liveInkCache.clear();InkPainter.clearCache();super.dispose();}
  List<dynamic> cloneInk()=>jsonDecode(jsonEncode(ink)) as List<dynamic>;
  void snapshot(){flushFlow();}
  // Copy on write before mutating completed ink shared with lightweight history.
  void detachInk(){rawPage['ink']=cloneInk();}
  Json attachmentSnapshot(Map owner)=>{ 'delta':copyJsonValue(session(owner).controller.document.toDelta().toJson()),for(final kind in attachmentKinds)kind:copyJsonValue(owner[kind] as List? ?? [])};
  void applyAttachmentSnapshot(Map owner,Json state){
    final ps=session(owner);final next=Delta.fromJson(state['delta'] as List);final diff=ps.controller.document.toDelta().diff(next);
    // Programmatic transfers are a single cross-page action, not two local
    // Quill undo entries. Remote composition transforms existing text history.
    for(final kind in attachmentKinds){owner[kind]=copyJsonValue(state[kind]);}
    if(diff.isNotEmpty){
      final history=ps.controller.document.history;
      final previousIgnore=history.ignoreChange;
      final previousDelta=ps.controller.document.toDelta();
      history.ignoreChange=true;
      try{
        ps.controller.compose(diff,TextSelection.collapsed(offset:ps.controller.selection.extentOffset.clamp(0,math.max(0,deltaLayoutText(state['delta'] as List).length-1)).toInt()),q.ChangeSource.remote);
      }finally{history.ignoreChange=previousIgnore;}
      if(!previousIgnore){
        final applied=previousDelta.diff(ps.controller.document.toDelta());
        if(applied.isNotEmpty)history.transform(applied);
      }
    }
    updatePageDelta(owner,ps.controller.document.toDelta().toJson());
    for(final t in owner['tables'] as List? ?? []){final id=t['id'] as String;tableVersions[id]=(tableVersions[id]??0)+1;}
  }
  void commitAttachmentTransaction(Map<Map,Json> before,Map<Map,Json> after,String id){
    // Validate both documents before modifying either page.
    for(final state in after.values){final doc=q.Document.fromJson(state['delta'] as List);doc.close();}
    try{for(final e in after.entries){applyAttachmentSnapshot(e.key,e.value);}}
    catch(_){for(final e in before.entries){applyAttachmentSnapshot(e.key,e.value);}rethrow;}
    final actual=Map<Map,Json>.identity();for(final page in after.keys){actual[page]=attachmentSnapshot(page);}
    if(before.keys.every((p)=>jsonValuesEqual(before[p],actual[p])))return;
    timeline.record(pages,index);flowDirty.addAll(after.keys);changed();elementRefresh.value++;
  }
  Map? paperAtGlobal(Offset global){
    final view=viewportKey.currentContext?.findRenderObject();
    if(view is! RenderBox||!view.attached||!view.hasSize||!(Offset.zero&view.size).contains(view.globalToLocal(global)))return null;
    for(final p in pages.cast<Map>()){
      final b=paperKeys[p]?.currentContext?.findRenderObject();
      if(b is RenderBox&&b.attached&&b.hasSize&&(Offset.zero&b.size).contains(b.globalToLocal(global)))return p;
    }
    return null;
  }
  Map? dropPage(Map owner,Offset global){
    final viewport=viewportKey.currentContext?.findRenderObject();if(viewport is! RenderBox||!viewport.hasSize||!(Offset.zero&viewport.size).contains(viewport.globalToLocal(global)))return null;
    for(final p in pages.cast<Map>()){if(identical(p,owner))continue;final box=paperKeys[p]?.currentContext?.findRenderObject();if(box is RenderBox&&box.attached&&box.hasSize&&(Offset.zero&box.size).contains(box.globalToLocal(global)))return p;}final atViewport=viewport.globalToLocal(global);final ownerIndex=pages.indexOf(owner);if(atViewport.dy>viewport.size.height-28&&ownerIndex+1<pages.length)return pages[ownerIndex+1] as Map;if(atViewport.dy<28&&ownerIndex>0)return pages[ownerIndex-1] as Map;
    final box=paperKeys[owner]?.currentContext?.findRenderObject();if(box is RenderBox&&box.hasSize){final at=box.globalToLocal(global);final i=pages.indexOf(owner);if(at.dy>box.size.height&&i+1<pages.length)return pages[i+1] as Map;if(at.dy<0&&i>0)return pages[i-1] as Map;}
    return owner;
  }
  int dropOffset(Map owner,Offset global){
    final ps=session(owner);final spatial=ps.spatialKey.currentContext?.findRenderObject();if(spatial is SpatialRender&&spatial.attached&&spatial.hasSize)return spatial.hitText(spatial.globalToLocal(global)).clamp(0,ps.controller.document.length-1).toInt();return ps.controller.document.length-1;
  }
  void moveAttachment(Map owner,Map target,Map item,int offset,double horizontal,{double spacing=0,double? spatialTop}){
    final id=item['id'] as String;final kind=attachmentKinds.firstWhere((k)=>(owner[k] as List? ?? []).any((v)=>v['id']==id));
    final before=Map<Map,Json>.identity()..[owner]=attachmentSnapshot(owner);if(!identical(owner,target))before[target]=attachmentSnapshot(target);
    final after=Map<Map,Json>.identity();for(final e in before.entries){after[e.key]=copyJson(e.value);}
    final src=after[owner]!,dst=after[target]!;final old=src['delta'] as List;final oldOffset=lunaAnchorOffset(old,id);if(oldOffset==null)return;
    final moved=Map<String,dynamic>.from(copyJsonValue(item) as Map)..remove('freeX')..remove('freeY')..remove('y')..remove('spatialY');if(spatialTop!=null){moved['spatialY']=spatialTop;moved['anchorMode']='floating';}moved['x']=horizontal.clamp(0.0,1.0).toDouble();if(spacing>0)moved['y']=spacing;
    if(!identical(owner,target)&&(dst[kind] as List).any((v)=>v['id']==id))throw StateError('Attachment already exists on the target page');
    final removed=removeAttachmentBlock(old,id);src['delta']=removed;
    if(identical(owner,target)&&offset>oldOffset){offset-=deltaLayoutText(old).length-deltaLayoutText(removed).length;}
    (src[kind] as List).removeWhere((v)=>v['id']==id);(dst[kind] as List).add(moved);dst['delta']=insertAttachmentBlock(dst['delta'] as List,id,offset);
    commitAttachmentTransaction(before,after,id);
    final destination=pages.indexOf(target);if(destination!=index)switchPage(destination);chooseElement(id);changed();
  }
  Future<void> chooseAttachmentPage(Map owner,Map item)async{
    hideKeyboard();final dest=await showDialog<int>(context:context,builder:(c)=>LunaSimpleDialog(title:const Text('Move attachment to page'),children:[for(var i=0;i<pages.length;i++)if(!identical(pages[i],owner))SimpleDialogOption(onPressed:()=>Navigator.pop(c,i),child:Text('Page ${i+1}'))]));
    if(dest==null||!mounted||!pages.any((p)=>identical(p,owner))||dest>=pages.length)return;
    try{final target=pages[dest] as Map;moveAttachment(owner,target,item,session(target).controller.document.length-1,(item['x'] as num? ?? .5).toDouble());}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Could not move attachment: $e')));}
  }
  Future<bool> pasteTables(Map owner,{bool explicit=false})async{
    final ps=session(owner),selection=session(owner).controller.selection;
    final payload=await readClipboardPayload();
    if(payload?['tooLarge']==true){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Clipboard content is too large to import safely.')));return true;}
    final plain=payload?['text'] as String? ?? (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if(!mounted||!identical(rawPage,owner)||!selection.isValid||ps.controller.selection!=selection)return false;
    if(!explicit&&Platform.isWindows&&payload?['image'] is Uint8List){await addImage(clipboardBytes:payload!['image'] as Uint8List);return true;}
    // Clone Luna embeds on internal copy/paste instead of reusing object IDs.
    final internal=ps.controller.pasteDelta.toJson();final copied=internal.map((op)=>lunaAnchorId(op['insert'])).whereType<String>().toList();final isInternal=plain!=null&&plain==ps.controller.pastePlainText&&copied.isNotEmpty;final htmlText=payload?['html'] as String?;if(!isInternal&&htmlText?.toLowerCase().contains('<table')!=true&&(plain?.contains('\t')!=true))return false;
    final before=attachmentSnapshot(owner),after=copyJson(before);final inserted=Delta();String? lastId;
    if(isInternal){
      for(final op in internal){final value=op['insert'],id=lunaAnchorId(op['insert']);if(id==null){inserted.insert(value,(op['attributes'] as Map?)?.cast<String,dynamic>());continue;}
        Map? source;String? kind;for(final page in pages.cast<Map>()){for(final k in attachmentKinds){for(final candidate in page[k] as List? ?? []){if(candidate['id']==id){source=candidate as Map;kind=k;break;}}}}
        if(source==null){for(final record in widget.vault.records.values){for(final page in record['pages'] as List? ?? []){for(final k in attachmentKinds){for(final candidate in page[k] as List? ?? []){if(candidate['id']==id){source=candidate as Map;kind=k;break;}}}}}}if(source==null||kind==null){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('The copied attachment is unavailable. Copy it again from its original notebook.')));return true;}final clone=Map<String,dynamic>.from(copyJsonValue(source) as Map);final fresh=newId();clone['id']=fresh;(after[kind] as List).add(clone);inserted.insert({'custom':jsonEncode({'luna-element':fresh})});lastId=fresh;
      }
    }else{
      final markup=payload?['html'] as String?;final parts=await compute(parseClipboardPayload,{'html':markup,'text':plain,'explicit':explicit?'1':null});
      if(!mounted||!identical(owner,rawPage)||ps.controller.selection!=selection||!jsonValuesEqual(before,attachmentSnapshot(owner)))return true;if(parts.isEmpty){if(markup?.toLowerCase().contains('<table')==true){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Table could not be imported safely. Try a smaller cell range.')));return true;}return false;}
      for(final part in parts){final table=part.table;if(table==null){inserted.insert(part.text!);continue;}final id=newId();(after['tables'] as List).add({'id':id,'rows':table.rows,'cellStyles':table.styles,'h':math.max(140.0,table.rows.length*42.0),'w':.95});if(inserted.isEmpty||inserted.last.data is! String||!(inserted.last.data as String).endsWith('\n'))inserted.insert('\n');inserted.insert({'custom':jsonEncode({'luna-element':id})});inserted.insert('\n');lastId=id;}
    }
    if(lastId==null)return false;
    try{final old=Delta.fromJson(before['delta'] as List);final max=ps.controller.document.length-1;final start=selection.start.clamp(0,max).toInt(),end=selection.end.clamp(start,max).toInt();final change=Delta()..retain(start);for(final op in inserted.toList()){change.push(op);}if(end>start)change.delete(end-start);after['delta']=old.compose(change).toJson();commitAttachmentTransaction(Map<Map,Json>.identity()..[owner]=before,Map<Map,Json>.identity()..[owner]=after,lastId);chooseElement(lastId);return true;}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Could not paste table: $e')));return true;}
  }
  void rememberElementEdit(Map owner,Map item,Json before,{bool rows=false,String? coalesceKey}){
    if(jsonValuesEqual(before,elementState(item,rows:rows)))return;
    // Cell typing uses the existing text-flow debounce; discrete object edits
    // commit immediately to the single document timeline.
    if(coalesceKey==null)timeline.record(pages,documentPageIndex(owner));
  }
  void undo(){finishStroke();restoreTimeline(false);}
  void redo(){finishStroke();restoreTimeline(true);}
  List<double> point(PointerEvent e,double w)=>[(e.localPosition.dx/w).clamp(0.0,1.0).toDouble(),e.localPosition.dy.clamp(0.0,(rawPage['height'] as num).toDouble()).toDouble(), widget.vault.preferences['stylusPressure']!=false?stylusPressure(e):.5];
  void eraseAt(Offset p,double w){if(penTool=='area'){final result=<dynamic>[];for(final stroke in ink){final bounds=InkPainter.strokeBounds(stroke as Map);final radius=math.max(8.0,width*3);if(!Rect.fromLTRB(bounds.left*w,bounds.top,bounds.right*w,bounds.bottom).inflate(radius).contains(p)||!(stroke['points'] as List).any((a)=>(Offset((a[0] as num).toDouble()*w,(a[1] as num).toDouble())-p).distance<radius)){result.add(stroke);continue;}final run=<dynamic>[];void flush(){if(run.isNotEmpty){result.add({...Map<String,dynamic>.from(stroke),'points':List<dynamic>.from(run)});run.clear();}}for(final a in stroke['points'] as List){if((Offset((a[0] as num).toDouble()*w,(a[1] as num).toDouble())-p).distance<math.max(8,width*3)){flush();}else{run.add(a);}}flush();}ink..clear()..addAll(result);return;}ink.removeWhere((s){final bounds=InkPainter.strokeBounds(s as Map);if(!Rect.fromLTRB(bounds.left*w,bounds.top,bounds.right*w,bounds.bottom).inflate(18).contains(p))return false;final pts=s['points'] as List;Offset? prev;for(final a in pts){final v=Offset((a[0] as num).toDouble()*w,(a[1] as num).toDouble());if((v-p).distance<18)return true;if(prev!=null){final d=v-prev;final l=d.distanceSquared;final t=l==0?0.0:(((p-prev).dx*d.dx+(p-prev).dy*d.dy)/l).clamp(0.0,1.0).toDouble();if((prev+d*t-p).distance<18)return true;}prev=v;}return false;});}
  void clearInkOnPage()async{final yes=await showDialog<bool>(context:context,builder:(c)=>LunaAlertDialog(title:const Text('Clear page drawings?'),content:const Text('Remove all handwriting and drawing strokes from this page? Text and attachments are kept.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),TextButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Clear'))]));if(yes!=true||!mounted)return;snapshot();detachInk();setState(()=>ink.clear());timeline.record(pages,index);inkRevision(rawPage).value++;changed(needsFlow:false);}
  StyleStrokeIndex? styleIndex;
  final styledIndices=<int>{};Offset? stylePrevious;
  String get styleBrush=>widget.vault.preferences['changeStyleBrush'] as String? ?? 'keep';
  void styleAt(Offset at,double w){
    final from=stylePrevious??at;stylePrevious=at;final radius=(12*w/(basePageWidth*zoom)).clamp(3.0,48.0).toDouble();
    final candidates=styleIndex?.query(Rect.fromPoints(from,at).inflate(radius))??const <int>[];var altered=false;
    for(final i in candidates){if(styledIndices.contains(i)||i>=ink.length)continue;final old=ink[i] as Map;if(old['locked']==true)continue;final points=old['points'] as List? ?? const [];
      final tolerance=radius+((old['width'] as num? ?? 2.5).toDouble()/2);
      if(!inkPathTouched(points.map((p)=>Offset((p[0] as num).toDouble()*w,(p[1] as num).toDouble())),from,at,tolerance))continue;
      styledIndices.add(i);final next=restyleNoteStroke(old,inkColor,width,styleBrush);if(old['color']!=next['color']||old['width']!=next['width']||old['tool']!=next['tool']||old['highlight']!=next['highlight']){ink[i]=next;altered=true;}
    }if(altered)inkRevision(rawPage).value++;
  }
  void clearStyleGesture(){styleIndex=null;stylePrevious=null;styledIndices.clear();}
  void onSharedPen(String tool,int color,double thickness,double opacity){if(padWriting)return;if(penTool!=tool)pickPen(tool);setState((){inkColor=color;width=thickness;penOpacity=opacity;lastInkPen=tool;});savePens();}
  void toggleLasso(){if(penTool=='lasso'){pickPen(lastInkPen);setState(()=>selectedInk.clear());}else{lastInkPen=penTool;pickPen('lasso');}}
  void pickPen(String value,{double? size}){if(padWriting)return;if(padOpen&&(value=='lasso'||value==changeStyleTool||['line','rectangle','ellipse'].contains(value)))closeEasyWritingPad();finishStroke();setState((){penPresets[penTool]=[inkColor,width,penOpacity,nibAngle];penTool=value;if(value!='lasso'&&!isShape)lastInkPen=value;inkColor=penPresets[value]?[0].toInt()??(value=='highlighter'?0xffffeb3b:inkColor);width=penPresets[value]?[1].toDouble()??size??2.5;final preset=penPresets[value];penOpacity=preset!=null&&preset.length>2?preset[2].toDouble():1;nibAngle=preset!=null&&preset.length>3?preset[3].toDouble():45;selectedInk.clear();lasso.clear();});savePens();}
  Rect? selectionBounds(double w){Rect? result;for(final i in selectedInk){if(i>=ink.length)continue;final b=InkPainter.strokeBounds(ink[i] as Map);final r=Rect.fromLTRB(b.left*w,b.top,b.right*w,b.bottom).inflate(1);result=result==null?r:result.expandToInclude(r);}return movingSelection?result?.shift(lassoTranslation):result;}
  List<Widget> lassoHandles(double w){final b=selectionBounds(w)?.inflate(8);if(b==null)return [];final gripZoom=zoom*basePageWidth/w;final accent=Theme.of(context).colorScheme.primary;
    Widget h(Offset p,String kind,IconData icon){return Positioned(key:ValueKey('lasso-$kind'),left:p.dx-22/gripZoom,top:p.dy-22/gripZoom,child:GestureDetector(behavior:HitTestBehavior.opaque,onPanStart:(_){hideKeyboard();snapshot();rawPage['ink']=List<dynamic>.of(ink);transformOriginal=cloneInk();transformStart=b;transformDelta=Offset.zero;transformHandle=p;setState(()=>resizing=true);},onPanUpdate:(e){if(transformOriginal==null||transformStart==null)return;transformDelta+=e.delta;final delta=transformDelta;final r=transformStart!;final original=transformOriginal!;double sx=1,sy=1,ang=0;Offset anchor=r.center;switch(kind){case 'move':break;case 'rotate':final u=transformHandle-r.center;final v=u+delta;ang=math.atan2(v.dy,v.dx)-math.atan2(u.dy,u.dx);final snap=(ang/(math.pi/2)).round()*(math.pi/2);if((ang-snap).abs()<.045)ang=snap;liveRotation=ang;break;case 'left':anchor=r.centerRight;sx=(1-delta.dx/r.width).clamp(.15,8).toDouble();break;case 'right':anchor=r.centerLeft;sx=(1+delta.dx/r.width).clamp(.15,8).toDouble();break;case 'bottom':anchor=r.topCenter;sy=(1+delta.dy/r.height).clamp(.15,8).toDouble();break;case 'top':anchor=r.bottomCenter;sy=(1-delta.dy/r.height).clamp(.15,8).toDouble();break;default:anchor=Offset(kind.contains('l')?r.right:r.left,kind.contains('t')?r.bottom:r.top);final corner=transformHandle-anchor;final moved=corner+delta;final k=(corner.distanceSquared<1?1.0:(corner.dx*moved.dx+corner.dy*moved.dy)/corner.distanceSquared).clamp(.15,8).toDouble();sx=k;sy=k;}
    setState((){for(final i in selectedInk){if(i>=ink.length||i>=original.length)continue;final source=original[i] as Map;final stroke=Map<dynamic,dynamic>.of(ink[i] as Map);ink[i]=stroke;final transformed=<List<double>>[];for(final pt in source['points'] as List){final point=Offset((pt[0] as num).toDouble()*w,(pt[1] as num).toDouble());final d=point-anchor;final next=kind=='move'?point+delta:anchor+Offset(d.dx*sx*math.cos(ang)-d.dy*sy*math.sin(ang),d.dx*sx*math.sin(ang)+d.dy*sy*math.cos(ang));transformed.add([(next.dx/w).clamp(0.0,1.0).toDouble(),next.dy.clamp(0.0,(rawPage['height'] as num).toDouble()).toDouble(),(pt[2] as num).toDouble()]);}stroke['points']=transformed;if(kind.startsWith('c'))stroke['width']=(source['width'] as num)*sx;}});inkRevision(rawPage).value++;},onPanEnd:(_){setState((){liveRotation=null;resizing=false;transformOriginal=null;});timeline.record(pages,index);changed(needsFlow:false);},onPanCancel:(){setState((){if(transformOriginal!=null)rawPage['ink']=transformOriginal!;transformOriginal=null;liveRotation=null;resizing=false;});inkRevision(rawPage).value++;if(pending)scheduleSave();},child:kind=='rotate'?RotationGripSurface(color:accent,zoom:gripZoom,angle:liveRotation):SizedBox(width:44/gripZoom,height:44/gripZoom,child:Center(child:SizedBox.square(dimension:20/gripZoom,child:CustomPaint(painter:MinimalAttachmentGrip(kind.startsWith('c')?kind.substring(1):kind,accent,20/gripZoom)))))));}
    return [h(b.topLeft,'ctl',Icons.open_in_full),h(b.topRight,'ctr',Icons.open_in_full),h(b.bottomLeft,'cbl',Icons.open_in_full),h(b.bottomRight,'cbr',Icons.open_in_full),h(b.centerLeft,'left',Icons.swap_horiz),h(b.centerRight,'right',Icons.swap_horiz),h(b.bottomCenter,'bottom',Icons.swap_vert),h(b.topCenter,'top',Icons.swap_vert),h(b.topCenter-Offset(0,29.5/gripZoom),'rotate',Icons.rotate_right)];}
  void deleteSelection(){finishStroke();if(selectedInk.isEmpty)return;snapshot();setState((){final ids=selectedInk.toList()..sort((a,b)=>b.compareTo(a));for(final i in ids){if(i<ink.length)ink.removeAt(i);}selectedInk.clear();lasso.clear();});timeline.record(pages,index);inkRevision(rawPage).value++;changed(needsFlow:false);}
  void updateShape(Offset end,double w){final a=shapeStart!;final r=Rect.fromPoints(a,end);List<Offset> pts;
    switch(penTool){case 'rectangle':pts=[r.topLeft,r.topRight,r.bottomRight,r.bottomLeft,r.topLeft];break;
    case 'ellipse':pts=List.generate(49,(i)=>r.center+Offset(math.cos(i*math.pi/24)*r.width/2,math.sin(i*math.pi/24)*r.height/2));break;
    default:pts=[a,end];}
    if(currentStroke!=null)currentStroke!['points']=pts.map((o)=>[o.dx/w,o.dy,1.0]).toList();
  }
  void beginNativeInk(){if(!mounted)return;if(Platform.isWindows)LunaWheelMotion.cancelAll();if(flowDirty.isNotEmpty||flowRecord)flushFlow();SettledTiles.interaction();nativeBusy=true;widget.vault.inkInProgress=true;widget.vault.lastEdit=DateTime.now();timer?.cancel();}
  void cancelNativeInk(){if(!mounted)return;SettledTiles.interaction();nativeBusy=false;widget.vault.inkInProgress=false;if(pending)scheduleSave();}
  void commitNativeInk(Map raw,double w,Json style,List<double> samples,{bool heldAtEnd=false}){
    SettledTiles.interaction();nativeBusy=false;widget.vault.inkInProgress=false;
    if(!mounted||!pages.any((p)=>identical(p,raw)))return;
    final points=nativeInkPoints(samples,pageWidth:w);
    if(points.isEmpty){if(pending)scheduleSave();return;}
    final strokes=raw['ink'] as List;
    // New native strokes use the same nominal width as the preview.
    final converted=<String,dynamic>{...style,'points':points};
    if(heldAtEnd&&style['tool']!='highlighter'){
      final match=lunaRecognizeHeldStroke([for(final p in points)Offset(p[0]*w,p[1])]);
      if(match!=null){converted['tool']=match.kind;converted['smooth']=0.0;converted['points']=[for(final p in match.points)<double>[p.dx/w,p.dy,1.0]];}
    }
    strokes.add(converted);
    final before=raw['height'];for(final pt in points){pt[0]=pt[0].clamp(0.0,1.0).toDouble();pt[1]=pt[1].clamp(0.0,(raw['height'] as num).toDouble()).toDouble();}
    final i=pages.indexWhere((p)=>identical(p,raw));
    timeline.recordInkAppend(pages,i);
    changed(needsFlow:false);inkRevision(raw).value++;
    if(i!=index)switchPage(i,reveal:false);else if(!penTrayMinimized&&!padOpen){setState(()=>penTrayMinimized=true);}else if(before!=raw['height'])setState((){});
  }
  bool get canHoldToShape=>!eraser&&!highlighter&&penTool!='lasso'&&!isShape;
  void cancelHeldPreview({bool restore=true}){
    holdShapeTimer?.cancel();holdShapeTimer=null;
    if(restore&&shapePreviewActive&&currentStroke!=null&&freehandBeforeShape!=null){
      currentStroke!['points']=freehandBeforeShape;currentStroke!['tool']=penTool;
      currentStroke!['smooth']=(widget.vault.preferences['strokeSmoothing'] as num? ?? .65).toDouble();
      liveInkCache.clear();inkRepaint.value++;
    }
    freehandBeforeShape=null;shapePreviewActive=false;
  }
  void scheduleHeldShape(){
    holdShapeTimer?.cancel();if(!canHoldToShape||pointer==null||currentStroke==null)return;
    holdShapeTimer=Timer(const Duration(milliseconds:500),(){
      if(!mounted||pointer==null||currentStroke==null||shapePreviewActive||!canHoldToShape)return;
      final current=currentStroke!['points'] as List;
      final match=lunaRecognizeHeldStroke([for(final p in current)Offset((p[0] as num).toDouble()*selectionWidth,(p[1] as num).toDouble())]);
      if(match==null)return;
      freehandBeforeShape=List<dynamic>.from(current);shapePreviewActive=true;
      currentStroke!['tool']=match.kind;currentStroke!['smooth']=0.0;
      currentStroke!['points']=[for(final p in match.points)<double>[p.dx/selectionWidth,p.dy,1.0]];
      liveInkCache.clear();inkRepaint.value++;
    });
  }
  void start(PointerDownEvent e,double w){if(e.kind==ui.PointerDeviceKind.mouse&&(e.buttons&kPrimaryButton)==0)return;InkInputMetrics.record(e);
    if(pointer!=null||nativeBusy||pinching||(e.kind==ui.PointerDeviceKind.touch&&touches.isNotEmpty))return;
    if(e.kind==ui.PointerDeviceKind.touch&&!fingerDrawingEnabled&&penTool!=changeStyleTool){scrollPointer??=e.pointer;return;}
    if(flowDirty.isNotEmpty||flowRecord)flushFlow();lastInkMotion=DateTime.now();lastInkMotionAt=e.localPosition;pointer=e.pointer;widget.vault.inkInProgress=true;widget.vault.lastEdit=DateTime.now();strokeIsTouch=e.kind==ui.PointerDeviceKind.touch;selectionWidth=w;timer?.cancel();beforeStroke=List<dynamic>.of(ink);
    if(penTool==changeStyleTool){clearStyleGesture();rawPage['ink']=List<dynamic>.of(ink);styleIndex=StyleStrokeIndex(ink,w,InkPainter.strokeBounds);styleAt(e.localPosition,w);return;}
    if(penTool=='lasso'){
      movingSelection=!selectionLockedInk&&(selectionBounds(w)?.inflate(14).contains(e.localPosition)??false);
      if(movingSelection){lassoGlobalOrigin=e.position;shapeStart=e.localPosition;rawPage['ink']=List<dynamic>.of(ink);lassoTranslation=Offset.zero;setState((){});inkRevision(rawPage).value++;}else{setState((){selectedInk.clear();shapeStart=e.localPosition;lasso..clear()..add(e.localPosition);});}return;
    }
    if(eraser){rawPage['ink']=List<dynamic>.of(ink);setState(()=>eraseAt(e.localPosition,w));inkRevision(rawPage).value++;}else{
      currentStroke={'color':inkColor,'width':width,'highlight':highlighter,'tool':penTool,'angle':nibAngle,'opacity':penOpacity,'pressureWidth':widget.vault.preferences['stylusPressure']!=false,'points':[point(e,w)],'smooth':isShape?0.0:(widget.vault.preferences['strokeSmoothing'] as num? ?? .65).toDouble()};
      if(isShape)shapeStart=e.localPosition;inkRepaint.value++;scheduleHeldShape();
    }
  }
  void move(PointerMoveEvent e,double w){InkInputMetrics.record(e);
    if(pinching)return;
    if(!canvasLocked&&e.pointer==scrollPointer&&pointer==null&&pageScroll.hasClients){final scale=basePageWidth/w;final pos=pageScroll.position;pageScroll.jumpTo((pos.pixels-e.delta.dy*scale).clamp(pos.minScrollExtent,pos.maxScrollExtent).toDouble());if(horizontalScroll.hasClients){final h=horizontalScroll.position;horizontalScroll.jumpTo((h.pixels-e.delta.dx*scale).clamp(h.minScrollExtent,h.maxScrollExtent).toDouble());}return;}
    if(e.pointer!=pointer)return;
    if(penTool==changeStyleTool){styleAt(e.localPosition,w);return;}
    if(lastInkMotionAt==null||(e.localPosition-lastInkMotionAt!).distance>3){lastInkMotionAt=e.localPosition;lastInkMotion=DateTime.now();cancelHeldPreview();}
    if(!eraser&&penTool!='lasso'&&!isShape&&currentStroke!=null){final points=currentStroke!['points'] as List;final sample=point(e,w);final last=points.last as List;if(last[0]!=sample[0]||last[1]!=sample[1]||last[2]!=sample[2]){points.add(sample);inkRepaint.value++;scheduleHeldShape();}return;}
    if(penTool=='lasso'){
      if(movingSelection){final b=selectionBounds(w)?.shift(-lassoTranslation);if(b!=null&&shapeStart!=null){lassoTranslation=boundedInkDrag(b,e.localPosition-shapeStart!,Size(w,(rawPage['height'] as num).toDouble()));}}
      else{if(rectangleLasso&&lasso.isNotEmpty){final r=Rect.fromPoints(shapeStart??lasso.first,e.localPosition);lasso..clear()..addAll([r.topLeft,r.topRight,r.bottomRight,r.bottomLeft]);}else{lasso.add(e.localPosition);}}
      inkRepaint.value++;return;
    }
    setState((){if(eraser){eraseAt(e.localPosition,w);inkRevision(rawPage).value++;}else if(isShape&&shapeStart!=null){updateShape(e.localPosition,w);inkRepaint.value++;}else{(currentStroke?['points'] as List?)?.add(point(e,w));}});
  }
  bool transferSelectedInk(Offset global){
    final origin=lassoGlobalOrigin;if(origin==null||(global-origin).distance<2)return false;
    final owner=rawPage,target=paperAtGlobal(global);
    if(target==null||identical(owner,target))return false;
    final source=paperKeys[owner]?.currentContext?.findRenderObject(),dest=paperKeys[target]?.currentContext?.findRenderObject();
    if(source is! RenderBox||dest is! RenderBox||!source.attached||!dest.attached||!source.hasSize||!dest.hasSize)return false;
    final ids=selectedInk.where((i)=>i>=0&&i<ink.length).toSet();
    final moved=transferInkSelection([for(var i=0;i<ink.length;i++)if(ids.contains(i))ink[i] as Map],selectionWidth,dest.size,(p)=>dest.globalToLocal(source.localToGlobal(p)+global-origin));
    // A rejected cross-page drop is a no-op, not a clipped same-page move.
    if(moved==null)return true;
    final rest=[for(var i=0;i<ink.length;i++)if(!ids.contains(i))ink[i]];
    final next=[...(target['ink'] as List),...moved];
    owner['ink']=rest;target['ink']=next;inkRevision(owner).value++;
    index=pages.indexOf(target);loadPage();
    return true;
  }
  void finishStroke({bool notify=true,Offset? dropGlobal}){
    if(pointer==null)return;
    final selecting=penTool=='lasso'&&!movingSelection;final wasHeight=rawPage['height'];final ordinary=currentStroke!=null&&!isShape;
    if(ordinary&&!highlighter&&!shapePreviewActive&&currentStroke!=null&&DateTime.now().difference(lastInkMotion).inMilliseconds>=500){final points=currentStroke!['points'] as List;final result=lunaRecognizeHeldStroke([for(final v in points)Offset((v[0] as num).toDouble()*selectionWidth,(v[1] as num).toDouble())]);if(result!=null){currentStroke!['tool']=result.kind;currentStroke!['smooth']=0.0;currentStroke!['points']=[for(final pt in result.points)[pt.dx/selectionWidth,pt.dy,1.0]];}}
    if(selecting&&lasso.length>=3){final path=Path()..addPolygon(lasso,true);final bounds=path.getBounds();for(int i=0;i<ink.length;i++){final b=InkPainter.strokeBounds(ink[i] as Map);if(!bounds.overlaps(Rect.fromLTRB(b.left*selectionWidth,b.top,b.right*selectionWidth,b.bottom).inflate(2)))continue;if((ink[i]['points'] as List).any((p)=>path.contains(Offset((p[0] as num).toDouble()*selectionWidth,(p[1] as num).toDouble()))))selectedInk.add(i);}}
    final crossed=movingSelection&&dropGlobal!=null&&transferSelectedInk(dropGlobal);
    if(movingSelection&&!crossed&&lassoTranslation!=Offset.zero){final dx=lassoTranslation.dx/selectionWidth,dy=lassoTranslation.dy;for(final i in selectedInk){if(i>=ink.length)continue;final old=ink[i] as Map;ink[i]={...old,'points':[for(final p in old['points'] as List)[(p[0] as num)+dx,(p[1] as num)+dy,p[2]]]};}}
    lassoTranslation=Offset.zero;lasso.clear();
    if(!selecting){if(currentStroke!=null){for(final p in currentStroke!['points'] as List){p[0]=(p[0] as num).clamp(0.0,1.0).toDouble();p[1]=(p[1] as num).clamp(0.0,(rawPage['height'] as num).toDouble()).toDouble();}ink.add(currentStroke);timeline.recordInkAppend(pages,index);}else{timeline.record(pages,index);}changed(needsFlow:false);}else if(pending){changed(needsFlow:false);}
    clearStyleGesture();cancelHeldPreview(restore:false);pointer=null;widget.vault.inkInProgress=false;currentStroke=null;beforeStroke=null;shapeStart=null;lassoGlobalOrigin=null;movingSelection=false;liveInkCache.clear();if(notify&&mounted){inkRepaint.value++;inkRevision(rawPage).value++;if(ordinary&&!penTrayMinimized&&!padOpen){setState(()=>penTrayMinimized=true);}else if(!ordinary||wasHeight!=rawPage['height'])setState((){});}
  }
  void cancelStroke(){if(pointer==null)return;clearStyleGesture();cancelHeldPreview();final changedInk=penTool!='lasso'||movingSelection;setState((){if(changedInk)rawPage['ink']=beforeStroke??[];lasso.clear();selectedInk.clear();});pointer=null;widget.vault.inkInProgress=false;currentStroke=null;beforeStroke=null;shapeStart=null;lassoGlobalOrigin=null;movingSelection=false;lassoTranslation=Offset.zero;inkRevision(rawPage).value++;liveInkCache.clear();inkRepaint.value++;if(pending)scheduleSave();}
  Future<void> chooseWidth() async {double value=width;final result=await showDialog<double>(context:context,builder:(c)=>StatefulBuilder(builder:(c,update)=>LunaAlertDialog(title:const Text('Stroke thickness'),content:Column(mainAxisSize:MainAxisSize.min,children:[Text('${value.toStringAsFixed(1)} pt'),Slider(value:value,min:1,max:24,onChanged:(v)=>update(()=>value=v))]),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),TextButton(onPressed:()=>Navigator.pop(c,value),child:const Text('Apply'))])));if(result!=null&&mounted)setState(()=>width=result);}
  Future<void> chooseInk() async {final selected=await showDialog<int>(context:context,builder:(ctx)=>LunaAlertDialog(title:const Text('Ink color'),content:Wrap(spacing:12,runSpacing:12,children:[0xff202124,0xff1459c7,0xffcf3333,0xff23946b,0xffdcb12c,0xff8744b5,0xffffffff].map((c)=>InkWell(onTap:()=>Navigator.pop(ctx,c),child:CircleAvatar(backgroundColor:Color(c),child:c==inkColor?const Icon(Icons.check,color:Colors.grey):null))).toList())));if(selected!=null&&mounted)setState(()=>inkColor=selected);}
  void migrateEmbeds(Map rawPage)=>migratePageEmbeds(rawPage);
  void insertElement(String kind,Json item){clearDocumentSelection();
    if(kind=='images')item['anchorMode']??='flow';
    final owner=rawPage,id=item['id'] as String;final before=attachmentSnapshot(owner),after=copyJson(before);
    final offset=controller.selection.start.clamp(0,controller.document.length-1).toInt();final spatial=session(owner).spatialKey.currentContext?.findRenderObject();if(spatial is SpatialRender&&spatial.flow!=null){item['spatialY']=spatial.flow!.anchorY(offset);}(after[kind] as List).add(item);after['delta']=insertAttachmentBlock(after['delta'] as List,id,offset);
    final wasTyping=mode=='text'&&selectedElement==null;final mapped=caretAfterAttachmentInsertion(before['delta'] as List,after['delta'] as List,offset);
    if(!wasTyping)hideKeyboard();commitAttachmentTransaction(Map<Map,Json>.identity()..[owner]=before,Map<Map,Json>.identity()..[owner]=after,id);
    if(wasTyping){chooseElement(null);controller.updateSelection(TextSelection.collapsed(offset:mapped.clamp(0,controller.document.length-1).toInt()),q.ChangeSource.local);focus.requestFocus();}
    else{final position=lunaAnchorOffset(owner['delta'] as List,id);if(position!=null){controller.updateSelection(TextSelection.collapsed(offset:math.min(position+2,controller.document.length-1)),q.ChangeSource.local);}chooseElement(id);}changed();
  }
  Map? attachmentById(Map owner,String id){for(final kind in attachmentKinds){for(final item in owner[kind] as List? ?? []){if(item['id']==id)return item as Map;}}return null;}
  Widget renderSingleElement(String id,Map owner,double available,{bool preview=false}){for(final kind in attachmentKinds){final items=owner[kind] as List? ?? [];final i=items.indexWhere((x)=>x['id']==id);if(i>=0)return kind=='images'?imageTile(i,owner,floatingWidth:available,preview:preview):kind=='audio'?audioTile(i,owner,floatingWidth:available,preview:preview):tableTile(i,owner,floatingWidth:available,preview:preview);}return const SizedBox.shrink();}
  Future<void> addImage({String? droppedPath,Uint8List? clipboardBytes}) async {try{final owner=rawPage;final Uint8List original;if(clipboardBytes!=null){original=clipboardBytes;}else if(Platform.isWindows){final picked=droppedPath==null?await FilePicker.platform.pickFiles(type:FileType.image):null;final path=droppedPath??picked?.files.single.path;if(path==null||!mounted)return;final file=File(path);if(await file.length()>64*1024*1024)throw const FormatException('Image exceeds 64 MiB');original=await file.readAsBytes();}else{final picked=await ImagePicker().pickImage(source:ImageSource.gallery,maxWidth:1800,maxHeight:1800,imageQuality:85);if(picked==null||!mounted)return;original=await picked.readAsBytes();}if(!mounted)return;final bytes=await cropPhoto(context,original);if(bytes==null||!mounted)return;if(bytes.length>8*1024*1024)throw Exception('Image is too large (8 MB limit).');final decoded=await ui.instantiateImageCodec(bytes);double ratio=1;try{final frame=await decoded.getNextFrame();ratio=frame.image.width/math.max(1,frame.image.height);frame.image.dispose();}finally{decoded.dispose();}if(!mounted)return;final logical=(rawPage['paperWidth'] as num? ?? basePageWidth).toDouble();final maxW=math.max(40.0,logical-64);final initialW=math.min(maxW*.85,math.max(80.0,((rawPage['height'] as num).toDouble()-100)*ratio));final id=newId();final encoded=await compute(base64Encode,bytes);if(!mounted||!identical(rawPage,owner))return;insertElement('images',{'id':id,'data':encoded,'w':initialW/maxW,'h':initialW/ratio,'aspect':ratio});}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}}
  Future<void> addTable() async {var rows=3,cols=2;final shape=await showDialog<(int,int)>(context:context,builder:(c)=>StatefulBuilder(builder:(c,update)=>LunaAlertDialog(title:const Text('Insert table'),content:Column(mainAxisSize:MainAxisSize.min,children:[Row(children:[const Expanded(child:Text('Rows')),IconButton(onPressed:rows>1?()=>update(()=>rows--):null,icon:const Icon(Icons.remove)),Text('$rows'),IconButton(onPressed:rows<30?()=>update(()=>rows++):null,icon:const Icon(Icons.add))]),Row(children:[const Expanded(child:Text('Columns')),IconButton(onPressed:cols>1?()=>update(()=>cols--):null,icon:const Icon(Icons.remove)),Text('$cols'),IconButton(onPressed:cols<12?()=>update(()=>cols++):null,icon:const Icon(Icons.add))])]),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,(rows,cols)),child:const Text('Insert'))])));if(shape!=null&&mounted){final id=newId();insertElement('tables',{'id':id,'rows':List.generate(shape.$1,(_)=>List.filled(shape.$2,'',growable:true)),'h':math.max(140.0,shape.$1*42.0)});}}
  Future<void> removePage({int? at}) async {clearDocumentSelection();final target=at??index;if(target<0||target>=pages.length)return;final yes=await showDialog<bool>(context:context,builder:(c)=>LunaAlertDialog(title:const Text('Remove this page?'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),TextButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Remove'))]));if(yes!=true||!mounted||target>=pages.length)return;focus.unfocus();finishStroke();final old=pages[target] as Map;save();final actualTarget=pages.indexWhere((p)=>identical(p,old));if(actualTarget<0)return;final oldSession=sessions.remove(old);setState((){removedPages.add(copyJson(Map<String,dynamic>.from(old)));removedPagePositions.add(actualTarget);pages.removeAt(actualTarget);if(pages.isEmpty)pages.add(freshPage(old));if(actualTarget<index)index--;index=math.min(index,pages.length-1);selectedElement=null;loadPage();resetDocumentAnchor();});removedAttachmentAnchors.remove(old);previewCache.remove(old);final oldInk=completedInkRefresh.remove(old);WidgetsBinding.instance.addPostFrameCallback((_){oldInk?.dispose();});pageKeys.remove(old);paperKeys.remove(old);WidgetsBinding.instance.addPostFrameCallback((_){oldSession?.dispose();});changed();}
  Future<void> moveFolder() async {final folders=widget.vault.records.values.where((r)=>r['kind']=='folder'&&r['deleted']!=true);final id=await showDialog<String>(context:context,builder:(c)=>LunaSimpleDialog(title:const Text('Move to folder'),children:[SimpleDialogOption(onPressed:()=>Navigator.pop(c,''),child:const Text('Uncategorized')),...folders.map((f)=>SimpleDialogOption(onPressed:()=>Navigator.pop(c,f['id']),child:Text(f['title'] as String)))]));if(id!=null&&mounted){setState(()=>note['folder']=id);changed();}}
  String folderName(){final r=widget.vault.records[note['folder']];return r==null||r['deleted']==true?'Uncategorized':r['title'] as String;}
  Future<void> find() async {clearDocumentSelection();final query=TextEditingController();final value=await showDialog<String>(context:context,builder:(c)=>LunaAlertDialog(title:const Text('Find in note'),content:TextField(controller:query,autofocus:true,onSubmitted:(v)=>Navigator.pop(c,v)),actions:[TextButton(onPressed:()=>Navigator.pop(c,query.text),child:const Text('Find'))]));query.dispose();if(!mounted||value==null||value.isEmpty)return;save();for(int n=0;n<pages.length;n++){final i=(index+n)%pages.length;final plain=i==index?controller.document.toPlainText():q.Document.fromJson(pages[i]['delta'] as List).toPlainText();final start=plain.toLowerCase().indexOf(value.toLowerCase());if(start<0)continue;if(i!=index)switchPage(i);changeMode('text');controller.updateSelection(TextSelection(baseOffset:start,extentOffset:start+value.length),q.ChangeSource.local);return;}ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No match in notebook')));}
  final infoKey=GlobalKey(); final List<Json> removedPages=[];final List<int> removedPagePositions=[];
  void insertPageAt(int at){clearDocumentSelection();save();pages.insert(at,freshPage(rawPage));if(at<=index)index++;pending=true;switchPage(at);changed();}
  void movePage(int delta){clearDocumentSelection();final target=index+delta;if(target<0||target>=pages.length)return;save();setState((){final p=pages.removeAt(index);p.remove('flowContinuation');p.remove('flowJoin');pages.insert(target,p);index=target;resetDocumentAnchor();});changed();}
  void restorePage(){if(removedPages.isEmpty)return;clearDocumentSelection();save();final p=removedPages.removeLast();final at=removedPagePositions.removeLast().clamp(0,pages.length).toInt();pages.insert(at,p);if(at<=index)index++;pending=true;switchPage(at);changed();}
  void clearPage(){clearDocumentSelection();save();removedPages.add(copyJson(page));removedPagePositions.add(index);final old=rawPage;final oldSession=sessions.remove(old);setState((){pages[index]=freshPage(old);selectedElement=null;loadPage();resetDocumentAnchor();});pageKeys.remove(old);paperKeys.remove(old);_pageScenes.remove(old);removedAttachmentAnchors.remove(old);previewCache.remove(old);final oldInk=completedInkRefresh.remove(old);WidgetsBinding.instance.addPostFrameCallback((_){oldSession?.dispose();oldInk?.dispose();});changed();}
  Widget headerButton(IconData icon,String label,VoidCallback action,{bool active=false})=>headerAction(icon,label,action,active:active);
  // Single compact, always-accessible history pill. It is hidden in View mode.
  Widget headerHistory()=>ExcludeFocus(child:Pill(radius:23,padding:const EdgeInsets.symmetric(horizontal:2,vertical:2),child:Row(mainAxisSize:MainAxisSize.min,children:[
    SizedBox(width:37,height:36,child:IconButton(tooltip:'Undo',onPressed:undo,iconSize:20,padding:EdgeInsets.zero,icon:const Icon(Icons.undo))),
    SizedBox(width:37,height:36,child:IconButton(tooltip:'Redo',onPressed:redo,iconSize:20,padding:EdgeInsets.zero,icon:const Icon(Icons.redo))),
  ])));
  Future<void> notebookInfo() async {final anchor=infoKey.currentContext;if(anchor==null)return;await showLunaPopup<void>(context,lunaAnchor(anchor),(ctx,_)=>SingleChildScrollView(child:Padding(padding:const EdgeInsets.all(12),child:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:title,decoration:const InputDecoration(hintText:'Untitled note',suffixIcon:Icon(Icons.edit_outlined),border:InputBorder.none),onChanged:(_)=>setState((){})),const Divider(),ListTile(dense:true,title:const Text('Folder'),trailing:Text(folderName()),onTap:(){Navigator.pop(ctx);moveFolder();}),ListTile(dense:true,title:const Text('Date created'),subtitle:Text(dateLabel(note['created']??note['modified']))),ListTile(dense:true,title:const Text('Last modified'),subtitle:Text(dateLabel(widget.vault.records[note['id']]?['modified'])))]))));}

  String dateLabel(dynamic value){final d=DateTime.tryParse('$value')?.toLocal();return d==null?'Unknown':'${d.year}-${d.month.toString().padLeft(2,'0')}-${d.day.toString().padLeft(2,'0')} ${d.hour.toString().padLeft(2,'0')}:${d.minute.toString().padLeft(2,'0')}';}
  int paperValue(Map owner)=>effectivePaperColor(note,owner);
  String paperPattern(Map owner)=>effectivePaperPattern(note,owner);
  Color paperFor(Map owner,bool dark)=>dark&&paperValue(owner)==0xffffffff?Colors.black:Color(paperValue(owner));
  Json freshPage(Map source)=>{...newPage(paperWidth:(source['paperWidth'] as num? ?? defaultDocumentPaperWidth).toDouble(),paperMode:source['paperMode'] as String? ?? note['paperMode'] as String? ?? 'legacy'),for(final k in ['paper','pattern'])if(source.containsKey(k))k:source[k]};
  int? paperResizePointer;Map? resizingPaper;double paperResizeStart=0,paperResizeMinimum=0;Offset? paperResizeGlobal,paperResizeLatest;double paperResizeStartScroll=0;Ticker? paperResizeTicker;Duration paperResizeTick=Duration.zero;
  double safePaperHeight(Map owner){final r=sessions[owner]?.spatialKey.currentContext?.findRenderObject();final i=pages.indexOf(owner);return minimumLongPaperHeight(owner,r is SpatialRender?r.style:documentTextStyle(const Color(0xff202124)),Directionality.of(context),measured:r is SpatialRender?Map<String,Rect>.of(r.rects):const {},orderedSeed:i<0?0:orderedSeedFor(i),continuesParagraph:i>=0&&continuesParagraphAt(i));}
  void beginPaperResize(Map owner,Offset global){if(pointer!=null||nativeBusy||padWriting||padOpen||pinching||resizing)return;flushFlow();if(!pages.any((p)=>identical(p,owner)))return;paperResizeStart=(owner['height'] as num).toDouble();paperResizeMinimum=safePaperHeight(owner);paperResizeGlobal=global;paperResizeLatest=global;paperResizeStartScroll=pageScroll.hasClients?pageScroll.offset:0;resizingPaper=owner;setState(()=>resizing=true);paperResizeTicker?.dispose();paperResizeTick=Duration.zero;paperResizeTicker=Ticker((elapsed){final dt=((elapsed-paperResizeTick).inMicroseconds/1000000).clamp(0.0,.05).toDouble();paperResizeTick=elapsed;if(!mounted||closing||!identical(resizingPaper,owner)||paperResizeLatest==null)return;final view=viewportKey.currentContext?.findRenderObject();if(view is! RenderBox||!view.attached||!view.hasSize||!pageScroll.hasClients||!pageScroll.position.hasContentDimensions)return;final area=MatrixUtils.transformRect(view.getTransformTo(null),Offset.zero&view.size);final velocity=paperResizeEdgeVelocity(paperResizeLatest!.dy,area.top,area.bottom);if(velocity==0)return;final before=pageScroll.offset;pageScroll.moveTo(before+velocity*dt/math.max(.01,zoom));if(pageScroll.offset!=before)updatePaperResize(owner,paperResizeLatest!);});paperResizeTicker!.start();}
  void updatePaperResize(Map owner,Offset global){if(!identical(resizingPaper,owner)||paperResizeGlobal==null)return;final box=paperKeys[owner]?.currentContext?.findRenderObject();if(box is! RenderBox||!box.attached||!box.hasSize)return;paperResizeLatest=global;final dy=box.globalToLocal(global).dy-box.globalToLocal(paperResizeGlobal!).dy+(pageScroll.hasClients?(pageScroll.offset-paperResizeStartScroll)*(owner['paperWidth'] as num? ?? defaultDocumentPaperWidth)/basePageWidth:0);final height=boundedLongPaperHeight(paperResizeStart+dy,paperResizeMinimum,paperResizeStart);if(owner['height']!=height)setState(()=>owner['height']=height);}
  void finishPaperResize(Map owner,{bool cancel=false}){if(!identical(resizingPaper,owner))return;paperResizeTicker?.dispose();paperResizeTicker=null;paperResizeLatest=null;final altered=owner['height']!=paperResizeStart;setState((){if(cancel)owner['height']=paperResizeStart;resizingPaper=null;paperResizePointer=null;paperResizeGlobal=null;resizing=false;});if(altered&&!cancel){timeline.record(pages,index);previewCache.clear();changed(needsFlow:false);}if(pending)scheduleSave();}
  Widget paperResizeGrip(Map owner,double w){
    final scale=(zoom*basePageWidth/w).clamp(.05,8.0).toDouble();
    final h=math.min((owner['height'] as num).toDouble(),44/scale);
    return Positioned(bottom:0,left:0,right:0,height:h,child:Center(
      child:NativeInkUiShield(child:MouseRegion(cursor:SystemMouseCursors.resizeUpDown,
        child:Tooltip(message:'Drag to resize Long paper',child:RawGestureDetector(
          behavior:HitTestBehavior.opaque,gestures:{EagerGestureRecognizer:GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(()=>EagerGestureRecognizer(),(_){})},
          child:Listener(behavior:HitTestBehavior.opaque,
            onPointerDown:(e){if(paperResizePointer!=null)return;beginPaperResize(owner,e.position);if(identical(resizingPaper,owner))paperResizePointer=e.pointer;},
            onPointerMove:(e){if(paperResizePointer==e.pointer)updatePaperResize(owner,e.position);},
            onPointerUp:(e){if(paperResizePointer==e.pointer){updatePaperResize(owner,e.position);finishPaperResize(owner);}},
            onPointerCancel:(e){if(paperResizePointer==e.pointer)finishPaperResize(owner,cancel:true);},
            child:SizedBox(width:math.min(w,76/scale),height:h,child:Center(child:Container(
              width:math.min(w,38/scale),height:5/scale,decoration:BoxDecoration(
                color:Theme.of(context).colorScheme.primary.withValues(alpha:.8),borderRadius:BorderRadius.circular(4))))))))))));
  }

  Future<void> paperSettings() async {
    flushFlow();final owner=rawPage;var all=true;
    await showLunaSheet<void>(context:context,showDragHandle:true,scrollContent:false,builder:(c)=>SafeArea(child:StatefulBuilder(builder:(c,update){
      final targets=all?pages.cast<Map>().where((p)=>p['pdfBackground']==null).toList():<Map>[if(owner['pdfBackground']==null)owner];
      void style(String key,Object value){if(targets.isEmpty)return;setState((){for(final p in targets){p[key]=value;}timeline.record(pages,index);previewCache.clear();});changed(needsFlow:false);refreshEasyPad();update((){});}
      void mode(String value){
        if(targets.isEmpty)return;
        if(value=='letter'&&targets.any((p)=>!canUseLetterPage(p))){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Some pages contain content beyond Letter bounds. Keep Long mode to preserve it.')));return;}
        setState((){for(final p in targets){p['paperMode']=value;final w=(p['paperWidth'] as num? ?? defaultDocumentPaperWidth).toDouble();if(value=='letter'){p['height']=letterPageHeight(w);}else{p['height']=math.max((p['height'] as num).toDouble(),letterPageHeight(w));}flowDirty.add(p);}
          timeline.record(pages,index);previewCache.clear();});changed();flushFlow();if(padOpen)clampEasyAnchor();refreshEasyPad();update((){});
      }
      return SingleChildScrollView(padding:const EdgeInsets.all(16),child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('Paper settings',style:TextStyle(fontSize:19,fontWeight:FontWeight.w600)),const SizedBox(height:12),
        SegmentedButton<bool>(segments:const [ButtonSegment(value:true,label:Text('All pages')),ButtonSegment(value:false,label:Text('Current page'))],selected:{all},onSelectionChanged:(v)=>update(()=>all=v.first)),
        const SizedBox(height:12),const Text('Paper size'),
        Wrap(spacing:8,children:[ChoiceChip(label:const Text('Letter'),selected:owner['paperMode']=='letter',onSelected:(_)=>mode('letter')),ChoiceChip(label:const Text('Long'),selected:owner['paperMode']=='long',onSelected:(_)=>mode('long'))]),
        const Text('PDF pages keep their original size and appearance. Existing long ink or objects are not clipped.'),
        if(targets.any((p)=>p['paperMode']=='long'))TextButton.icon(icon:const Icon(Icons.vertical_align_center),label:const Text('Fit Long paper to content'),onPressed:(){if(resizing||pointer!=null||nativeBusy||padWriting)return;final heights=Map<Map,double>.identity();for(final p in targets.where((p)=>p['paperMode']=='long')){heights[p]=safePaperHeight(p);}setState((){for(final e in heights.entries){e.key['height']=e.value;}timeline.record(pages,index);previewCache.clear();});changed(needsFlow:false);if(padOpen)clampEasyAnchor();refreshEasyPad();update((){});}),const SizedBox(height:12),
        Wrap(spacing:10,children:[for(final v in [0xffffffff,0xfffffdf0,0xffeaf4fb,0xfff8e9ee])InkWell(onTap:()=>style('paper',v),child:CircleAvatar(backgroundColor:Color(v),child:paperValue(owner)==v?const Icon(Icons.check,color:Colors.grey):null))]),
        const SizedBox(height:12),Wrap(spacing:10,runSpacing:10,children:[for(final pattern in ['Blank','Lined','Wide lined','Narrow lined','College ruled','Double lined','Grid','Dotted','Graph','Cornell'])InkWell(onTap:()=>style('pattern',pattern),child:Column(mainAxisSize:MainAxisSize.min,children:[Container(width:78,height:62,decoration:BoxDecoration(color:Color(paperValue(owner)),borderRadius:BorderRadius.circular(9),border:Border.all(color:paperPattern(owner)==pattern?Theme.of(context).colorScheme.primary:Colors.grey)),child:ClipRRect(borderRadius:BorderRadius.circular(8),child:CustomPaint(painter:PaperPainter(pattern,false)))),Text(pattern,style:const TextStyle(fontSize:11))]))])
      ]));
    })));
  }
  void stylusSettings(){showLunaSheet<void>(context:context,builder:(c)=>SafeArea(child:StatefulBuilder(builder:(c,update)=>Column(mainAxisSize:MainAxisSize.min,children:[if(Platform.isWindows)const ListTile(title:Text('Windows pen input'),subtitle:Text('Native pressure samples with shared Flutter live ink. Android front-buffer acceleration is not available on Windows.'))else SwitchListTile(title:const Text('Native Android ink'),subtitle:const Text('Native S Pen rendering for all freehand brushes; shapes and editing tools remain available'),value:widget.vault.preferences['nativeInk']!=false,onChanged:(v){widget.vault.setPreference('nativeInk',v);setState((){});update((){});}),SwitchListTile(title:const Text('Draw with finger'),subtitle:const Text('Off by default; fingers scroll and the stylus draws'),value:fingerDrawingEnabled,onChanged:(v){setState(()=>widget.vault.setPreference('fingerDrawing',v));update((){});}),SwitchListTile(title:const Text('Stylus pressure sensitivity'),subtitle:const Text('Vary pen thickness and pencil shading with pressure'),value:widget.vault.preferences['stylusPressure']!=false,onChanged:(v){widget.vault.setPreference('stylusPressure',v);update((){});}),ListTile(title:const Text('Stroke smoothing'),subtitle:Slider(value:(widget.vault.preferences['strokeSmoothing'] as num? ?? .65).toDouble(),onChanged:(v){widget.vault.setPreference('strokeSmoothing',v);update((){});}))]))));}
  /// Opens the movable, resizable document-linked Easy Writing Pad.
  void openEasyWritingPad(){if(Platform.isWindows)LunaWheelMotion.cancelAll();
    if(padOpen){closeEasyWritingPad();return;}
    if(mode!='ink')return;
    finishStroke();
    if(isShape||penTool=='lasso'||penTool==changeStyleTool)pickPen('pen');
    final owner=rawPage,screen=MediaQuery.sizeOf(context),safe=MediaQuery.paddingOf(context);
    flushFlow();timeline.record(pages,index);
    padPreviousZoom=zoom;padOrientation=MediaQuery.orientationOf(context);padRelativeRefit=null;
    final center=Offset(viewportWidth/2,viewportHeight/2);
    updateViewport(padPageZoom,center,center);
    horizontalScroll.pendingOffset=0;
    final panelSize=easyWritingAspectSize(math.min(560.0,screen.width*.9),Size(screen.width*.9,viewportHeight*.35),MediaQuery.devicePixelRatioOf(context),aspect:padAspect),panelW=panelSize.width,panelH=panelSize.height;
    setState((){padOwner=owner;pinching=false;touches.clear();padPanelRect=Rect.fromLTWH((screen.width-panelW)/2,math.max(safe.top+54,screen.height-panelH-safe.bottom-84),panelW,panelH);padAnchor=const Offset(30,90);padSelectionSize=Size(panelW/(padDefaultRelativeZoom*padPrecisionBase),panelH/(padDefaultRelativeZoom*padPrecisionBase));clampEasyAnchor();});
    WidgetsBinding.instance.addPostFrameCallback((_){if(!mounted||!identical(padOwner,owner))return;horizontalScroll.moveTo(0);horizontalScroll.pendingOffset=null;fitEasyWindowToViewport();final paper=paperKeys[owner]?.currentContext?.findRenderObject(),view=viewportKey.currentContext?.findRenderObject();if(paper is RenderBox&&view is RenderBox&&paper.hasSize&&view.hasSize){padAnchor=Offset(30,paper.globalToLocal(view.localToGlobal(const Offset(0,125))).dy);clampEasyAnchor();}refreshEasyPad();});
  }
  bool get directDesktopSearch=>widget.desktopLease!=null&&MediaQuery.sizeOf(context).width>=620;
  bool get desktopDock=>widget.desktopLease!=null||LunaLayoutSpec.of(context).kind==LunaLayout.desktop;
  bool get compactDesktopHeader=>desktopDock&&MediaQuery.sizeOf(context).width<360;
  double get desktopBottomClearance=>padOpen?122:mode=='text'?122:mode=='ink'?200:64;
  Widget moreMenu()=>HeaderCircle(child:LunaMenuButton<String>(padding:EdgeInsets.zero,icon:const Icon(Icons.more_vert,size:20),controls:(ctx,update)=>Column(mainAxisSize:MainAxisSize.min,children:[
    if(!desktopDock||padOpen)Padding(padding:const EdgeInsets.fromLTRB(12,12,12,0),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('PAGES',style:TextStyle(fontSize:12,fontWeight:FontWeight.w600)),
      const SizedBox(height:4),
      Align(alignment:Alignment.centerRight,child:Text('Page ${index+1} / ${pages.length}',style:TextStyle(color:Theme.of(ctx).colorScheme.primary,fontSize:12))),
      Row(children:[
        Expanded(child:TextButton.icon(onPressed:index>0?(){switchPage(index-1);update((){});}:null,icon:const Icon(Icons.chevron_left,size:19),label:const Text('Previous',style:TextStyle(fontSize:12)))),
        Expanded(child:TextButton.icon(onPressed:index+1<pages.length?(){switchPage(index+1);update((){});}:null,icon:const Icon(Icons.chevron_right,size:19),label:const Text('Next',style:TextStyle(fontSize:12)))),
      ]),
      const Divider(height:10),
    ])),
    Padding(padding:const EdgeInsets.all(10),child:Column(children:[const Align(alignment:Alignment.centerLeft,child:Text('PAGE VIEW',style:TextStyle(fontSize:12))),const SizedBox(height:8),Row(children:[for(final entry in [(true,Icons.view_agenda_outlined,'Continuous'),(false,Icons.description_outlined,'Page by page')])Expanded(child:Padding(padding:const EdgeInsets.symmetric(horizontal:2),child:Material(color:continuous==entry.$1?Theme.of(ctx).colorScheme.primary.withValues(alpha:.20):Theme.of(ctx).colorScheme.surfaceContainerHighest,borderRadius:BorderRadius.circular(12),child:InkWell(onTap:(){setView(entry.$1);update((){});},borderRadius:BorderRadius.circular(12),child:Padding(padding:const EdgeInsets.symmetric(vertical:10),child:Column(children:[Icon(entry.$2,size:22),const SizedBox(height:4),Text(entry.$3,style:const TextStyle(fontSize:11))]))))))])])),lunaZoomControls(ctx,zoom:zoom,out:!padOpen&&zoom>.15?(){zoomBy(.8);update((){});}:null,fit:padOpen?null:(){fitWidth();update((){});},fitLabel:padOpen&&padOrientation==Orientation.landscape?'65% overview':'Fit to width',inside:!padOpen&&zoom<4?(){zoomBy(1.25);update((){});}:null)]),onSelected:(v){switch(v){case 'flowAttachment':final photo=selectedAttachment();if(photo!=null){flushFlow();final before=elementState(photo);photo['anchorMode']='flow';photo.remove('spatialY');rememberElementEdit(rawPage,photo,before);flowDirty.add(rawPage);changed();elementRefresh.value++;}break;case 'deleteAttachment':final chosen=selectedAttachment();if(chosen!=null)deleteElement(chosen,rawPage);break;case 'moveAttachment':final item=selectedAttachment();if(item!=null)unawaited(chooseAttachmentPage(rawPage,item));break;case 'duplicateAttachment':final duplicate=selectedAttachment();if(duplicate!=null)duplicateAttachment(rawPage,duplicate);break;case 'resetAttachment':final reset=selectedAttachment();if(reset!=null)resetAttachment(reset);break;case 'pasteTable':clearDocumentSelection();unawaited(pasteTables(rawPage,explicit:true).then((ok){if(!ok&&mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Clipboard does not contain a supported table.')));}));break;case 'paper':paperSettings();break;case 'stylus':stylusSettings();break;case 'fingerDrawing':setState(()=>widget.vault.setPreference('fingerDrawing',!fingerDrawingEnabled));break;case 'find':find();break;case 'continuous':setView(true);break;case 'single':setView(false);break;case 'zoomIn':zoomBy(1.25);break;case 'zoomOut':zoomBy(.8);break;case 'fit':fitWidth();break;case 'darkPdf':setState(()=>widget.vault.setPreference('darkPdf',!darkPdf));break;case 'pdfPageDiagnostics':unawaited(pdfPageDiagnostics());break;case 'delete':removePage();break;case 'addPage':addPage();break;case 'pageManager':showPages();break;case 'undo':undo();break;case 'redo':redo();break;case 'editMode':changeMode(mode=='text'?'ink':'text');break;case 'pageSidebar':setState((){pageSidebar=!pageSidebar;pageSidebarVisited=true;});break;case 'scrollMode':toggleView();break;case 'clear':clearPage();break;case 'duplicate':clearDocumentSelection();save();pages.insert(index+1,duplicatePage(rawPage));pending=true;switchPage(index+1);changed();break;case 'restore':restorePage();break;case 'before':insertPageAt(index);break;case 'after':insertPageAt(index+1);break;case 'up':movePage(-1);break;case 'down':movePage(1);break;case 'lunaExport':exportNote('luna');break;case 'docxExport':exportNote('docx');break;case 'pdfExport':exportNote('pdf');break;case 'pngExport':exportNote('png');break;case 'txtExport':exportNote('txt');break;}},itemBuilder:(_)=>[if(compactDesktopHeader)...[if(mode!='scroll')... [const PopupMenuItem(value:'undo',child:Text('Undo')),const PopupMenuItem(value:'redo',child:Text('Redo'))],PopupMenuItem(value:'editMode',child:Text(mode=='text'?'Drawing mode':'Keyboard mode')),const PopupMenuDivider()],if(selectedElement!=null)...[if(selectedAttachment()?['data'] is String&&selectedAttachment()?['aspect'] is num)const PopupMenuItem(value:'flowAttachment',child:Text('Move with text')),PopupMenuItem(value:'moveAttachment',enabled:pages.length>1,child:const Text('Move attachment to page')),const PopupMenuItem(value:'deleteAttachment',child:Text('Delete selected attachment')),const PopupMenuItem(value:'duplicateAttachment',child:Text('Duplicate attachment')),if(selectedAttachment()?['rows']==null)const PopupMenuItem(value:'resetAttachment',child:Text('Reset rotation / aspect ratio')),const PopupMenuDivider()],const PopupMenuItem(value:'pasteTable',child:Text('Paste table from clipboard')),const PopupMenuItem(value:'paper',child:Text('Paper settings')),const PopupMenuItem(value:'stylus',child:Text('Stylus settings')),CheckedPopupMenuItem(value:'fingerDrawing',checked:fingerDrawingEnabled,child:const Text('Draw with finger')),if(!directDesktopSearch)const PopupMenuItem(value:'find',child:Text('Find in note')),
   PopupMenuItem(value:'scrollMode',child:Text(mode=='scroll'?'Exit Scroll / View':'Scroll / View')),
   const PopupMenuItem(value:'pageManager',child:Text('Page Manager')),if(desktopDock&&LunaLayoutSpec.of(context).wide)CheckedPopupMenuItem(value:'pageSidebar',checked:pageSidebar,child:const Text('Page sidebar')),
   const PopupMenuDivider(),CheckedPopupMenuItem(value:'darkPdf',checked:darkPdf,child:const Text('Dark PDF pages')),if(PdfSourceRef.parse(rawPage['pdfBackground'])!=null)const PopupMenuItem(value:'pdfPageDiagnostics',child:Text('PDF page diagnostics')),const PopupMenuDivider(),PopupMenuItem(value:'delete',enabled:pages.length>1,child:const Text('Remove Page')),if(!desktopDock||padOpen)const PopupMenuItem(value:'addPage',child:Text('Add Page')),const PopupMenuItem(value:'before',child:Text('Insert page before')),const PopupMenuItem(value:'after',child:Text('Insert page after')),const PopupMenuItem(value:'clear',child:Text('Clear page')),const PopupMenuItem(value:'duplicate',child:Text('Duplicate page')),PopupMenuItem(value:'up',enabled:index>0,child:const Text('Move page earlier')),PopupMenuItem(value:'down',enabled:index+1<pages.length,child:const Text('Move page later')),PopupMenuItem(value:'restore',enabled:removedPages.isNotEmpty,child:const Text('Restore last removed page')),const PopupMenuDivider(),const PopupMenuItem(value:'lunaExport',child:Text('Export editable Luna (.luna)')),const PopupMenuItem(value:'docxExport',child:Text('Export editable Word (.docx)')),const PopupMenuItem(value:'pdfExport',child:Text('Export PDF')),const PopupMenuItem(value:'pngExport',child:Text('Export PNG…')),const PopupMenuItem(value:'txtExport',child:Text('Export text'))]));
  bool desktopControl=false;
  bool get desktop=>Platform.isWindows||Platform.isLinux||Platform.isMacOS;
  void desktopFormat(q.Attribute attr){final current=controller.getSelectionStyle().attributes[attr.key];formatDocumentSelection(q.Attribute.clone(attr,current?.value==attr.value?null:attr.value));}
  bool desktopKey(KeyEvent event){if(!mounted||exportingNote)return false;final keyboard=HardwareKeyboard.instance;final ctrl=keyboard.isControlPressed||keyboard.isMetaPressed;if(desktop&&desktopControl!=keyboard.isControlPressed){setState(()=>desktopControl=keyboard.isControlPressed);}if(widget.desktopLease!=null&&!widget.desktopLease!.focused())return false;if(event is! KeyDownEvent||ModalRoute.of(context)?.isCurrent!=true)return false;final key=event.logicalKey;
    if(mode=='text'&&focus.hasFocus){
      if(Platform.isWindows&&ctrl&&(key==LogicalKeyboardKey.keyC||key==LogicalKeyboardKey.keyX||key==LogicalKeyboardKey.keyV||key==LogicalKeyboardKey.keyA))return false; // focused spatial shortcut owns clipboard and selection
      if(ctrl&&key==LogicalKeyboardKey.keyA&&continuous&&pages.length>1){selectDocumentAll(rawPage);return true;}
      if(hasDocumentSelection){if(ctrl&&(key==LogicalKeyboardKey.keyC||key==LogicalKeyboardKey.keyX||key==LogicalKeyboardKey.keyV)){unawaited(documentClipboard(rawPage,key==LogicalKeyboardKey.keyC?'copy':key==LogicalKeyboardKey.keyX?'cut':'paste'));return true;}
        if(key==LogicalKeyboardKey.backspace||key==LogicalKeyboardKey.delete){replaceDocumentSelection('');return true;}
        if(key==LogicalKeyboardKey.escape){clearDocumentSelection();return true;}
      }
    }
    if(!desktop)return false;
    final primary=FocusManager.instance.primaryFocus?.context;
    if(!focus.hasFocus&&primary!=null&&(primary.widget is EditableText||primary.findAncestorWidgetOfExactType<EditableText>()!=null))return false;
    if(ctrl){if(Platform.isWindows&&!(mode=='text'&&focus.hasFocus)){
      if(key==LogicalKeyboardKey.keyA&&mode=='ink'){setState(()=>selectedInk..clear()..addAll(List<int>.generate(ink.length,(i)=>i)));inkRevision(rawPage).value++;return true;}
      if((key==LogicalKeyboardKey.keyC||key==LogicalKeyboardKey.keyX)&&selectedInk.isNotEmpty){final selection=Set<int>.of(selectedInk);final locked=selectionLockedInk;copyInkSelection();if(key==LogicalKeyboardKey.keyX&&!locked){selectedInk.addAll(selection);deleteSelection();}return true;}
      if((key==LogicalKeyboardKey.keyC||key==LogicalKeyboardKey.keyX)&&selectedAttachment()!=null){final item=selectedAttachment()!;copyAttachment();if(key==LogicalKeyboardKey.keyX&&!isAttachmentLocked(item))deleteElement(item,rawPage);return true;}
      if(key==LogicalKeyboardKey.keyV&&copiedInk!=null){pasteInkSelection();return true;}
      if(key==LogicalKeyboardKey.keyV&&copiedAttachment!=null){pasteAttachment();return true;}
    }if(key==LogicalKeyboardKey.keyZ){if(keyboard.isShiftPressed){redo();}else{undo();}return true;}if(key==LogicalKeyboardKey.keyY){redo();return true;}if(key==LogicalKeyboardKey.keyS){save();return true;}if(key==LogicalKeyboardKey.keyF){find();return true;}if(mode=='text'&&focus.hasFocus){if(key==LogicalKeyboardKey.keyB){desktopFormat(q.Attribute.bold);return true;}if(key==LogicalKeyboardKey.keyI){desktopFormat(q.Attribute.italic);return true;}if(key==LogicalKeyboardKey.keyU){desktopFormat(q.Attribute.underline);return true;}}}
    if(key==LogicalKeyboardKey.escape){final workspace=DesktopWorkspaceActions.of(context);if(workspace?.focusMode==true&&!focus.hasFocus&&selectedInk.isEmpty&&selectedElement==null&&!padOpen&&pointer==null&&!nativeBusy){workspace!.exitFocus();return true;}chooseElement(null);hideKeyboard();return true;}if(!(mode=='text'&&focus.hasFocus)){if(key==LogicalKeyboardKey.pageDown&&index+1<pages.length){switchPage(index+1);return true;}if(key==LogicalKeyboardKey.pageUp&&index>0){switchPage(index-1);return true;}}if(key==LogicalKeyboardKey.delete){if(mode=='ink'&&selectedInk.isNotEmpty){deleteSelection();return true;}final item=selectedAttachment();if(item!=null&&!isAttachmentLocked(item)){deleteElement(item,rawPage);return true;}}return false;
  }
  Rect? selectionViewport(){
    final r=viewportKey.currentContext?.findRenderObject();if(r is! RenderBox||!r.hasSize)return null;
    final b=MatrixUtils.transformRect(r.getTransformTo(null),Offset.zero&r.size);
    final top=separateEditorHeader?b.top+12:math.max(b.top+12,MediaQuery.paddingOf(context).top+112.0);
    final bottomGap=desktopDock?desktopBottomClearance:mode=='scroll'?62.0:mode=='ink'&&penTrayVisible?156.0:122.0;
    final bottom=b.bottom-bottomGap;
    return Rect.fromLTRB(b.left,top,b.right,math.max(top+1,bottom));
  }
  void revealSelectionCaret(Rect caret){
    final area=selectionViewport();if(area==null||!pageScroll.hasClients||pinching||viewportUpdateScheduled||resizing||mode!='text'||(!desktop&&View.of(context).viewInsets.bottom==0))return;
    final delta=caret.bottom>area.bottom?caret.bottom-area.bottom+16:caret.top<area.top?caret.top-area.top-16:0.0;
    if(delta.abs()>1){pageScroll.moveTo(pageScroll.offset+delta/zoom);}
  }
  // Document selection is transient; the persisted format remains per-page.
  DocumentTextRange? documentRange;
  Map? documentSelectionOwner;
  DocumentTextPoint? documentDragAnchor;
  Timer? documentDragTimer;
  Offset? documentDragAt;
  bool? documentDragStart;
  bool get hasDocumentSelection=>documentRange!=null;
  int documentPageIndex(Map raw)=>pages.indexWhere((p)=>identical(p,raw));
  List documentDelta(int i){final p=pages[i] as Map;return sessions[p]?.controller.document.toDelta().toJson()??p['delta'] as List;}
  final _orderedCountCache=Map<Map,(List,int,int)>.identity();
  bool continuesParagraphAt(int i)=>i>0&&i<pages.length&&(pages[i] as Map)['flowContinuation']==true&&(pages[i-1] as Map)['flowJoin']==true;
  int orderedSeedFor(int i){var n=0;for(var j=0;j<i;j++){final raw=pages[j] as Map,d=raw['delta'] as List;final cached=_orderedCountCache[raw];if(cached!=null&&identical(cached.$1,d)&&cached.$2==n){n=cached.$3;}else{final seed=n,layout=SpatialTextLayout(d,const TextStyle(),TextDirection.ltr,orderedSeed:seed);n=layout.trailingOrdered;layout.dispose();_orderedCountCache[raw]=(d,seed,n);}if(raw['flowJoin']==true&&n>0)n--;}return n;}
  int documentTextLength(int i)=>math.max(0,flowLength(documentDelta(i))-1);
  TextSelection? documentSelectionFor(Map raw){final range=documentRange;if(range==null)return null;final i=documentPageIndex(raw);return i<0?null:(range.onPage(i,documentTextLength(i))??const TextSelection.collapsed(offset:-1));}
  void endDocumentDrag(){documentDragTimer?.cancel();documentDragTimer=null;documentDragAt=null;documentDragAnchor=null;documentDragStart=null;}
  void clearDocumentSelection({bool refresh=true}){
    endDocumentDrag();if(documentRange==null)return;
    final owner=documentSelectionOwner;documentRange=null;documentSelectionOwner=null;
    final ps=sessions[owner];if(ps!=null&&ps.controller.selection.isValid&&!ps.controller.selection.isCollapsed){ps.controller.updateSelection(TextSelection.collapsed(offset:ps.controller.selection.extentOffset),q.ChangeSource.local);}
    if(refresh&&mounted&&!closing){setState((){});elementRefresh.value++;}
    if(flowDirty.isNotEmpty&&!closing)scheduleFlow(record:flowRecord);
  }
  SpatialRender? documentRender(int i){if(i<0||i>=pages.length)return null;final r=sessions[pages[i]]?.spatialKey.currentContext?.findRenderObject();return r is SpatialRender&&r.attached&&r.hasSize?r:null;}
  Rect documentGlobal(SpatialRender r,Rect local)=>MatrixUtils.transformRect(r.getTransformTo(null),local);
  DocumentTextPoint? documentHit(Offset at){
    final area=selectionViewport();if(area==null)return null;
    SpatialRender? best;var bestIndex=-1;var distance=double.infinity;
    for(final raw in sessions.keys){final i=documentPageIndex(raw);final r=documentRender(i);if(r==null)continue;final rect=documentGlobal(r,Offset.zero&r.size);if(!rect.overlaps(area))continue;
      final d=at.dy<rect.top?rect.top-at.dy:at.dy>rect.bottom?at.dy-rect.bottom:0.0;
      if(d<distance){distance=d;best=r;bestIndex=i;}}
    if(best==null)return null;final local=best.globalToLocal(at);
    final offset=best.hitText(local).clamp(0,documentTextLength(bestIndex)).toInt();return (page:bestIndex,offset:offset);
  }
  void updateDocumentDrag(Offset at){
    final fixed=documentDragAnchor,target=documentHit(at);if(fixed==null||target==null)return;
    var moving=target;final start=documentDragStart;
    // A handle cannot cross the opposite handle. Free drag can reverse.
    if(start==true&&DocumentTextRange.compare(moving,fixed)>0)moving=fixed;
    if(start==false&&DocumentTextRange.compare(moving,fixed)<0)moving=fixed;
    final next=DocumentTextRange(fixed,moving),old=documentRange;
    if(old?.start==next.start&&old?.end==next.end)return;
    documentRange=next;elementRefresh.value++;
  }
  bool dragDocumentSelection(Map owner,Offset at,int fixedOffset,bool? start){
    if(!continuous||mode!='text'||pages.length<2)return false;
    final i=documentPageIndex(owner);if(i<0)return false;
    final target=documentHit(at);if(target==null)return hasDocumentSelection;
    final old=documentRange;
    // Start the shared drag immediately in a multi-page continuous note;
    // this also permits edge scrolling before a neighboring page is built.
    documentSelectionOwner=owner;
    documentDragAnchor??=old!=null&&start!=null?(start?old.end:old.start):(page:i,offset:fixedOffset.clamp(0,documentTextLength(i)).toInt());
    documentDragStart=start;documentDragAt=at;updateDocumentDrag(at);
    documentDragTimer??=Timer.periodic(const Duration(milliseconds:32),(_){
      if(!mounted||closing||documentDragAt==null){endDocumentDrag();return;}
      final pos=documentDragAt!,area=selectionViewport();if(area==null||!pageScroll.hasClients)return;
      final edge=pos.dy<area.top+24?-1:pos.dy>area.bottom-24?1:0;
      if(edge==0)return;
      pageScroll.moveTo(pageScroll.offset+edge*18/math.max(.01,zoom));
      WidgetsBinding.instance.addPostFrameCallback((_){if(mounted&&documentDragAt!=null)updateDocumentDrag(documentDragAt!);});
      WidgetsBinding.instance.ensureVisualUpdate();
    });
    return true;
  }
  (Rect?,Rect?,Rect?) documentSelectionBounds(){
    final range=documentRange;if(range==null)return (null,null,null);
    final area=selectionViewport();Rect? first,last,bounds;
    for(final raw in sessions.keys){final i=documentPageIndex(raw);if(i<range.start.page||i>range.end.page)continue;final r=documentRender(i);if(r==null)continue;
      final pageRect=documentGlobal(r,Offset.zero&r.size);if(area!=null&&!pageRect.overlaps(area))continue;
      final local=range.onPage(i,documentTextLength(i));if(local==null)continue;
      if(i==range.start.page){final a=r.caretBounds(local.start);if(a!=null)first=documentGlobal(r,a);}
      if(i==range.end.page){final b=r.caretBounds(local.end,trailing:true);if(b!=null)last=documentGlobal(r,b);}
      final sel=r.selectionBounds(local);if(sel!=null){final box=documentGlobal(r,sel);final clipped=area==null?box:box.intersect(area);if(!clipped.isEmpty)bounds=bounds==null?clipped:bounds.expandToInclude(clipped);}
    }
    // Keep the active handle mounted even when its page scrolls out of view.
    final at=documentDragAt;
    if(area!=null&&at!=null&&documentDragStart!=null){final point=Offset(at.dx.clamp(area.left,area.right).toDouble(),at.dy.clamp(area.top,area.bottom).toDouble());final fallback=Rect.fromLTWH(point.dx,point.dy,1,1);if(documentDragStart==true)first??=fallback;else last??=fallback;}
    return (first,last,bounds);
  }
  void selectDocumentAll(Map owner){
    endDocumentDrag();documentSelectionOwner=owner;
    documentRange=DocumentTextRange((page:0,offset:0),(page:pages.length-1,offset:documentTextLength(pages.length-1)));elementRefresh.value++;
  }
  List<(String,Json)> rangeObjects(DocumentTextRange range){final result=<(String,Json)>[];for(var i=range.start.page;i<=range.end.page;i++){final d=documentDelta(i),sel=range.onPage(i,documentTextLength(i))!;for(final kind in attachmentKinds){for(final item in (pages[i] as Map)[kind] as List? ?? []){final at=lunaAnchorOffset(d,item['id'] as String);if(at!=null&&at>=sel.start&&at<sel.end)result.add((kind,copyJson(Map<String,dynamic>.from(item as Map))));}}}return result;}
  List<(String,Json)> rangeClipboard=[];String? rangeClipboardText;Delta? rangeClipboardRich;String? rangeClipboardToken;
  String selectedDocumentText(DocumentTextRange range){
    final parts=<String>[];
    for(var i=range.start.page;i<=range.end.page;i++){final d=documentDelta(i),sel=range.onPage(i,documentTextLength(i))!;parts.add(documentSelectedText(d,sel));}
    final result=StringBuffer();for(var n=0;n<parts.length;n++){if(n>0&&(pages[range.start.page+n-1] as Map)['flowJoin']!=true)result.write('\n');result.write(parts[n]);}return result.toString();
  }
  Future<bool> windowsTextClipboard(Map owner,String action)async{
    try{
      final ps=session(owner),selection=ps.controller.selection;
      if(action=='all')return documentClipboard(owner,action);
      if(action=='paste'&&!hasDocumentSelection&&await pasteTables(owner))return true;
      if(!mounted||!identical(rawPage,owner)||!ps.focus.hasFocus||ps.controller.selection!=selection)return true;
      if(await documentClipboard(owner,action))return true;
      if(action!='paste'||!selection.isValid)return true;
      final clip=await Clipboard.getData(Clipboard.kTextPlain);
      if(!mounted||!identical(rawPage,owner)||!ps.focus.hasFocus||ps.controller.selection!=selection||clip?.text==null)return true;
      final text=clip!.text!;ps.controller.replaceText(selection.start,selection.end-selection.start,text,TextSelection.collapsed(offset:selection.start+text.length));
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Clipboard operation failed: $e')));}
    return true;
  }
  // One bounded latest object payload per vault; only use it when the actual
  // system clipboard carries the matching rich-text token.
  static final _sharedRangeObjects=Expando<(String,List<(String,Json)>)>();
  Future<bool> documentClipboard(Map owner,String action)async{
    if(action=='all'){if(continuous){selectDocumentAll(owner);}else{clearDocumentSelection();final c=session(owner).controller;c.updateSelection(TextSelection(baseOffset:0,extentOffset:math.max(0,c.document.length-1)),q.ChangeSource.local);}return true;}
    if(documentRange==null){final i=documentPageIndex(owner),sel=session(owner).controller.selection;if(i>=0&&sel.isValid){if(action=='paste'){final clip=await Clipboard.getData(Clipboard.kTextPlain);final payload=await readRichClipboard();if(!mounted||!identical(rawPage,owner)||session(owner).controller.selection!=sel||(payload==null&&(Platform.isWindows||clip?.text!=rangeClipboardText||(rangeClipboard.isEmpty&&rangeClipboardRich==null))))return false;}else if(sel.isCollapsed||!['copy','cut'].contains(action)){return false;}documentRange=DocumentTextRange((page:i,offset:sel.start),(page:i,offset:sel.end));documentSelectionOwner=owner;}}
    final range=documentRange;if(range==null||!identical(owner,documentSelectionOwner))return false;
    if(action=='copy'||action=='cut'){rangeClipboard=rangeObjects(range);rangeClipboardText=selectedDocumentText(range);final rich=Delta();for(var i=range.start.page;i<=range.end.page;i++){final part=documentSelectedRichText(documentDelta(i),range.onPage(i,documentTextLength(i))!);if(i>range.start.page&&(pages[i-1] as Map)['flowJoin']!=true&&!deltaLayoutText(rich.toJson()).endsWith('\n'))rich.insert('\n');for(final op in part.toList()){rich.push(op);}}rangeClipboardRich=rich;if(rangeClipboardText!.isEmpty&&rangeClipboard.isNotEmpty)rangeClipboardText='[Notes objects]';rangeClipboardToken=newId();_sharedRangeObjects[widget.vault]=(rangeClipboardToken!,List<(String,Json)>.of(rangeClipboard));await writeRichClipboard(rangeClipboardText!,rich,rangeClipboardToken!);if(action=='cut'&&mounted&&identical(documentRange,range)&&identical(rawPage,owner))replaceDocumentSelection('');else if(mounted)elementRefresh.value++;return true;}
    if(action=='paste'){final clip=await Clipboard.getData(Clipboard.kTextPlain);if(mounted&&identical(documentRange,range)&&clip?.text!=null){final payload=await readRichClipboard();if(!mounted||!identical(documentRange,range))return true;
      final sameCopy=payload!=null?payload.token!=null&&payload.token==rangeClipboardToken:!Platform.isAndroid&&!Platform.isWindows&&clip!.text==rangeClipboardText;
      final shared=_sharedRangeObjects[widget.vault];final objects=payload?.token!=null&&shared!=null&&shared.$1==payload!.token?List<(String,Json)>.of(shared.$2):sameCopy?List<(String,Json)>.of(rangeClipboard):<(String,Json)>[];final rich=payload?.delta??(sameCopy?rangeClipboardRich:null);
      timeline.record(pages,index);timeline.beginCompound();try{replaceDocumentSelection(objects.isNotEmpty&&clip!.text=='[Notes objects]'?'':clip!.text!,richReplacement:rich);for(final entry in objects){final item=copyJson(entry.$2);item['id']=newId();item.remove('locked');item.remove('spatialY');insertElement(entry.$1,item);}}finally{timeline.endCompound(pages,index);}}return true;}
    return false;
  }
  void replaceDocumentSelection(String replacement,{Delta? richReplacement}){
    final range=documentRange;if(range==null||range.end.page>=pages.length)return;
    final before=Map<Map,List>.identity(),after=Map<Map,List>.identity();
    try{
      for(var i=range.start.page;i<=range.end.page;i++){
        final owner=pages[i] as Map,old=documentDelta(i),sel=range.onPage(i,documentTextLength(i))!;
        before[owner]=old;
        final removable=<String>{for(final kind in attachmentKinds)for(final item in owner[kind] as List? ?? [])if(item['locked']!=true)item['id'] as String};final change=documentReplaceSelection(old,sel,replacement:i==range.start.page?replacement:'',richReplacement:i==range.start.page?richReplacement:null,includeObjects:removable);
        final next=Delta.fromJson(old).compose(change).toJson();
        final doc=q.Document.fromJson(next);doc.close();after[owner]=next;
      }
      // Capture outstanding edits as their own history state before the edit.
      timeline.record(pages,index);
      final previousFlow=flowApplying;flowApplying=true;
      try{for(final e in after.entries){final removed=attachmentAnchorIds(e.key).difference({for(final op in e.value)if(lunaAnchorId(op['insert'])!=null)lunaAnchorId(op['insert'])!});writeFlowDelta(e.key,e.value);if(removed.isNotEmpty)removedAttachmentAnchors.putIfAbsent(e.key,()=>{}).addAll(removed);}}
      catch(_){for(final e in before.entries)writeFlowDelta(e.key,e.value);rethrow;}
      finally{flowApplying=previousFlow;}
      for(var i=range.start.page;i<range.end.page;i++){
        final p=pages[i] as Map,next=pages[i+1] as Map;
        if(next['flowContinuation']==true)p['flowJoin']=true;
      }
      final target=pages[range.start.page] as Map;clearDocumentSelection();
      if(index!=range.start.page)switchPage(range.start.page,reveal:false);
      final ps=session(target);ps.controller.updateSelection(TextSelection.collapsed(offset:(range.start.offset+(richReplacement==null?replacement.length:flowLength(richReplacement.toJson()))).clamp(0,ps.controller.document.length-1).toInt()),q.ChangeSource.local);
      flowDirty.addAll(after.keys);changed();
      timeline.record(pages,index);flowRecord=false;
      WidgetsBinding.instance.addPostFrameCallback((_){if(mounted&&identical(rawPage,target)&&mode=='text'){ps.focus.requestFocus();ps.keyboardKey.currentState?.requestKeyboard();}});
    }catch(e){if(mounted)ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content:Text('Could not edit selection: $e')));}
  }
  void formatDocumentSelection(q.Attribute attr){
    final range=documentRange;if(range==null){controller.formatSelection(attr);return;}
    final previousFlow=flowApplying;flowApplying=true;
    try{for(var i=range.start.page;i<=range.end.page;i++){
      final owner=pages[i] as Map,ps=session(owner),sel=range.onPage(i,documentTextLength(i))!;
      if(sel.isCollapsed)continue;
      final originalSelection=ps.controller.selection;
      final units=documentEditableUnits(documentDelta(i));var a=sel.start;
      while(a<sel.end){while(a<sel.end&&!units[a])a++;var b=a;while(b<sel.end&&units[b])b++;if(b>a){ps.controller.updateSelection(TextSelection(baseOffset:a,extentOffset:b),q.ChangeSource.local);ps.controller.formatSelection(attr);}a=b;}
      ps.controller.updateSelection(originalSelection,q.ChangeSource.local);
      updatePageDelta(owner,ps.controller.document.toDelta().toJson());flowDirty.add(owner);
    }}finally{flowApplying=previousFlow;}
    changed();elementRefresh.value++;
  }
  void selectionDragEdge(Offset at){final area=selectionViewport();if(area==null||!pageScroll.hasClients)return;if(at.dy<area.top+24){pageScroll.moveTo(pageScroll.offset-18/zoom);}else if(at.dy>area.bottom-24){pageScroll.moveTo(pageScroll.offset+18/zoom);}}
  Widget navigationPill()=>Pill(padding:const EdgeInsets.symmetric(horizontal:5,vertical:0),child:Row(mainAxisSize:MainAxisSize.min,children:[compact(Icons.chevron_left,'Previous page',index>0?()=>switchPage(index-1):null),TextButton(onPressed:showPages,child:Text('${index+1} / ${pages.length}')),compact(Icons.chevron_right,'Next page',index+1<pages.length?()=>switchPage(index+1):null),compact(Icons.add,desktopDock?'Add page':'New page',addPage)]));
  Widget sideNavigation()=>Pill(padding:const EdgeInsets.symmetric(horizontal:0,vertical:2),child:Material(type:MaterialType.transparency,child:Column(mainAxisSize:MainAxisSize.min,children:[
    IconButton(tooltip:'Previous page',onPressed:index>0?()=>switchPage(index-1):null,icon:const Icon(Icons.keyboard_arrow_up,size:22),padding:EdgeInsets.zero,constraints:const BoxConstraints.tightFor(width:48,height:48)),
    Tooltip(message:'Page ${index+1} of ${pages.length}; open page manager',child:Semantics(button:true,label:'Page ${index+1} of ${pages.length}',child:InkWell(onTap:showPages,borderRadius:BorderRadius.circular(16),child:ConstrainedBox(constraints:const BoxConstraints(minWidth:48,minHeight:48,maxWidth:68),child:Padding(padding:const EdgeInsets.symmetric(horizontal:3,vertical:4),child:ExcludeSemantics(child:Column(mainAxisSize:MainAxisSize.min,children:[
      FittedBox(fit:BoxFit.scaleDown,child:Text('${index+1}',maxLines:1,style:const TextStyle(fontSize:13,fontWeight:FontWeight.w600))),
      Container(width:18,height:1,margin:const EdgeInsets.symmetric(vertical:3),color:Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha:.6)),
      FittedBox(fit:BoxFit.scaleDown,child:Text('${pages.length}',maxLines:1,style:const TextStyle(fontSize:12))),
    ]))))))),
    IconButton(tooltip:'Next page',onPressed:index+1<pages.length?()=>switchPage(index+1):null,icon:const Icon(Icons.keyboard_arrow_down,size:22),padding:EdgeInsets.zero,constraints:const BoxConstraints.tightFor(width:48,height:48)),
    IconButton(tooltip:'New page',onPressed:addPage,icon:const Icon(Icons.add,size:22),padding:EdgeInsets.zero,constraints:const BoxConstraints.tightFor(width:48,height:48)),
  ])));
  @override Widget build(BuildContext context){final dark=Theme.of(context).brightness==Brightness.dark;final paper=dark&&note['paper']==0xffffffff?Colors.black:Color(note['paper'] as int);final layout=LunaLayoutSpec.of(context);final wide=layout.wide;final desktop=desktopDock;final desktopText=desktop&&mode=='text';final workspace=DesktopWorkspaceActions.of(context);final separate=separateEditorHeader;final sidebarWidth=layout.pageSidebarWidth;final safe=MediaQuery.paddingOf(context);final editorWorkspaceColor=dark&&widget.vault.preferences['amoledBlack']==true?const Color(0xff18181b):Theme.of(context).scaffoldBackgroundColor;return Scaffold(backgroundColor:editorWorkspaceColor,body:AnnotatedRegion<SystemUiOverlayStyle>(value:(dark?SystemUiOverlayStyle.light:SystemUiOverlayStyle.dark).copyWith(statusBarColor:Colors.transparent,systemNavigationBarColor:Colors.transparent,systemNavigationBarContrastEnforced:false),child:Stack(key:editorRootKey,children:[
      Positioned.fill(key:const ValueKey('note-document-viewport'),top:separate?safe.top+56:0,child:Row(children:[LunaAnimatedSidebar(open:wide&&pageSidebar,width:sidebarWidth,resizing:!wide,child:Padding(padding:EdgeInsets.only(top:separate?0:safe.top+64),child:SizedBox(width:sidebarWidth,child:pageSidebarVisited?pageList():const SizedBox.shrink()))),Expanded(child:editablePages(paper,dark))])),
      if(!separate)Positioned(top:0,left:0,right:0,child:LunaGlassEdge(height:150,tint:editorWorkspaceColor)),
      if(padOpen)easyTargetWindow(),
      if(padOpen)easyFloatingPad(),
      Positioned(top:safe.top+6,left:safe.left+8,right:safe.right+8,child:NativeInkUiShield(child:Row(children:[headerButton(widget.desktopLease!=null?Icons.close:Icons.arrow_back_ios_new,widget.desktopLease!=null?'Close document':'Back',(){if(widget.desktopLease?.readyToClose==false)return;save();Navigator.pop(context);}),if(workspace!=null)workspace.restorationControl(),if(wide&&!desktop)headerAction(Icons.view_sidebar_outlined,'Page sidebar',()=>setState((){pageSidebar=!pageSidebar;pageSidebarVisited=true;}),active:pageSidebar),Expanded(child:InkWell(key:infoKey,onTap:notebookInfo,child:Padding(padding:const EdgeInsets.symmetric(horizontal:8,vertical:10),child:Row(children:[Flexible(child:Text(title.text.trim().isEmpty?'Untitled note':title.text,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:17,fontWeight:FontWeight.w600))),const Icon(Icons.arrow_drop_down,size:19)])))),if(mode!='scroll'&&!compactDesktopHeader)... [headerHistory(),const SizedBox(width:3)],if(directDesktopSearch)headerAction(Icons.search,'Find in note',find),moreMenu(),if(!compactDesktopHeader)...[const SizedBox(width:3),headerAction(mode=='text'?Icons.draw_outlined:Icons.keyboard_outlined,mode=='text'?'Drawing mode':'Keyboard mode',()=>changeMode(mode=='text'?'ink':'text'),filled:true)]]))),
       if(desktopText)Positioned(bottom:safe.bottom+8,left:safe.left+8,right:safe.right+8,child:NativeInkUiShield(child:LayoutBuilder(builder:(context,c)=>Wrap(alignment:WrapAlignment.center,crossAxisAlignment:WrapCrossAlignment.center,spacing:8,runSpacing:6,children:[if(!padOpen)navigationPill(),ConstrainedBox(constraints:BoxConstraints(maxWidth:c.maxWidth>=1280?c.maxWidth-226:c.maxWidth),child:desktopFormattingToolbar())])))),
      if(mode!='scroll'&&(copiedAttachment!=null||copiedInk!=null))Positioned(bottom:safe.bottom+(desktop?desktopBottomClearance:76),left:safe.left+8,right:safe.right+8,child:Center(child:NativeInkUiShield(child:floatingAttachmentPaste()))),
      if(wide&&!desktop&&!padOpen)Positioned(right:safe.right+12,top:safe.top+76,child:NativeInkUiShield(child:sideNavigation())),
      if(desktop&&!desktopText&&!padOpen)Positioned(bottom:safe.bottom+8,left:safe.left+8,right:safe.right+8,child:Center(child:NativeInkUiShield(child:navigationPill()))),
      if(mode=='ink'&&selectedInk.isEmpty)Positioned(top:safe.top+64,bottom:safe.bottom+(desktop&&!padOpen?62:8),left:safe.left+8,right:safe.right+(wide&&!desktop&&!padOpen?88:8),child:FloatingLunaPenTray(builder:(move)=>LunaPenTray(onMove:move,vault:widget.vault,onChanged:onSharedPen,onClearDrawings:clearInkOnPage,onMinimize:()=>setState(()=>penTrayMinimized=true),onExpand:()=>setState(()=>penTrayMinimized=false),minimized:penTrayMinimized,compact:!wide,onEasyWriting:openEasyWritingPad,easyWritingActive:padOpen,activeTool:penTool,utilityBuilder:inkUtilityTools))),
      if(!desktopText&&mode!='scroll'&&(mode!='ink'||selectedInk.isNotEmpty))Positioned(bottom:safe.bottom+(desktop&&!padOpen?62:8),left:safe.left+8,right:safe.right+8,child:Align(alignment:mode=='ink'?Alignment.bottomCenter:Alignment.bottomRight,child:NativeInkUiShield(child:mode=='ink'?inkSelectionToolbar():bottomToolbar()))),
    ])));}
  Widget activePaper(Color paper,bool dark,int i){final raw=pages[i] as Map;final ps=session(raw);final pdf=raw['pdfBackground'] as String?;final pageDark=dark&&(pdf==null||darkPdf);final pageColor=pdf==null?paperFor(raw,pageDark):pageDark?Colors.black:Colors.white;final nativeStyle=<String,dynamic>{'color':inkColor,'width':width,'highlight':highlighter,'tool':penTool,'angle':nibAngle,'opacity':penOpacity,'pressureWidth':widget.vault.preferences['stylusPressure']!=false,'smooth':(widget.vault.preferences['strokeSmoothing'] as num? ?? .65).toDouble()};final nativeColor=Color(pageDark&&Color(inkColor).computeLuminance()<.025?0xffeeeeee:inkColor).withValues(alpha:penOpacity).toARGB32();final body=Theme(data:pageTheme(context,pageDark),child:DefaultTextStyle.merge(style:TextStyle(color:pageDark?const Color(0xffeeeeee):const Color(0xff202124)),child:Container(decoration:BoxDecoration(color:pageColor,borderRadius:BorderRadius.circular(note['handwritten']==true?3:12)),foregroundDecoration:BoxDecoration(borderRadius:BorderRadius.circular(note['handwritten']==true?3:12),border:Border.all(color:Colors.grey.withValues(alpha:.15))),child:LayoutBuilder(builder:(context,b)=>Listener(onPointerUp:(e){if(desktop&&mode=='ink'&&inkContextPointer==e.pointer){inkContextPointer=null;unawaited(inkContext(e.position));}},onPointerCancel:(e){if(inkContextPointer==e.pointer)inkContextPointer=null;},onPointerDown:(e){if(desktop&&mode=='ink'&&e.kind==ui.PointerDeviceKind.mouse&&(e.buttons&kSecondaryButton)!=0){if(index!=i)switchPage(i,reveal:false);inkContextPointer=e.pointer;return;}if(padOpen||pinching||touches.isNotEmpty||mode=='scroll'||hasDocumentSelection)return;if(index!=i)switchPage(i,reveal:false);clearOutside(e);},child:ClipRect(child:Stack(key:paperKeys.putIfAbsent(raw,()=>GlobalKey()),children:[
        if(pdf==null)Positioned.fill(child:IgnorePointer(child:RepaintBoundary(child:CustomPaint(painter:PaperPainter(paperPattern(raw),pageDark,scale:padOpen?1:RenderLod.representativeScale(RenderLod.tier(zoom*basePageWidth/b.maxWidth))))))),
        if(pdf!=null)Positioned.fill(child:IgnorePointer(ignoring:mode=='ink',child:PdfPageRaster(key:ValueKey((pdf,pdfRetryRevisions[pdf]??0)),data:pdf,dark:pageDark,source:pdfSourceFor(note,pdf),scale:pageRenderScale(b.maxWidth)))),
        Positioned.fill(child:IgnorePointer(child:ValueListenableBuilder<int>(valueListenable:inkRevision(raw),builder:(_,__,___)=>RepaintBoundary(child:CustomPaint(painter:HighlighterInkPainter(displayInk(raw).$2,dark:pageDark,scale:pageRenderScale(b.maxWidth),dpr:MediaQuery.devicePixelRatioOf(context))))))),
        if(index==i&&mode=='ink'&&highlighter)Positioned.fill(child:IgnorePointer(child:RepaintBoundary(child:CustomPaint(painter:LiveInkPainter(()=>currentStroke,liveInkCache,dark:pageDark,repaint:inkRepaint,scale:zoom*basePageWidth/b.maxWidth,dpr:MediaQuery.devicePixelRatioOf(context)))))),
        ConstrainedBox(constraints:BoxConstraints.tightFor(height:(raw['height'] as num).toDouble()),child:Padding(padding:const EdgeInsets.all(15),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          ValueListenableBuilder<int>(valueListenable:elementRefresh,builder:(_,__,___){
            final objects=spatialObjects(raw,ps.controller.document.toDelta().toJson());
            return AnimatedBuilder(animation:Listenable.merge([for(final o in objects)geometryRevision(o.id)]),builder:(_,__){
              final scope=taskScope(i);
              return RepaintBoundary(child:IgnorePointer(ignoring:mode!='text'||pinching,child:SpatialPageEditor(key:ObjectKey(raw),preferences:widget.vault.preferences,savePreference:(key,value){widget.vault.setPreference(key,value);if(mounted)setState((){});},taskKey:scope.key,groupBase:scope.base,groupCounts:scope.counts,groupOwners:scope.owners,groupKeys:scope.keys,flowTask:(action,offset,dest)=>editAcrossPages(raw,action,offset,dest),surfaceKey:ps.spatialKey,keyboardKey:ps.keyboardKey,controller:ps.controller,focus:ps.focus,page:raw,orderedSeed:orderedSeedFor(i),continuesParagraph:continuesParagraphAt(i),attachment:(id,w)=>renderSingleElement(id,raw,w),minHeight:math.max(0.0,(raw['height'] as num).toDouble()-30),editable:mode=='text',detailScale:mode=='text'?1:pageRenderScale(b.maxWidth),showCursor:selectedElement==null&&!resizing,onTextTap:(){clearDocumentSelection();if(index!=i)switchPage(i,reveal:false);chooseElement(null);},documentSelection:documentSelectionFor(raw),documentOwner:identical(documentSelectionOwner,raw),documentBounds:documentSelectionBounds,onDocumentDrag:(at,fixed,start)=>dragDocumentSelection(raw,at,fixed,start),onDocumentDragEnd:endDocumentDrag,onDocumentClipboard:(action)=>Platform.isWindows?windowsTextClipboard(raw,action):documentClipboard(raw,action),onDocumentReplace:replaceDocumentSelection,pasteTables:()=>pasteTables(raw,explicit:true),visibleArea:selectionViewport,onDragEdge:selectionDragEdge,onCaretVisible:revealSelectionCaret,onMeasured:(_){if(!mounted||closing||!pages.any((p)=>identical(p,raw)))return;if(flowDirty.contains(raw))scheduleFlow(record:false);})));
            });
          }),
        ]))),

        Positioned.fill(child:IgnorePointer(child:ValueListenableBuilder<int>(valueListenable:inkRevision(raw),builder:(_,__,___)=>CompletedInkLayer(strokes:displayInk(raw).$1,dark:pageDark,scale:pageRenderScale(b.maxWidth),viewportKey:viewportKey,fixedScale:padOpen,immutableStrokes:true,sharedPreviewScene:padScene(raw,pageDark),isBusy:()=>pointer!=null||nativeBusy||resizing||pinching||padWriting)))),
        if(index==i&&mode=='ink'&&!highlighter)Positioned.fill(child:IgnorePointer(child:RepaintBoundary(child:CustomPaint(painter:LiveInkPainter(()=>currentStroke,liveInkCache,dark:pageDark,repaint:inkRepaint,scale:zoom*basePageWidth/b.maxWidth,dpr:MediaQuery.devicePixelRatioOf(context)))))),
        if(index==i&&mode=='ink'&&penTool=='lasso'&&movingSelection)Positioned.fill(child:IgnorePointer(child:ValueListenableBuilder<int>(valueListenable:inkRepaint,builder:(_,__,child)=>Transform.translate(offset:lassoTranslation,child:child),child:RepaintBoundary(child:Stack(fit:StackFit.expand,children:[CustomPaint(painter:HighlighterInkPainter([for(final j in selectedInk)if(j<ink.length)ink[j]],dark:pageDark)),CustomPaint(painter:InkPainter([for(final j in selectedInk)if(j<ink.length)ink[j]],dark:pageDark))]))))),
        if(index==i&&mode=='ink'&&penTool=='lasso')Positioned.fill(child:IgnorePointer(child:ValueListenableBuilder<int>(valueListenable:inkRepaint,builder:(_,__,___)=>CustomPaint(painter:SelectionPainter(List<Offset>.of(lasso),selectionBounds(b.maxWidth),Theme.of(context).colorScheme.primary))))),
        if(mode=='ink'&&!padOpen) Positioned.fill(child:NativeInkRegion(key:ObjectKey(raw),enabled:widget.vault.preferences['nativeInk']!=false&&['pen','fountain','pencil','calligraphy','highlighter'].contains(penTool)&&RenderLod.tier(zoom*basePageWidth/b.maxWidth)==0&&!pinching&&!resizing&&pointer==null,clipKey:viewportKey,width:width,color:nativeColor,style:{...nativeStyle,'color':nativeColor},pressure:widget.vault.preferences['stylusPressure']!=false,onBegin:beginNativeInk,onCancel:cancelNativeInk,onCommit:(samples,{heldAtEnd=false})=>commitNativeInk(raw,b.maxWidth,nativeStyle,samples,heldAtEnd:heldAtEnd),child:Listener(behavior:HitTestBehavior.opaque,onPointerDown:(e){if(pinching||(e.kind==ui.PointerDeviceKind.touch&&touches.isNotEmpty))return;if(index!=i)switchPage(i,reveal:false);start(e,b.maxWidth);},onPointerMove:(e)=>move(e,b.maxWidth),onPointerUp:(e){InkInputMetrics.record(e);if(e.pointer==pointer){if(penTool==changeStyleTool)styleAt(e.localPosition,b.maxWidth);if(currentStroke!=null){if(isShape&&shapeStart!=null){updateShape(e.localPosition,b.maxWidth);}else if(!eraser&&penTool!='lasso'&&!shapePreviewActive){final points=currentStroke!['points'] as List;final last=points.last as List;final end=point(e,b.maxWidth);if(last[0]!=end[0]||last[1]!=end[1]){end[2]=(last[2] as num).toDouble();points.add(end);}}}finishStroke(dropGlobal:e.position);}if(e.pointer==scrollPointer)scrollPointer=null;},onPointerCancel:(e){InkInputMetrics.record(e);if(e.pointer==pointer)cancelStroke();if(e.pointer==scrollPointer)scrollPointer=null;}))),
        if(index==i&&mode=='ink'&&penTool=='lasso'&&selectedInk.isNotEmpty&&!selectionLockedInk&&!movingSelection)...lassoHandles(b.maxWidth),
        if(index==i&&raw['paperMode']=='long'&&pdf==null&&!padOpen&&mode!='scroll')paperResizeGrip(raw,b.maxWidth),
      ])))))));return body;}
  Widget editablePages(Color paper,bool dark)=>LayoutBuilder(builder:(ctx,box){
    final orientation=MediaQuery.orientationOf(ctx);
    final geometryChanged=viewportWidth!=box.maxWidth||viewportHeight!=box.maxHeight||padOrientation!=orientation;
    if(padOpen&&geometryChanged&&viewportWidth>0&&padRelativeRefit==null){padRelativeRefit=padMagnification/padPrecisionBase;}
    viewportWidth=box.maxWidth;viewportHeight=box.maxHeight;padOrientation=orientation;
    if(padOpen&&(geometryChanged||zoom!=padPageZoom||padRelativeRefit!=null))schedulePadViewportRefit();
    final w=basePageWidth;
    // Camera ticks update the scroll geometry and the ink window. Page
    // content lives across these ticks; an editor rebuild starts a new cache.
    final bodies=<int,Widget>{};
    final oldAnchor=pages.indexOf(scrollAnchorPage);
    final anchor=continuous?(oldAnchor<0?index:oldAnchor):index;
    final starts=<int,double>{anchor:0};
    double pageExtent(int i){
      final raw=pages[i] as Map;
      return 12+w*(raw['height'] as num)/(raw['paperWidth'] as num? ?? defaultDocumentPaperWidth);
    }
    double pageStart(int i){
      final cached=starts[i];if(cached!=null)return cached;
      // Sliver children usually arrive consecutively on either side of the
      // anchor. Also handle a jump that bypasses previously built children.
      final step=i>anchor?1:-1;
      var j=i;
      while(!starts.containsKey(j)){j-=step;}
      var top=starts[j]!;
      while(j!=i){top+=step*pageExtent(step>0?j:j-1);j+=step;starts[j]=top;}
      return top;
    }
    return AnimatedBuilder(animation:Listenable.merge([horizontalScroll,_pinchCamera]),builder:(ctx,_){
    final logicalWidth=math.max(1.0,box.maxWidth/zoom),logicalHeight=math.max(1.0,box.maxHeight/zoom);
    final blocked=!padOpen&&(canvasLocked||resizing||pinching||mode=='ink'||desktopControl);
    final physics=blocked?const NeverScrollableScrollPhysics():const ClampingScrollPhysics();
    final gutter=topPageGutter(zoom);
    final contentWidth=math.max(logicalWidth,w+16);
    final left=horizontalScroll.requestedOffset.clamp(0.0,contentWidth-logicalWidth)-(contentWidth-w)/2;
    Widget buildPage(int i,double scrollY){
      final raw=pages[i] as Map;final logical=(raw['paperWidth'] as num? ?? defaultDocumentPaperWidth).toDouble();
      final ratio=logical/w;
      final top=pageStart(i)+(!continuous||anchor==0?gutter:0);
      final region=Rect.fromLTWH(left*ratio,(scrollY-top)*ratio,logicalWidth*ratio,logicalHeight*ratio);
      final body=bodies.remove(i)??activePaper(paper,dark,i);
      bodies[i]=body;if(bodies.length>12)bodies.remove(bodies.keys.first);
      return Padding(key:pageKeys.putIfAbsent(raw,()=>GlobalKey()),padding:EdgeInsets.only(top:!continuous||i==0?gutter:0,bottom:12+(!continuous||i==pages.length-1?math.max((desktopDock?desktopBottomClearance:118)+MediaQuery.paddingOf(context).bottom/zoom,(MediaQuery.paddingOf(context).bottom+(desktopDock?desktopBottomClearance:122))/zoom):0)),child:Center(child:SizedBox(key:ValueKey('document-page-$i'),width:w,child:FittedBox(fit:BoxFit.fitWidth,alignment:Alignment.topCenter,child:SizedBox(width:logical,child:_PageInkView(region:region,scale:pageRenderScale(logical),pinching:pinching,child:body))))));
    }
    // The sliver gets the corrected offset during layout, including a jump
    // or a pinch that changes the scroll extents before this frame paints.
    Widget pageListSliver(bool reverse)=>SliverLayoutBuilder(key:reverse?null:forwardPagesKey,builder:(context,constraints){
      final scrollY=Scrollable.of(context,axis:Axis.vertical).position.pixels;
      return SliverList(delegate:SliverChildBuilderDelegate((_,n)=>buildPage(reverse?anchor-1-n:anchor+n,scrollY),
        childCount:reverse?anchor:continuous?pages.length-anchor:1));
    });
    final document=CustomScrollView(cacheExtent:180,key:ValueKey(scrollGeneration),controller:pageScroll,physics:physics,center:forwardPagesKey,slivers:[
      if(continuous&&anchor>0)pageListSliver(true),
      pageListSliver(false),
    ]);
    return LunaWheelRegion(onWheel:documentWheelAction,blockSmooth:padOpen||canvasLocked||resizing||pinching||pointer!=null||nativeBusy,child:Listener(key:viewportKey,behavior:HitTestBehavior.translucent,onPointerSignal:(event){if(event is PointerScrollEvent){final callback=documentWheelAction(event);if(callback!=null)GestureBinding.instance.pointerSignalResolver.register(event,(_)=>callback());}},onPointerDown:touchDown,onPointerMove:touchMove,onPointerUp:touchEnd,onPointerCancel:touchEnd,onPointerPanZoomStart:desktopPanZoomStart,onPointerPanZoomUpdate:desktopPanZoomUpdate,onPointerPanZoomEnd:desktopPanZoomEnd,
      child:ClipRect(child:FittedBox(fit:BoxFit.fill,alignment:Alignment.topLeft,child:SizedBox(width:logicalWidth,height:logicalHeight,
        child:SingleChildScrollView(controller:horizontalScroll,scrollDirection:Axis.horizontal,physics:padOpen?const NeverScrollableScrollPhysics():physics,child:SizedBox(width:math.max(logicalWidth,w+16),height:logicalHeight,
          child:NotificationListener<ScrollNotification>(onNotification:(n){if(n is ScrollUpdateNotification){SettledTiles.interaction();if(padOpen)followPadScroll();}if(n is ScrollEndNotification&&n.depth==0&&!pinching&&!viewportUpdateScheduled){if(padOpen){followPadScroll();}else{WidgetsBinding.instance.addPostFrameCallback((_){if(mounted&&!viewportUpdateScheduled)updateVisiblePage();});}}return false;},child:document),
        )),
      )))));
    });
  });

  final previewCache=Map<Map,(int,Json)>.identity();
  Json thumbnailData(int i){final raw=pages[i] as Map;final cached=previewCache[raw];if(cached!=null&&cached.$1==editSerial)return cached.$2;final data=viewData(i);previewCache[raw]=(editSerial,data);while(previewCache.length>12){previewCache.remove(previewCache.keys.first);}return data;}
  Json viewData(int i){final data=copyJson(Map<String,dynamic>.from(pages[i] as Map));data['viewOrderedSeed']=orderedSeedFor(i);data['viewContinuesParagraph']=continuesParagraphAt(i);normalizeAttachmentFlow(data);final pdf=pdfSourceFor(note,data['pdfBackground']);if(pdf!=null)data['viewPdfSource']=pdf;if(data['inlineVersion']!=1){final delta=data['delta'] as List;for(final kind in ['images','tables','audio']){for(final item in (data[kind] as List? ?? [])){item['id']??=newId();delta.add({'insert':{'custom':jsonEncode({'luna-element':item['id']})}});delta.add({'insert':'\n'});}}}return data;}
  void zoomBy(double factor){if(padOpen)return;final center=Offset(viewportWidth/2,viewportHeight/2);updateViewport(zoom*factor,center,center);widget.vault.rememberView(note['id'] as String,index,zoom);}
  Future<void> addPdf() async {
    focus.unfocus();
    try{
      await PdfImporter.pick(context,paperWidth:(rawPage['paperWidth'] as num? ?? defaultDocumentPaperWidth).toDouble(),commit:(imported)async{
        if(!mounted)throw const PdfImportFailure('save','PDF_EDITOR_CLOSED','The note was closed before import could finish.');
        finishStroke();flushFlow();captureDocument();timer?.cancel();saveGeneration++;
        final first=pages.length;final sources=Map<String,dynamic>.from(note['pdfSources'] as Map? ?? {});sources[imported.id]=imported.data;
        final candidate=pruneInactiveAttachments({...note,'pages':[...pages,...imported.pages],'pdfSources':sources},removedAttachmentAnchors);
        try{await persistPdfRecord(widget.vault,candidate);}catch(_){if(mounted&&pending)scheduleSave();rethrow;}
        if(!mounted)return;
        timeline.record(pages,index);note['pdfSources']=sources;
        pages.addAll(imported.pages);pending=false;switchPage(first);changeMode('ink');timeline.record(pages,index);editSerial++;previewCache.clear();
      });
    }catch(e){if(mounted)await showPdfImportError(context,e);}
  }

  Future<void> exportNote(String format) async {
    if(exportingNote||pointer!=null||nativeBusy||padWriting||resizing||pinching)return;
    var allPng=false;
    if(format=='png'){
      final choice=await showDialog<bool>(context:context,builder:(c)=>LunaSimpleDialog(title:const Text('Export PNG'),children:[SimpleDialogOption(onPressed:()=>Navigator.pop(c,false),child:const Text('Current page')),SimpleDialogOption(onPressed:()=>Navigator.pop(c,true),child:Text('All ${pages.length} pages (ZIP)'))]));
      if(choice==null||!mounted)return;allPng=choice;
    }
    exportingNote=true;
    try{
      save();captureDocument();final filename=pngExportTitle(title.text);
      if(format=='txt'){await saveNotesFile(fileName:'$filename.txt',bytes:Uint8List.fromList(utf8.encode(textOf(note))));return;}
      if(format=='luna'){await saveNotesFile(fileName:'$filename.luna',bytes:LunaNativePackage.encode(note));return;}
      if(format=='docx'){await saveNotesFile(fileName:'$filename.docx',bytes:LunaWordExport.encode(note));return;}
      final chosen=format=='png'&&!allPng?[index]:List<int>.generate(pages.length,(i)=>i);
      final render=ValueNotifier<({int number,Json data,Map<String,ImageProvider> images,ImageProvider? pdf})?>(null);
      final progress=ValueNotifier<String>('Preparing export…');final boundary=GlobalKey();bool cancelled=false;final pdf=pw.Document();Uint8List? png;final pngFiles=<String,Uint8List>{};int pngBytes=0;
      final route=DialogRoute<void>(context:context,barrierDismissible:false,builder:(ctx)=>PopScope(canPop:false,child:LunaAlertDialog(title:const Text('Exporting notebook'),content:SizedBox(width:math.min(math.max(100.0,MediaQuery.sizeOf(ctx).width-80),560.0),height:360,child:Column(children:[ValueListenableBuilder<String>(valueListenable:progress,builder:(_,label,__)=>Text(label)),const LinearProgressIndicator(),Expanded(child:ValueListenableBuilder(valueListenable:render,builder:(_,frame,__)=>frame==null?const SizedBox.shrink():FittedBox(fit:BoxFit.contain,alignment:Alignment.topCenter,child:RepaintBoundary(key:boundary,child:SizedBox(width:(frame.data['paperWidth'] as num? ?? defaultDocumentPaperWidth).toDouble(),height:(frame.data['height'] as num).toDouble(),child:ReadPage(key:ValueKey(frame.number),data:frame.data,paper:paperFor(frame.data,false),dark:false,pattern:paperPattern(frame.data),exportImages:frame.images,exportPdf:frame.pdf))))))])),actions:[TextButton(onPressed:(){cancelled=true;progress.value='Cancelling…';},child:const Text('Cancel'))])));
      unawaited(Navigator.of(context,rootNavigator:true).push(route));
      Future<void> preload(ImageProvider provider)async{Object? failure;await precacheImage(provider,context,onError:(e,_)=>failure=e).timeout(const Duration(seconds:45));if(failure!=null)throw StateError('Could not decode attachment: $failure');}
      try{
        for(var n=0;n<chosen.length;n++){
          if(cancelled||!mounted)break;final i=chosen[n];progress.value='Page ${n+1} of ${chosen.length}';
          final data=viewData(i),images=<String,ImageProvider>{};ImageProvider? pdfImage;
          final w=(data['paperWidth'] as num? ?? defaultDocumentPaperWidth).toDouble(),h=(data['height'] as num).toDouble();
          final ratio=format=='png'?pngExportRatio(w,h):math.min(1.5,4096/math.max(w,h));
          final ref=PdfSourceRef.parse(data['pdfBackground']);
          if(ref!=null){final edge=(math.max(w,h)*ratio).ceil();if(format=='png'&&edge>4096)throw StateError('PDF background exceeds the native 4096-pixel export limit. Export PDF instead.');pdfImage=await NativePdfCache.instance.provider(PdfSourceRef(ref.id,ref.page,pdfRasterEdge(edge)),data['viewPdfSource'] as String?).timeout(const Duration(seconds:90));if(cancelled||!mounted)break;await preload(pdfImage);}
          else if(data['pdfBackground'] is String){pdfImage=await _AttachmentImagePool.get(data['pdfBackground'] as String);if(cancelled||!mounted)break;await preload(pdfImage);}
          for(final item in data['images'] as List? ?? []){if(cancelled||!mounted)break;final raw=item['data'];if(raw is String){final provider=await _AttachmentImagePool.get(raw);if(cancelled||!mounted)break;await preload(provider);images[raw]=provider;}}
          if(cancelled||!mounted)break;
          render.value=(number:i,data:data,images:images,pdf:pdfImage);
          await WidgetsBinding.instance.endOfFrame;await WidgetsBinding.instance.endOfFrame;
          if(cancelled||!mounted)break;
          final box=boundary.currentContext?.findRenderObject();if(box is! RenderRepaintBoundary||!box.hasSize)throw StateError('Page ${i+1} is not ready');
          final image=await box.toImage(pixelRatio:ratio);
          try{final bytes=await image.toByteData(format:ui.ImageByteFormat.png);if(bytes==null)throw StateError('Cannot encode page ${i+1}');png=bytes.buffer.asUint8List(bytes.offsetInBytes,bytes.lengthInBytes);
            if(allPng){pngBytes+=png.length;if(pngBytes>128*1024*1024)throw StateError('PNG archive exceeds the 128 MiB export budget. Export pages individually.');pngFiles[pngExportPageName(filename,i+1,pages.length)]=png;}
            if(format=='pdf'){final pic=pw.MemoryImage(png);final mode=data['paperMode'];final pageFormat=mode=='letter'?PdfPageFormat.letter:mode=='long'?PdfPageFormat(PdfPageFormat.letter.width,PdfPageFormat.letter.width*h/w):PdfPageFormat.a4;pdf.addPage(pw.Page(pageFormat:pageFormat,build:(_)=>pw.Center(child:pw.Image(pic,fit:pw.BoxFit.contain))));}
          }finally{image.dispose();}
        }
        if(!cancelled&&mounted&&allPng&&pngFiles.length==chosen.length){progress.value='Packaging PNG images…';png=await compute(encodePngPages,pngFiles);}
      }finally{if(route.isActive){if(route.isCurrent){route.navigator?.pop();}else{route.navigator?.removeRoute(route);}await route.completed;}render.dispose();progress.dispose();}
      if(!cancelled&&mounted&&png!=null){final bytes=format=='pdf'?await pdf.save():png;await saveNotesFile(fileName:allPng?'$filename-pages.zip':format=='png'?pngExportPageName(filename,chosen.first+1,pages.length):'$filename.$format',bytes:bytes);}
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Export failed: $e')));}
    finally{exportingNote=false;}
  }
  Widget compact(IconData icon,String label,VoidCallback? action,{bool selected=false})=>IconButton(tooltip:label,onPressed:action,visualDensity:VisualDensity.compact,iconSize:24,icon:Icon(icon,color:selected?Theme.of(context).colorScheme.primary:null));
  Widget trayTool(IconData icon,String label,VoidCallback action,{bool selected=false})=>SizedBox.square(dimension:38,child:IconButton(tooltip:label,onPressed:action,padding:EdgeInsets.zero,iconSize:24,icon:Icon(icon,color:selected?Theme.of(context).colorScheme.primary:null)));
  Widget insertTools()=>LunaMenuButton<String>(padding:EdgeInsets.zero,above:true,tooltip:'Insert or page tools',icon:const Icon(Icons.add_circle_outline,size:24),onSelected:(v){switch(v){case 'pdf':addPdf();break;case 'image':addImage();break;case 'audio':addAudio();break;case 'table':addTable();break;case 'textbox':insertElement('tables',{'id':newId(),'rows':[['']],'textBox':true,'h':100.0,'w':.55});break;}},itemBuilder:(_)=>const [PopupMenuItem(value:'pdf',child:Text('Import PDF')),PopupMenuItem(value:'image',child:Text('Insert image')),PopupMenuItem(value:'audio',child:Text('Insert audio')),PopupMenuItem(value:'table',child:Text('Insert table')),PopupMenuItem(value:'textbox',child:Text('Insert text box'))]);
  Widget desktopFormattingToolbar(){
    final owner=rawPage, editing=controller;
    return Pill(radius:26,padding:const EdgeInsets.symmetric(horizontal:3,vertical:3),child:Material(type:MaterialType.transparency,child:ExcludeFocus(child:AnimatedBuilder(animation:editing,builder:(ctx,_){
      final attrs=editing.getSelectionStyle().attributes;
      void apply(q.Attribute a){if(mounted&&identical(rawPage,owner))formatDocumentSelection(a);}
      void value(String key,dynamic v){final a=q.Attribute.fromKeyValue(key,v);if(a!=null)apply(a);}
      Widget icon(IconData glyph,String label,VoidCallback action,{bool active=false})=>SizedBox.square(dimension:36,child:IconButton(tooltip:label,padding:EdgeInsets.zero,iconSize:20,onPressed:action,style:IconButton.styleFrom(backgroundColor:active?Theme.of(ctx).colorScheme.primary.withValues(alpha:.16):Colors.transparent),icon:Icon(glyph,color:active?Theme.of(ctx).colorScheme.primary:null)));
      Widget attr(IconData glyph,String label,q.Attribute a)=>icon(glyph,label,()=>apply(q.Attribute.clone(a,spatialAttributeActive(attrs,a)?null:a.value)),active:spatialAttributeActive(attrs,a));
      Widget menu(String label,String text,List<(String,String)> choices,String key)=>LunaMenuButton<String>(above:true,tooltip:label,child:Padding(padding:const EdgeInsets.symmetric(horizontal:8,vertical:7),child:Row(mainAxisSize:MainAxisSize.min,children:[Text(text,style:const TextStyle(fontSize:12)),const Icon(Icons.arrow_drop_down,size:16)])),onSelected:(v)=>value(key,v=='reset'?null:key=='header'||key=='indent'?int.parse(v):key=='line-height'?double.parse(v):v),itemBuilder:(_)=>[for(final (name,v) in choices)CheckedPopupMenuItem(value:v,checked:'${attrs[key]?.value??'reset'}'==v,child:Text(name))]);
      Widget color(String key,IconData glyph,String label)=>Builder(builder:(anchor)=>icon(glyph,label,()async{
        final selected=await showLunaPopup<int>(anchor,lunaAnchor(anchor),(c,_)=>Padding(padding:const EdgeInsets.all(10),child:Wrap(spacing:10,runSpacing:10,children:[for(final n in [0xff202124,0xffffffff,0xffcf3333,0xffdcb12c,0xff23946b,0xff1459c7,0xff8744b5])InkWell(onTap:()=>Navigator.pop(c,n),child:CircleAvatar(backgroundColor:Color(n),radius:16)),TextButton(onPressed:()async{final custom=await customColor(c,0xff202124);if(custom!=null&&c.mounted)Navigator.pop(c,custom);},child:const Text('Custom')),TextButton(onPressed:()=>Navigator.pop(c,0),child:const Text('Reset'))])),width:240,above:true);
        if(selected!=null&&mounted&&identical(rawPage,owner))value(key,selected==0?null:'#${selected.toRadixString(16).substring(2)}');
      }));
      const divider=SizedBox(height:24,child:VerticalDivider(width:10));
      final tools=Row(mainAxisSize:MainAxisSize.min,children:[
        menu('Paragraph style',switch(attrs['header']?.value){1=>'Title',2=>'Heading',3=>'Subheading',_=>'Body'},const [('Body','reset'),('Title','1'),('Heading','2'),('Subheading','3')],'header'),
        menu('Font size','${attrs['size']?.value??16}',[for(final n in [8,9,10,11,12,14,16,18,20,22,24,26,28,30,32,36,40,48,56,64,72])('$n','$n')],'size'),divider,
        attr(Icons.format_bold,'Bold (Ctrl+B)',q.Attribute.bold),attr(Icons.format_italic,'Italic (Ctrl+I)',q.Attribute.italic),attr(Icons.format_underlined,'Underline (Ctrl+U)',q.Attribute.underline),attr(Icons.strikethrough_s,'Strikethrough',q.Attribute.strikeThrough),color('color',Icons.color_lens_outlined,'Text color'),color('background',Icons.format_color_fill,'Highlight'),divider,
        attr(Icons.format_align_left,'Align left',q.Attribute.leftAlignment),attr(Icons.format_align_center,'Align center',q.Attribute.centerAlignment),attr(Icons.format_align_right,'Align right',q.Attribute.rightAlignment),attr(Icons.format_align_justify,'Justify',q.Attribute.justifyAlignment),
        icon(Icons.format_indent_decrease,'Decrease indent',(){final n=(attrs['indent']?.value as int? ?? 0)-1;apply(q.Attribute.clone(q.Attribute.indent,n<=0?null:n));}),icon(Icons.format_indent_increase,'Increase indent',(){final n=((attrs['indent']?.value as int? ?? 0)+1).clamp(0,8).toInt();apply(q.Attribute.clone(q.Attribute.indent,n));}),menu('Line spacing','${attrs['line-height']?.value??1.0}',const [('Single','1.0'),('1.15','1.15'),('1.5','1.5'),('Double','2.0')],'line-height'),divider,
        attr(Icons.format_list_bulleted,'Bulleted list',q.Attribute.ul),attr(Icons.format_list_numbered,'Numbered list',q.Attribute.ol),attr(Icons.checklist,'Checklist',q.Attribute.unchecked),divider,
        icon(Icons.table_chart_outlined,'Insert table',addTable),icon(Icons.image_outlined,'Insert image',addImage),icon(Icons.audio_file_outlined,'Insert audio',addAudio),icon(Icons.text_fields,'Insert text box',()=>insertElement('tables',{'id':newId(),'rows':[['']],'textBox':true,'h':100.0,'w':.55})),icon(Icons.picture_as_pdf_outlined,'Import PDF',addPdf),
        if(selectedElement!=null)...[divider,icon(Icons.link,'Anchor to text',anchorSelectedAttachment),icon(Icons.copy_outlined,'Copy selected object',copyAttachment),icon(selectedAttachment()?['locked']==true?Icons.lock_open_outlined:Icons.lock_outline,'Toggle object lock',toggleAttachmentLock),icon(Icons.delete_outline,'Delete selected object',(){final item=selectedAttachment();if(item!=null)deleteElement(item,rawPage);})],
      ]);
      return LayoutBuilder(builder:(ctx,bounds){
        void move(double direction){if(!desktopFormatScroll.hasClients)return;final pos=desktopFormatScroll.position;final target=(pos.pixels+direction*240).clamp(0.0,pos.maxScrollExtent).toDouble();if(GlassSettings.of(ctx).reduceMotion||MediaQuery.of(ctx).disableAnimations){desktopFormatScroll.jumpTo(target);}else{desktopFormatScroll.animateTo(target,duration:const Duration(milliseconds:160),curve:Curves.easeOutCubic);}}
        final scroll=NotificationListener<ScrollMetricsNotification>(onNotification:(n){if(n.depth==0){final needs=n.metrics.maxScrollExtent+n.metrics.viewportDimension>bounds.maxWidth+.5;if(desktopFormatOverflow.value!=needs){WidgetsBinding.instance.addPostFrameCallback((_){if(mounted&&desktopFormatOverflow.value!=needs)desktopFormatOverflow.value=needs;});WidgetsBinding.instance.ensureVisualUpdate();}}return false;},child:SingleChildScrollView(key:const PageStorageKey('desktop-format-scroll'),controller:desktopFormatScroll,scrollDirection:Axis.horizontal,child:tools));
        return ValueListenableBuilder<bool>(valueListenable:desktopFormatOverflow,child:scroll,builder:(ctx,overflow,child)=>Row(mainAxisSize:MainAxisSize.min,mainAxisAlignment:MainAxisAlignment.center,children:[overflow?icon(Icons.chevron_left,'Scroll formatting tools left',()=>move(-1)):const SizedBox.shrink(),Flexible(child:child!),overflow?icon(Icons.chevron_right,'Scroll formatting tools right',()=>move(1)):const SizedBox.shrink()]));
      });
    }))));
  }
  Widget inkUtilityTools(Widget style,bool singleRow){
    final tools=<Widget>[
      SizedBox.square(dimension:38,child:LunaMenuButton<String>(padding:EdgeInsets.zero,above:true,tooltip:'Fit / View',icon:Icon(Icons.fit_screen,size:24,color:padOpen?Theme.of(context).colorScheme.primary:null),onSelected:(value){if(value=='fit')fitWidth();else if(value=='pad')openEasyWritingPad();else toggleView();},itemBuilder:(_)=>const [PopupMenuItem(value:'fit',child:Text('Fit to width')),PopupMenuItem(value:'pad',child:Text('Easy Writing Pad')),PopupMenuItem(value:'view',child:Text('Scroll / View'))])),
      trayTool(canvasLocked?Icons.lock:Icons.lock_open,'Canvas lock',()=>setState(()=>canvasLocked=!canvasLocked),selected:canvasLocked),
      SizedBox.square(dimension:38,child:LunaMenuButton<String>(padding:EdgeInsets.zero,above:true,tooltip:'Lasso',icon:Icon(Icons.gesture,size:24,color:penTool=='lasso'?Theme.of(context).colorScheme.primary:null),onSelected:(v){if(v=='toggle')toggleLasso();else{setState(()=>rectangleLasso=v=='rectangle');if(penTool!='lasso')toggleLasso();}},itemBuilder:(_)=>[const PopupMenuItem(value:'toggle',child:Text('Toggle lasso')),CheckedPopupMenuItem(value:'freehand',checked:!rectangleLasso,child:const Text('Freehand')),CheckedPopupMenuItem(value:'rectangle',checked:rectangleLasso,child:const Text('Rectangle'))])),
      SizedBox.square(dimension:38,child:LunaMenuButton<String>(padding:EdgeInsets.zero,above:true,tooltip:'Shapes',icon:Icon(Icons.category_outlined,size:24,color:isShape?Theme.of(context).colorScheme.primary:null),onSelected:(v)=>pickPen(v,size:2.5),itemBuilder:(_)=>const [PopupMenuItem(value:'line',child:Text('Straight line')),PopupMenuItem(value:'rectangle',child:Text('Rectangle')),PopupMenuItem(value:'ellipse',child:Text('Ellipse'))])),
      style,SizedBox.square(dimension:38,child:insertTools()),
    ];
    return singleRow?Row(mainAxisSize:MainAxisSize.min,children:tools):Column(mainAxisSize:MainAxisSize.min,children:[Row(mainAxisSize:MainAxisSize.min,children:tools.take(3).toList()),Row(mainAxisSize:MainAxisSize.min,children:tools.skip(3).toList())]);
  }
  Widget bottomToolbar()=>Pill(padding:const EdgeInsets.symmetric(horizontal:2,vertical:2),child:bottomTools());
  Widget bottomTools({bool embedded=false})=>embedded?Column(mainAxisSize:MainAxisSize.min,children:[Row(mainAxisSize:MainAxisSize.min,children:[
    trayTool(Icons.zoom_in_map,'Easy Writing Pad',openEasyWritingPad,selected:padOpen),
    trayTool(canvasLocked?Icons.lock:Icons.lock_open,'Canvas lock',()=>setState(()=>canvasLocked=!canvasLocked),selected:canvasLocked),
    SizedBox(width:38,height:38,child:LunaMenuButton<String>(padding:EdgeInsets.zero,above:true,tooltip:'Lasso',icon:Icon(Icons.gesture,size:24,color:penTool=='lasso'?Theme.of(context).colorScheme.primary:null),onSelected:(v){if(v=='toggle')toggleLasso();else{setState(()=>rectangleLasso=v=='rectangle');if(penTool!='lasso')toggleLasso();}},itemBuilder:(_)=>[const PopupMenuItem(value:'toggle',child:Text('Toggle lasso')),CheckedPopupMenuItem(value:'freehand',checked:!rectangleLasso,child:const Text('Freehand')),CheckedPopupMenuItem(value:'rectangle',checked:rectangleLasso,child:const Text('Rectangle'))])),
    ]),Row(mainAxisSize:MainAxisSize.min,children:[
    SizedBox(width:38,height:38,child:LunaMenuButton<String>(padding:EdgeInsets.zero,above:true,tooltip:'Shapes',icon:const Icon(Icons.category_outlined,size:24),onSelected:(v)=>pickPen(v,size:2.5),itemBuilder:(_)=>const [PopupMenuItem(value:'line',child:Text('Straight line')),PopupMenuItem(value:'rectangle',child:Text('Rectangle')),PopupMenuItem(value:'ellipse',child:Text('Ellipse'))])),
    SizedBox(width:38,height:38,child:insertTools()),
    ])]):SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(mainAxisSize:MainAxisSize.min,children:[
    if(mode=='ink')compact(Icons.zoom_in_map,'Easy Writing Pad',openEasyWritingPad,selected:padOpen),
    if(mode=='ink')const SizedBox(height:28,child:VerticalDivider(width:8)),
    if(mode=='text')Row(mainAxisSize:MainAxisSize.min,children:[KeyedSubtree(key:styleKey,child:compact(Icons.format_size,'Style',showStyle))]) else Row(mainAxisSize:MainAxisSize.min,children:[
        if(mode=='ink')...[
          compact(canvasLocked?Icons.lock:Icons.lock_open,'Canvas lock',()=>setState(()=>canvasLocked=!canvasLocked),selected:canvasLocked),
          if(!embedded)KeyedSubtree(key:penKey,child:compact(Icons.edit,'Show pen tray',()=>setState(()=>penTrayVisible=true),selected:penTrayVisible)),
          LunaMenuButton<String>(padding:EdgeInsets.zero,above:true,tooltip:'Lasso: tap to toggle, long menu to change shape',icon:Icon(Icons.gesture,color:penTool=='lasso'?Theme.of(context).colorScheme.primary:null),onSelected:(v){if(v=='toggle')toggleLasso();else{setState(()=>rectangleLasso=v=='rectangle');if(penTool!='lasso')toggleLasso();}},itemBuilder:(_)=>[const PopupMenuItem(value:'toggle',child:Text('Toggle lasso')),CheckedPopupMenuItem(value:'freehand',checked:!rectangleLasso,child:const Text('Freehand')),CheckedPopupMenuItem(value:'rectangle',checked:rectangleLasso,child:const Text('Rectangle'))]),
          if(selectedInk.isNotEmpty)compact(Icons.delete_outline,'Delete selected strokes',deleteSelection),
          LunaMenuButton<String>(padding:EdgeInsets.zero,above:true,tooltip:'Shapes',icon:Icon(Icons.category_outlined,color:isShape?Theme.of(context).colorScheme.primary:null),onSelected:(v)=>pickPen(v,size:2.5),itemBuilder:(_)=>const [PopupMenuItem(value:'line',child:Text('Straight line')),PopupMenuItem(value:'rectangle',child:Text('Rectangle')),PopupMenuItem(value:'ellipse',child:Text('Ellipse'))]),

        ],
        
      ]),
    if(selectedElement!=null&&mode=='text')...[
      compact(Icons.link,'Anchor to text',anchorSelectedAttachment),
      const SizedBox(height:28,child:VerticalDivider(width:8)),
      compact(Icons.copy_outlined,'Copy selected object',copyAttachment),
      compact(selectedAttachment()?['locked']==true?Icons.lock_open_outlined:Icons.lock_outline,
        selectedAttachment()?['locked']==true?'Unlock object':'Lock object',toggleAttachmentLock),
      compact(Icons.delete_outline,'Delete selected object',(){final item=selectedAttachment();if(item!=null)deleteElement(item,rawPage);}),
    ],
    const SizedBox(height:28,child:VerticalDivider(width:8)),
    LunaMenuButton<String>(padding:EdgeInsets.zero,above:true,tooltip:'Insert or page tools',icon:const Icon(Icons.add_circle_outline),onSelected:(v){switch(v){case 'pdf':addPdf();break;case 'image':addImage();break;case 'audio':addAudio();break;case 'table':addTable();break;case 'textbox':insertElement('tables',{'id':newId(),'rows':[['']],'textBox':true,'h':100.0,'w':.55});break;}},itemBuilder:(_)=>[
      const PopupMenuItem(value:'pdf',child:Text('Import PDF')),const PopupMenuItem(value:'image',child:Text('Insert image')),const PopupMenuItem(value:'audio',child:Text('Insert audio')),const PopupMenuItem(value:'table',child:Text('Insert table')),const PopupMenuItem(value:'textbox',child:Text('Insert text box')),
    ]),
  ]));
  Widget pageList({bool pop=false})=>StatefulBuilder(builder:(ctx,refresh){
    void closeIfDialog(){if(pop&&Navigator.canPop(ctx))Navigator.pop(ctx);}
    void choose(int i){closeIfDialog();switchPage(i);}
    void applyPageAction(int i,String action){
      if(i<0||i>=pages.length)return;
      final raw=pages[i] as Map;
      if(action=='open'){choose(i);return;}
      if(action=='delete'){
        closeIfDialog();unawaited(removePage(at:i).then((_){if(!pop&&mounted)refresh((){});}));return;
      }
      save();
      if(action=='duplicate'){
        final at=pages.indexOf(raw);if(at<0)return;
        setState((){pages.insert(at+1,duplicatePage(raw));pending=true;resetDocumentAnchor();});
        changed();closeIfDialog();switchPage(at+1);return;
      }
      if(action=='before'||action=='after'){
        final at=pages.indexOf(raw);if(at<0)return;
        closeIfDialog();insertPageAt(at+(action=='after'?1:0));return;
      }
      if(action=='clear'){closeIfDialog();switchPage(i);clearPage();return;}
      if(!pop&&mounted)refresh((){});
    }
    return Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(8,4,4,8),child:Row(children:[
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Text('Pages',style:TextStyle(fontWeight:FontWeight.w600,fontSize:18)),
          Text('${pages.length} pages • drag a handle to reorder',style:Theme.of(ctx).textTheme.bodySmall),
        ])),
        if(removedPages.isNotEmpty)IconButton(tooltip:'Undo delete page',icon:const Icon(Icons.undo),onPressed:(){closeIfDialog();restorePage();if(!pop&&mounted)refresh((){});}),
        IconButton(tooltip:'Add page',icon:const Icon(Icons.add_circle_outline),onPressed:(){closeIfDialog();addPage();if(!pop&&mounted)refresh((){});}),
        if(pop)IconButton(tooltip:'Close page manager',icon:const Icon(Icons.close),onPressed:closeIfDialog),
      ])),
      Expanded(child:ReorderableListView.builder(
        padding:const EdgeInsets.fromLTRB(5,2,5,20),buildDefaultDragHandles:false,itemCount:pages.length,
        onReorder:(old,next){
          clearDocumentSelection();save();final current=rawPage;
          setState((){if(next>old)next--;final moving=pages.removeAt(old);pages.insert(next,moving);index=pages.indexOf(current);resetDocumentAnchor();});
          changed();refresh((){});
        },
        itemBuilder:(_,i){
          final raw=pages[i] as Map;
          final active=i==index;
          return Padding(key:ObjectKey(raw),padding:const EdgeInsets.symmetric(vertical:5,horizontal:2),child:Material(
            color:active?Theme.of(ctx).colorScheme.primary.withValues(alpha:.12):Theme.of(ctx).colorScheme.surfaceContainerLow,
            borderRadius:BorderRadius.circular(16),clipBehavior:Clip.antiAlias,
            child:InkWell(onTap:()=>choose(i),child:Padding(padding:const EdgeInsets.all(8),child:Row(children:[
              RepaintBoundary(child:Container(width:78,height:104,clipBehavior:Clip.hardEdge,
                decoration:BoxDecoration(color:Colors.white,border:Border.all(color:active?Theme.of(ctx).colorScheme.primary:Colors.grey.withValues(alpha:.4),width:active?2:1),borderRadius:BorderRadius.circular(7)),
                child:FittedBox(fit:BoxFit.contain,child:SizedBox(width:(raw['paperWidth'] as num? ?? 720).toDouble(),child:ReadPage(key:ValueKey('thumb-${identityHashCode(raw)}-$editSerial'),data:thumbnailData(i),thumbnail:true,paper:paperFor(raw,false),dark:false,pattern:paperPattern(raw)))))),
              const SizedBox(width:10),
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text('Page ${i+1}',style:TextStyle(fontWeight:active?FontWeight.w700:FontWeight.w500)),
                if(active)Text('Current',style:TextStyle(fontSize:12,color:Theme.of(ctx).colorScheme.primary)),
              ])),
              LunaMenuButton<String>(tooltip:'Page actions',icon:const Icon(Icons.more_vert,size:20),
                onSelected:(action)=>applyPageAction(i,action),itemBuilder:(_)=>[
                  const PopupMenuItem(value:'open',child:Text('Open page')),
                  const PopupMenuItem(value:'duplicate',child:Text('Duplicate page')),
                  const PopupMenuItem(value:'before',child:Text('Insert before')),
                  const PopupMenuItem(value:'after',child:Text('Insert after')),
                  const PopupMenuItem(value:'clear',child:Text('Clear page')),
                  PopupMenuItem(value:'delete',enabled:pages.length>1,child:const Text('Remove Page')),
                ]),
              ReorderableDragStartListener(index:i,child:const SizedBox(width:34,height:52,child:Icon(Icons.drag_handle))),
            ]))),
          ));
        },
      )),
    ]);
  });
  void showPages(){clearDocumentSelection();showDialog<void>(context:context,barrierColor:Colors.black.withValues(alpha:.65),builder:(ctx){
    final size=MediaQuery.sizeOf(ctx),tablet=size.width>=720;
    return LunaDialog(alignment:tablet?Alignment.centerRight:Alignment.center,
      insetPadding:EdgeInsets.symmetric(horizontal:tablet?16:8,vertical:12),
      shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(24)),
      child:SafeArea(child:SizedBox(
        // The tablet Page Manager is a one-column side gallery, not a modal
        // stretched across the entire editing canvas.
        width:tablet?math.min(390.0,size.width*.42):math.max(220.0,size.width-16),
        height:math.max(300.0,size.height-MediaQuery.paddingOf(ctx).vertical-56),
        child:Padding(padding:const EdgeInsets.all(8),child:pageList(pop:true)))));
  });}
 Future<void> anchored(GlobalKey key,Widget Function(BuildContext,StateSetter) content,{double? height})async{final anchor=key.currentContext;if(anchor==null)return;await showLunaPopup<void>(context,lunaAnchor(anchor),content,width:440,maxHeight:height,above:true,centered:true);}

  void showPens(){anchored(penKey,(ctx,update)=>SingleChildScrollView(child:Padding(padding:const EdgeInsets.all(8),child:Column(mainAxisSize:MainAxisSize.min,children:[Row(mainAxisAlignment:MainAxisAlignment.spaceAround,children:[for(final entry in [('pen','Ball',Icons.edit),('fountain','Fountain',Icons.draw),('pencil','Pencil',Icons.create_outlined),('calligraphy','Nib',Icons.architecture),('highlighter','Highlight',Icons.brush),('eraser','Erase',Icons.auto_fix_normal)])Flexible(child:InkWell(onTap:(){pickPen(entry.$1,size:entry.$1=='highlighter'?14:2.5);update((){});},child:Column(mainAxisSize:MainAxisSize.min,children:[Icon(entry.$3,size:30,color:penTool==entry.$1?Theme.of(context).colorScheme.primary:null),Text(entry.$2,style:const TextStyle(fontSize:10))])))]),if(eraser)SegmentedButton<String>(segments:const [ButtonSegment(value:'eraser',label:Text('Stroke')),ButtonSegment(value:'area',label:Text('Area'))],selected:{penTool},onSelectionChanged:(v){pickPen(v.first);update((){});}),Row(children:[Text('${(width/3.78).toStringAsFixed(1)} mm'),Expanded(child:Slider(value:width.clamp(1,24).toDouble(),min:1,max:24,onChanged:(v){setState(()=>width=v);update((){});}))]),if(penTool=='calligraphy')Row(children:[Text('${nibAngle.round()}°'),Expanded(child:Slider(value:nibAngle,min:0,max:90,onChanged:(v){setState(()=>nibAngle=v);update((){});}))]),Wrap(spacing:8,children:[for(final c in [0xff202124,0xffcf3333,0xffdcb12c,0xff23946b,0xff1459c7,0xff8744b5,0xffffffff])InkWell(onTap:(){setState(()=>inkColor=c);update((){});},child:CircleAvatar(radius:14,backgroundColor:Color(c),child:c==inkColor?const Icon(Icons.check,size:16,color:Colors.grey):null))]),Row(children:[const Text('Opacity'),Expanded(child:Slider(value:penOpacity,min:.1,max:1,onChanged:(v){setState(()=>penOpacity=v);update((){});}))]),TextButton(onPressed:()async{final c=await customColor(ctx,inkColor);if(c!=null&&mounted){setState(()=>inkColor=c);update((){});}},child:const Text('Custom color')),TextButton(onPressed:(){savePens();Navigator.pop(ctx);},child:const Text('Done'))]))),height:390);}
  void showStyle(){final selection=controller.selection;anchored(styleKey,(ctx,update){final theme=Theme.of(ctx);final accent=theme.colorScheme.primary;final attrs=controller.getSelectionStyle().attributes;final colorAnchor=GlobalKey(),highlightAnchor=GlobalKey();void format(q.Attribute attribute){if(!hasDocumentSelection)controller.updateSelection(selection,q.ChangeSource.local);formatDocumentSelection(attribute);update((){});}
    Widget button(Widget icon,VoidCallback action,{bool active=false,String? label,VoidCallback? onLongPress,int flex=1})=>Expanded(flex:flex,child:Padding(padding:const EdgeInsets.all(1),child:Tooltip(message:label??'',triggerMode:onLongPress==null?null:TooltipTriggerMode.manual,child:InkWell(onTap:action,onLongPress:onLongPress,borderRadius:BorderRadius.circular(4),child:Container(height:44,decoration:BoxDecoration(color:active?accent:theme.colorScheme.surfaceContainerHighest.withValues(alpha:.85),borderRadius:BorderRadius.circular(4)),alignment:Alignment.center,child:IconTheme(data:IconThemeData(size:22,color:active?Colors.white:theme.colorScheme.onSurface),child:DefaultTextStyle(style:TextStyle(fontSize:12,color:active?Colors.white:theme.colorScheme.onSurface),child:icon)))))));
    Widget group(List<Widget> children)=>ClipRRect(borderRadius:BorderRadius.circular(14),child:Row(children:children));
    void toggle(q.Attribute attr){format(q.Attribute.clone(attr,spatialAttributeActive(attrs,attr)?null:attr.value));}
    Future<void> sizes(BuildContext anchor)async{final current=double.tryParse('${attrs['size']?.value??16}')?.round()??16;const options=[8,9,10,11,12,14,16,18,20,22,24,26,28,30,32,36,40,48,56,64,72];final size=await showLunaPopup<int>(ctx,lunaAnchor(anchor),(c,_)=>LunaFontSizeList(options:options,current:current,onSelected:(n)=>Navigator.pop(c,n)),width:180,maxHeight:240,above:true);if(size!=null&&mounted&&ctx.mounted){final a=q.Attribute.fromKeyValue('size','$size');if(a!=null)format(a);}}
    Future<void> spacing(BuildContext anchor)async{final h=await showLunaPopup<double>(ctx,lunaAnchor(anchor),(c,_)=>SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[for(final n in [1.0,1.15,1.5,2.0])ListTile(dense:true,title:Text('$n'),trailing:attrs['line-height']?.value==n?Icon(Icons.check,color:accent):null,onTap:()=>Navigator.pop(c,n))])),width:160,above:true);if(h!=null&&mounted&&ctx.mounted){final a=q.Attribute.fromKeyValue('line-height',h);if(a!=null)format(a);}}

    Future<void> colors(String key,BuildContext anchor)async{final c=await showLunaPopup<int>(ctx,lunaAnchor(anchor),(c,_)=>SingleChildScrollView(child:Padding(padding:const EdgeInsets.all(12),child:Column(mainAxisSize:MainAxisSize.min,children:[Text(key=='color'?'Text color':'Highlight'),const SizedBox(height:8),Wrap(spacing:10,runSpacing:10,children:[for(final v in [0xff202124,0xffffffff,0xffcf3333,0xffdcb12c,0xff23946b,0xff1459c7,0xff8744b5])InkWell(onTap:()=>Navigator.pop(c,v),child:CircleAvatar(backgroundColor:Color(v),radius:17)),TextButton(onPressed:()async{final value=await customColor(c,0xff202124);if(value!=null&&c.mounted)Navigator.pop(c,value);},child:const Text('Custom')),TextButton(onPressed:()=>Navigator.pop(c,0),child:const Text('Reset'))])]))),width:240,above:true);if(c!=null&&mounted&&ctx.mounted){final a=q.Attribute.fromKeyValue(key,c==0?null:'#${c.toRadixString(16).substring(2)}');if(a!=null)format(a);}}
    Widget attr(IconData icon,q.Attribute a,String label)=>button(Icon(icon),()=>toggle(a),active:spatialAttributeActive(attrs,a),label:label);
    return SingleChildScrollView(child:Padding(padding:const EdgeInsets.all(10),child:Column(mainAxisSize:MainAxisSize.min,children:[Row(children:[const Expanded(child:Text('Style',style:TextStyle(fontSize:20))),tool(Icons.close,'Close',()=>Navigator.pop(ctx))]),group([for(final e in [('Title',q.Attribute.h1),('Heading',q.Attribute.h2),('Subheading',q.Attribute.h3),('Body',q.Attribute.header)])button(FittedBox(fit:BoxFit.scaleDown,child:Text(e.$1,style:TextStyle(fontSize:switch(e.$1){'Title'=>22,'Heading'=>18,_=>16},fontWeight:FontWeight.w500))),()=>format(e.$1=='Body'?q.Attribute.clone(q.Attribute.header,null):e.$2),active:e.$1=='Body'?attrs['header']==null:attrs['header']?.value==e.$2.value,flex:switch(e.$1){'Title'=>105,'Heading'=>140,'Subheading'=>165,_=>90})]),const SizedBox(height:8),group([attr(Icons.format_bold,q.Attribute.bold,'Bold'),attr(Icons.format_italic,q.Attribute.italic,'Italic'),attr(Icons.format_underlined,q.Attribute.underline,'Underline'),attr(Icons.strikethrough_s,q.Attribute.strikeThrough,'Strike'),button(Icon(Icons.color_lens_outlined,key:colorAnchor),(){final a=colorAnchor.currentContext;if(a!=null)colors('color',a);},label:'Text color'),button(Icon(Icons.format_color_fill,key:highlightAnchor),(){final a=highlightAnchor.currentContext;if(a!=null)colors('background',a);},label:'Highlight')]),const SizedBox(height:8),Row(children:[Expanded(child:Builder(builder:(anchor)=>group([button(Text('${attrs['size']?.value??16} ▾',style:const TextStyle(fontSize:16)),()=>sizes(anchor),label:'Font size')]))),const SizedBox(width:8),Expanded(flex:3,child:group([attr(Icons.checklist,q.Attribute.unchecked,'Checklist'),attr(Icons.format_list_bulleted,q.Attribute.ul,'Bullets'),attr(Icons.format_list_numbered,q.Attribute.ol,'Numbers')])),const SizedBox(width:8),Expanded(child:Builder(builder:(anchor)=>group([button(const Icon(Icons.format_line_spacing),()=>spacing(anchor),label:'Line spacing')])))]),const SizedBox(height:8),Row(children:[Expanded(flex:2,child:group([attr(Icons.format_align_left,q.Attribute.leftAlignment,'Left'),attr(Icons.format_align_center,q.Attribute.centerAlignment,'Center'),attr(Icons.format_align_right,q.Attribute.rightAlignment,'Right'),attr(Icons.format_align_justify,q.Attribute.justifyAlignment,'Justify')])),const SizedBox(width:8),Expanded(child:group([button(const Icon(Icons.format_indent_increase),(){final n=((attrs['indent']?.value as int? ?? 0)+1).clamp(0,8).toInt();format(q.Attribute.clone(q.Attribute.indent,n));}),button(const Icon(Icons.format_indent_decrease),(){final n=(attrs['indent']?.value as int? ?? 0)-1;format(q.Attribute.clone(q.Attribute.indent,n<=0?null:n));})]))])])));
  });}

  Future<void> addAudio({String? droppedPath}) async {try{final owner=rawPage;final picked=droppedPath==null?await FilePicker.platform.pickFiles(type:FileType.audio):null;if((picked==null&&droppedPath==null)||!mounted)return;final file=droppedPath==null?picked!.files.single:PlatformFile(name:File(droppedPath).uri.pathSegments.last,path:droppedPath,size:await File(droppedPath).length());if(Platform.isWindows&&file.size>64*1024*1024)throw const FormatException('Audio exceeds 64 MiB');if(file.path==null)throw StateError('Audio file cannot be accessed');final encoded=await compute(encodeAudioFile,file.path!);int? duration;try{duration=await const MethodChannel('luna/audio').invokeMethod<int>('metadata',{'id':'metadata','path':file.path!});}catch(_){}if(!mounted||!identical(rawPage,owner))return;final id=newId();insertElement('audio',{'id':id,'name':file.name,'data':encoded,'h':100.0,if(duration!=null&&duration>0)'durationMs':duration});}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Audio import failed: $e')));}}
  Widget audioTile(int i,Map rawPage,{double? floatingWidth,bool preview=false}){final item=(rawPage['audio'] as List)[i] as Map;return element(item,AudioElement(key:ValueKey(item['id']),data:item['data'] as String,name:item['name'] as String? ?? 'Audio recording',initialDuration:(item['durationMs'] as num? ?? 0).toInt()),rotate:true,owner:rawPage,floatingWidth:floatingWidth,preview:preview);}
  void deleteElement(Map item,Map owner){
    hideKeyboard();final id=item['id'] as String;final before=attachmentSnapshot(owner),after=copyJson(before);after['delta']=removeAttachmentBlock(after['delta'] as List,id);
    for(final k in attachmentKinds){(after[k] as List).removeWhere((v)=>v['id']==id);}
    try{commitAttachmentTransaction(Map<Map,Json>.identity()..[owner]=before,Map<Map,Json>.identity()..[owner]=after,id);chooseElement(null);changed();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Could not delete attachment: $e')));}
  }
  void duplicateAttachment(Map owner,Map item){
    final id=item['id'] as String;final kind=attachmentKinds.firstWhere((k)=>(owner[k] as List? ?? []).any((e)=>e['id']==id));final before=attachmentSnapshot(owner),after=copyJson(before);final at=lunaAnchorOffset(after['delta'] as List,id);if(at==null)return;
    final clone=Map<String,dynamic>.from(copyJsonValue(item) as Map);final fresh=newId();clone['id']=fresh;clone.remove('y');(after[kind] as List).add(clone);after['delta']=insertAttachmentBlock(after['delta'] as List,fresh,at+2);
    hideKeyboard();try{commitAttachmentTransaction(Map<Map,Json>.identity()..[owner]=before,Map<Map,Json>.identity()..[owner]=after,fresh);chooseElement(fresh);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Could not duplicate attachment: $e')));}
  }
  List<Map<String,dynamic>>? copiedInk;
  int copiedInkPasteCount=0;
  int? inkContextPointer;
  Future<void> inkContext(Offset global)async{
    if(!desktop||mode!='ink'||pointer!=null||nativeBusy)return;
    final has=selectedInk.isNotEmpty,locked=selectionLockedInk;
    final action=await showLunaPopup<String>(context,Rect.fromLTWH(global.dx,global.dy,1,1),(c,_)=>Column(mainAxisSize:MainAxisSize.min,children:[for(final entry in [('copy','Copy',Icons.content_copy,has),('cut','Cut',Icons.content_cut,has&&!locked),('paste','Paste drawing',Icons.content_paste,copiedInk!=null),('all','Select all strokes',Icons.select_all,ink.isNotEmpty),('delete','Delete',Icons.delete_outline,has&&!locked)])ListTile(dense:true,leading:Icon(entry.$3,size:19),title:Text(entry.$2),enabled:entry.$4,onTap:entry.$4?()=>Navigator.pop(c,entry.$1):null)]),width:224,focusMenu:true);
    if(!mounted||action==null)return;if(action=='all'){setState(()=>selectedInk..clear()..addAll(List<int>.generate(ink.length,(i)=>i)));inkRevision(rawPage).value++;}else if(action=='copy'||action=='cut'){final saved=Set<int>.of(selectedInk);copyInkSelection();if(action=='cut'&&!locked){selectedInk.addAll(saved);deleteSelection();}}else if(action=='paste'){pasteInkSelection();}else if(action=='delete'&&!locked){deleteSelection();}
  }
  Future<void> attachmentContext(Map item,Map owner,Offset global)async{
    if(!desktop||resizing||pointer!=null||nativeBusy)return;final i=pages.indexOf(owner);if(i<0)return;if(index!=i)switchPage(i,reveal:false);chooseElement(item['id'] as String);final locked=isAttachmentLocked(item);
    final action=await showLunaPopup<String>(context,Rect.fromLTWH(global.dx,global.dy,1,1),(c,_)=>Column(mainAxisSize:MainAxisSize.min,children:[for(final entry in [('copy','Copy',Icons.content_copy,true),('cut','Cut',Icons.content_cut,!locked),('delete','Delete',Icons.delete_outline,!locked),('paste','Paste object',Icons.content_paste,copiedAttachment!=null)])ListTile(dense:true,leading:Icon(entry.$3,size:19),title:Text(entry.$2),enabled:entry.$4,onTap:entry.$4?()=>Navigator.pop(c,entry.$1):null)]),width:220,focusMenu:true);
    if(!mounted||!identical(owner,rawPage)||action==null)return;if(action=='copy'||action=='cut')copyAttachment();if((action=='cut'||action=='delete')&&!isAttachmentLocked(item))deleteElement(item,owner);if(action=='paste')pasteAttachment();
  }
  bool get selectionLockedInk=>selectedInk.any((i)=>i<ink.length&&(ink[i] as Map)['locked']==true);
  void copyInkSelection(){if(selectedInk.isEmpty)return;
    copiedInk=[for(final i in selectedInk.toList()..sort())if(i<ink.length)Map<String,dynamic>.from(copyJsonValue(ink[i]) as Map)];
    copiedInkPasteCount=0;copiedAttachment=null;copiedAttachmentKind=null;
    setState(()=>selectedInk.clear());
  }
  void pasteInkSelection(){final copied=copiedInk;if(copied==null||copied.isEmpty)return;
    snapshot();copiedInkPasteCount++;
    final dx=.025*copiedInkPasteCount,dy=18.0*copiedInkPasteCount;
    final clones=[for(final source in copied)copyJson(source)];
    for(final c in clones){c.remove('locked');c['points']=[for(final original in c['points'] as List)
      [((original[0] as num).toDouble()+dx).clamp(0.0,1.0).toDouble(),(original[1] as num).toDouble()+dy,if(original.length>2)original[2]]];}
    ink.addAll(clones);timeline.record(pages,index);inkRevision(rawPage).value++;changed(needsFlow:false);setState((){});
  }
  void lockInkSelection(){if(selectedInk.isEmpty)return;
    final lock=!selectionLockedInk;snapshot();
    for(final i in selectedInk){if(i>=ink.length)continue;final item=ink[i] as Map;if(lock){item['locked']=true;}else{item.remove('locked');}}
    timeline.record(pages,index);InkPainter.invalidate([for(final i in selectedInk)if(i<ink.length)ink[i]]);inkRevision(rawPage).value++;changed(needsFlow:false);setState(()=>selectedInk.clear());
  }
  Widget inkSelectionToolbar()=>Pill(radius:23,child:SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(mainAxisSize:MainAxisSize.min,children:[
    compact(Icons.copy_outlined,'Copy selected drawing',copyInkSelection),
    compact(selectionLockedInk?Icons.lock_open_outlined:Icons.lock_outline,selectionLockedInk?'Unlock strokes':'Lock strokes',lockInkSelection),
    compact(Icons.delete_outline,'Delete selected strokes',deleteSelection),
    compact(Icons.close,'Clear selection',()=>setState(()=>selectedInk.clear())),
  ])));
  Map<String,dynamic>? copiedAttachment;
  String? copiedAttachmentKind;
  int attachmentPasteCount=0;
  bool isAttachmentLocked(Map item)=>item['locked']==true;
  void copyAttachment(){final item=selectedAttachment();if(item==null)return;copiedInk=null;copiedInkPasteCount=0;
    copiedAttachment=Map<String,dynamic>.from(copyJsonValue(item) as Map);
    copiedAttachmentKind=attachmentKinds.firstWhere((kind)=>(rawPage[kind] as List? ?? []).any((c)=>c['id']==item['id']));
    attachmentPasteCount=0;setState(()=>selectedElement=null);
  }
  void pasteAttachment(){final source=copiedAttachment,kind=copiedAttachmentKind;if(source==null||kind==null)return;
    final item=copyJson(source);item['id']=newId();item.remove('locked');item.remove('y');
    item['x']=((item['x'] as num? ?? .3).toDouble()+.045*(attachmentPasteCount+1)).clamp(0.0,.85).toDouble();
    if(item['spatialY'] is num)item['spatialY']=(item['spatialY'] as num).toDouble()+22*(attachmentPasteCount+1);
    insertElement(kind,item);attachmentPasteCount++;setState((){});
  }
  void cancelAttachmentCopy(){setState((){copiedAttachment=null;copiedAttachmentKind=null;attachmentPasteCount=0;copiedInk=null;copiedInkPasteCount=0;});}
  void toggleAttachmentLock(){final item=selectedAttachment();if(item==null)return;final before=elementState(item);final locked=item['locked']==true;
    setState((){if(locked){item.remove('locked');}else{item['locked']=true;}});
    rememberElementEdit(rawPage,item,before);elementRefresh.value++;changed();if(!locked)chooseElement(null);
  }
  void offerAttachmentUnlock(Map item){if(!isAttachmentLocked(item))return;
    showLunaSheet<void>(context:context,builder:(ctx)=>SafeArea(child:ListTile(leading:const Icon(Icons.lock_open_outlined),title:const Text('Unlock object'),onTap:(){Navigator.pop(ctx);chooseElement(item['id'] as String);toggleAttachmentLock();})));
  }
  Widget floatingAttachmentPaste()=>Pill(radius:22,child:Row(mainAxisSize:MainAxisSize.min,children:[
    TextButton.icon(onPressed:copiedInk!=null?pasteInkSelection:pasteAttachment,icon:const Icon(Icons.content_paste_outlined,size:19),label:const Text('Paste')),
    const SizedBox(height:22,child:VerticalDivider(width:8)),
    IconButton(tooltip:'Cancel copied object',onPressed:cancelAttachmentCopy,icon:const Icon(Icons.close,size:19)),
  ]));
  void anchorSelectedAttachment(){
    final item=selectedAttachment();if(item==null||isAttachmentLocked(item)||item['anchorMode']=='flow')return;
    final owner=rawPage,id=item['id'] as String,before=attachmentSnapshot(owner),after=copyJson(before);
    final old=after['delta'] as List,oldAt=lunaAnchorOffset(old,id);if(oldAt==null)return;
    final render=session(owner).spatialKey.currentContext?.findRenderObject();
    final rect=render is SpatialRender?render.rects[id]:null;
    var at=render is SpatialRender&&rect!=null?render.hitText(Offset(0,math.max(0.0,rect.top-2))):oldAt;
    final removed=removeAttachmentBlock(old,id);
    if(at>oldAt)at-=deltaLayoutText(old).length-deltaLayoutText(removed).length;
    after['delta']=insertAttachmentBlock(removed,id,at.clamp(0,math.max(0,deltaLayoutText(removed).length-1)).toInt());
    for(final kind in attachmentKinds){for(final entry in after[kind] as List){if(entry['id']==id){entry['anchorMode']='flow';entry.remove('spatialY');}}}
    commitAttachmentTransaction(Map<Map,Json>.identity()..[owner]=before,Map<Map,Json>.identity()..[owner]=after,id);
  }
  Map? selectedAttachment(){final id=selectedElement;if(id==null)return null;for(final kind in attachmentKinds){for(final item in rawPage[kind] as List? ?? []){if(item['id']==id)return item as Map;}}return null;}
  void resetAttachment(Map item){final before=elementState(item);hideKeyboard();item['angle']=0.0;if(item['aspect'] is num&&(item['aspect'] as num)>0){final maxW=math.max(40.0,(rawPage['paperWidth'] as num? ?? basePageWidth).toDouble()-64);item['h']=((item['w'] as num? ?? .85)*maxW/(item['aspect'] as num)).toDouble();item['stretch']=false;}rememberElementEdit(rawPage,item,before);elementRefresh.value++;changed();}

  Widget imageTile(int i,Map rawPage,{double? floatingWidth,bool preview=false}){final item=(rawPage['images'] as List)[i] as Map;return element(item,CachedAttachmentImage(data:item['data'] as String,fit:item['stretch']==true?BoxFit.fill:BoxFit.contain,renderScale:preview?math.max(1.0,padMagnification):pageRenderScale((rawPage['paperWidth'] as num? ?? basePageWidth).toDouble())),rotate:true,owner:rawPage,floatingWidth:floatingWidth,preview:preview);}
  void tableCommand(Map t,String cmd){hideKeyboard();final before=elementState(t,rows:true);final rows=t['rows'] as List;final formats=[for(var r=0;r<rows.length;r++)[for(var c=0;c<(rows[r] as List).length;c++)cellFormatting(t,r,c)]];final id=t['id'] as String;final cell=tableCells[id]??(rows.length-1,(rows.first as List).length-1);final r=cell.$1.clamp(0,rows.length-1).toInt(),c=cell.$2.clamp(0,(rows.first as List).length-1).toInt();setState((){switch(cmd){case 'row':rows.insert(r+1,List.filled((rows.first as List).length,'',growable:true));formats.insert(r+1,List.generate((rows.first as List).length,(_)=><String,dynamic>{}));break;case 'rowBefore':rows.insert(r,List.filled((rows.first as List).length,'',growable:true));formats.insert(r,List.generate((rows.first as List).length,(_)=><String,dynamic>{}));break;case 'col':for(final row in rows){(row as List).insert(c+1,'');}for(final row in formats){row.insert(c+1,{});}break;case 'colBefore':for(final row in rows){(row as List).insert(c,'');}for(final row in formats){row.insert(c,{});}break;case 'delrow':if(rows.length>1){rows.removeAt(r);formats.removeAt(r);}break;case 'delcol':if((rows.first as List).length>1){for(final row in rows){(row as List).removeAt(c);}for(final row in formats){row.removeAt(c);}}break;}t['cellStyles']=formats;tableVersions[id]=(tableVersions[id]??0)+1;tableCells.remove(id);});rememberElementEdit(rawPage,t,before,rows:true);elementRefresh.value++;changed();}
  Widget tableTile(int i,Map rawPage,{double? floatingWidth,bool preview=false}){final t=(rawPage['tables'] as List)[i] as Map;final rows=t['rows'] as List;final line=BorderSide(color:Theme.of(context).colorScheme.onSurface.withValues(alpha:.45));return element(t,GestureDetector(behavior:HitTestBehavior.opaque,onTap:()=>chooseElement(t['id'] as String),child:DecoratedBox(position:DecorationPosition.foreground,decoration:BoxDecoration(border:Border.all(color:line.color),borderRadius:BorderRadius.circular(10)),child:ClipRRect(borderRadius:BorderRadius.circular(10),child:Table(defaultVerticalAlignment:TableCellVerticalAlignment.middle,border:TableBorder(horizontalInside:line,verticalInside:line),children:[for(int r=0;r<rows.length;r++)TableRow(children:[for(int c=0;c<(rows[r] as List).length;c++)ConstrainedBox(constraints:BoxConstraints(minHeight:((t['h'] as num? ?? 140)/rows.length).clamp(35,300).toDouble()),child:GestureDetector(behavior:HitTestBehavior.opaque,onTap:(){tableCells[t['id'] as String]=(r,c);chooseElement(t['id'] as String);},child:ColoredBox(color:clipboardCellBackground(cellFormatting(t,r,c))??Colors.transparent,child:Padding(padding:const EdgeInsets.all(7),child:ConstrainedBox(constraints:BoxConstraints(minHeight:math.max(0.0,((t['h'] as num? ?? 140)/rows.length).clamp(35,300).toDouble()-14)),child:LunaTableCell(key:ValueKey('${t['id']}-${tableVersions[t['id']]??0}-$r-$c'),text:rows[r][c] as String,format:cellFormatting(t,r,c),readOnly:preview||mode!='text',onTap:(){tableCells[t['id'] as String]=(r,c);chooseElement(t['id'] as String,hide:false);},onChanged:(v,format){final before=elementState(t,rows:true);tableCells[t['id'] as String]=(r,c);rows[r][c]=v;final styles=t['cellStyles'];if(styles is List&&r<styles.length&&styles[r] is List&&c<(styles[r] as List).length){styles[r][c]=format;}rememberElementEdit(rawPage,t,before,rows:true,coalesceKey:'$r:$c');changed();}))))))])])))),rotate:false,owner:rawPage,floatingWidth:floatingWidth,preview:preview);}
  Widget element(Map item,Widget child,{required bool rotate,required Map owner,double? floatingWidth,bool preview=false})=>LayoutBuilder(builder:(ctx,box){
    final available=floatingWidth??box.maxWidth;final maxWidth=math.max(40.0,available-32);final minWidth=math.min(item.containsKey('name')?160.0:80.0,maxWidth);
    final w=((item['w'] as num? ?? .85)*maxWidth).clamp(minWidth,maxWidth).toDouble();final h=(item['h'] as num? ?? 140).toDouble();final x=((item['x'] as num? ?? .5)*math.max(0,available-w)).toDouble();final canRotate=rotate&&!item.containsKey('name');final a=canRotate?(item['angle'] as num? ?? 0).toDouble():0.0;final active=identical(owner,rawPage)&&selectedElement==item['id']&&mode=='text';final color=Theme.of(ctx).colorScheme.primary;
    if(preview){
      final content=IgnorePointer(child:SizedBox(width:w,child:Container(decoration:BoxDecoration(borderRadius:BorderRadius.circular(4),border:Border.all(color:Colors.transparent)),child:rotate?SizedBox(height:h,child:ClipRRect(borderRadius:BorderRadius.circular(10),child:child)):child)));
      return rotate?AttachmentFlowFrame(width:w,height:h+2,angle:a,alignment:(item['x'] as num? ?? .5).toDouble(),shrinkWrap:true,child:content):content;
    }
    final key=elementKeys.putIfAbsent('${identityHashCode(owner)}:${item['id']}',()=>GlobalKey());
    final gripTarget=(26.0/zoom).clamp(10.0,36.0).toDouble();
    Widget handle(String type,{Widget? surface}) {
      // A raw pointer owns this control from down to up, before the scroll
      // recognizer can win. Track in unscaled page space, including rotation.
      final g=attachmentDrag;
      RenderBox? paper(){final r=paperKeys[owner]?.currentContext?.findRenderObject();return r is RenderBox&&r.hasSize?r:null;}
      void end(Offset global,{bool cancelled=false}){
        if(g.held==null)return;g.held=null;
        final movement=dragPreview??Offset.zero;final moved=type=='move'&&(global-g.globalOrigin).distance>2;
        final target=moved&&!cancelled?dropPage(owner,global):null;
        final targetX=(g.startX+movement.dx/math.max(1.0,available-g.projectedW)).clamp(0.0,1.0).toDouble();
        dragPreview=null;dragId=null;
        if(cancelled){restoreElementState(item,g.before);}else if(moved&&target!=null){
          try{if(identical(owner,target)){item['anchorMode']='floating';item['x']=targetX;item['spatialY']=math.max(0.0,g.startSpatialY+movement.dy);rememberElementEdit(owner,item,g.before);}else{final targetPaper=paperKeys[target]?.currentContext?.findRenderObject();final local=targetPaper is RenderBox&&targetPaper.hasSize?targetPaper.globalToLocal(global):const Offset(15,15);final destinationY=math.max(0.0,local.dy-15-g.projectedH/2);restoreElementState(item,g.before);final targetWidth=targetPaper is RenderBox&&targetPaper.hasSize?targetPaper.size.width-30:available;final destinationX=((local.dx-15-g.projectedW/2)/math.max(1.0,targetWidth-g.projectedW)).clamp(0.0,1.0).toDouble();moveAttachment(owner,target,item,dropOffset(target,global),destinationX,spatialTop:destinationY);}}catch(e){restoreElementState(item,g.before);if(mounted)ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content:Text('Could not move attachment: $e')));}
        }else if(type!='move'){rememberElementEdit(owner,item,g.before);}else{restoreElementState(item,g.before);}
        if(mounted)setState((){resizing=false;liveRotation=null;});elementRefresh.value++;changed();
      }
      return RawGestureDetector(behavior:HitTestBehavior.opaque,gestures:{EagerGestureRecognizer:GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(()=>EagerGestureRecognizer(),(_){})},child:Listener(behavior:HitTestBehavior.opaque,onPointerDown:(e){if(resizing||g.held!=null)return;final p=paper();final r=key.currentContext?.findRenderObject();if(p==null||r is! RenderBox||!r.hasSize)return;hideKeyboard();blockTextFocus(owner);g.held=e.pointer;g.wasFloating=false;g.startX=(item['x'] as num? ?? .5).toDouble();g.origin=p.globalToLocal(e.position);g.globalOrigin=e.position;g.startPosition=p.globalToLocal(r.localToGlobal(Offset.zero));g.pageSize=p.size;g.center=p.globalToLocal(r.localToGlobal(r.size.center(Offset.zero)));g.startW=w;g.startH=rotate?h:math.max(h,r.size.height);g.startAngle=a;final projected=rotate?rotatedAttachmentSize(Size(w,h+2),a):Size(w,r.size.height);g.scale=math.min(1.0,available/math.max(1.0,projected.width));g.projectedW=projected.width*g.scale;g.projectedH=projected.height*g.scale;if(floatingWidth!=null){final actual=MatrixUtils.transformRect(r.getTransformTo(p),Offset.zero&r.size);g.startX=((actual.left-15)/math.max(1.0,available-g.projectedW)).clamp(0.0,1.0).toDouble();}final spatial=session(owner).spatialKey.currentContext?.findRenderObject();final actualRect=spatial is SpatialRender?spatial.rects[item['id']]:null;g.startSpatialY=actualRect?.top??math.max(0.0,g.startPosition.dy-15);if(actualRect!=null){g.startX=(actualRect.left/math.max(1.0,available-actualRect.width)).clamp(0.0,1.0).toDouble();g.projectedW=actualRect.width;g.projectedH=actualRect.height;}g.before=elementState(item);dragId=item['id'] as String;dragPreview=Offset.zero;resizing=true;if(pageScroll.hasClients)pageScroll.jumpTo(pageScroll.offset);if(horizontalScroll.hasClients)horizontalScroll.jumpTo(horizontalScroll.offset);setState((){});},onPointerMove:(e){if(g.held!=e.pointer)return;widget.vault.lastEdit=DateTime.now();final p=paper();if(p==null)return;final delta=p.globalToLocal(e.position)-p.globalToLocal(g.globalOrigin),at=g.origin+delta;
        final cs=math.cos(g.startAngle),sn=math.sin(g.startAngle);final dx=(delta.dx*cs+delta.dy*sn)/g.scale,dy=(-delta.dx*sn+delta.dy*cs)/g.scale;double nw=g.startW,nh=g.startH;var shift=Offset.zero;
        if(type=='rotate'){final u=g.origin-g.center,v=at-g.center;var angle=g.startAngle+math.atan2(v.dy,v.dx)-math.atan2(u.dy,u.dx);final snap=(angle/(math.pi/2)).round()*(math.pi/2);if((angle-snap).abs()<.045)angle=snap;item['angle']=angle;final projected=rotatedAttachmentSize(Size(g.startW,g.startH+2),angle);final factor=math.min(1.0,available/math.max(1.0,projected.width));final pw=projected.width*factor,ph=projected.height*factor;item['x']=((g.startX*math.max(0.0,available-g.projectedW)+(g.projectedW-pw)/2)/math.max(1.0,available-pw)).clamp(0.0,1.0).toDouble();item['spatialY']=math.max(0.0,g.startSpatialY+(g.projectedH-ph)/2);setState(()=>liveRotation=angle);}
        else if(type=='move'){shift=delta;}
        else{final sx=type=='left'||type=='tl'||type=='bl'?-1:type=='right'||type=='br'||type=='tr'?1:0;final sy=type=='tl'||type=='tr'||type=='top'?-1:type=='bottom'||type=='bl'||type=='br'?1:0;final minH=item.containsKey('name')?80.0:50.0;final maxH=math.max(minH,g.pageSize.height-30);
          if(sx!=0&&sy!=0){final k=((g.startW*g.startW+g.startH*g.startH+sx*dx*g.startW+sy*dy*g.startH)/(g.startW*g.startW+g.startH*g.startH)).clamp(math.min(1.0,math.max(minWidth/g.startW,minH/g.startH)),math.max(1.0,math.min(maxWidth/g.startW,maxH/g.startH))).toDouble();nw=g.startW*k;nh=g.startH*k;}
          else{if(sx!=0)nw=(g.startW+sx*dx).clamp(minWidth,maxWidth).toDouble();if(sy!=0)nh=(g.startH+sy*dy).clamp(minH,maxH).toDouble();if(item.containsKey('data')&&!item.containsKey('name'))item['stretch']=true;}
          item['w']=nw/maxWidth;item['h']=nh;final lx=sx<0?g.startW-nw:0.0,ly=sy<0?g.startH-nh:0.0;shift=Offset(lx*cs-ly*sn,lx*sn+ly*cs);
        }
        if(type=='move'){dragPreview=delta;item['x']=(g.startX+delta.dx/math.max(1.0,available-g.projectedW)).clamp(0.0,1.0).toDouble();item['spatialY']=math.max(0.0,g.startSpatialY+delta.dy);}else if(type!='rotate'){
          final oldLeft=g.startX*math.max(0.0,available-g.startW);
          item['x']=((oldLeft+shift.dx)/math.max(1.0,available-nw)).clamp(0.0,1.0).toDouble();item['spatialY']=math.max(0.0,g.startSpatialY+shift.dy);
        }
        geometryRevision(item['id'] as String).value++;
      },onPointerUp:(e){if(g.held==e.pointer)end(e.position);},onPointerCancel:(e){if(g.held==e.pointer)end(e.position,cancelled:true);},child:surface??SizedBox(width:gripTarget,height:gripTarget,child:CustomPaint(painter:MinimalAttachmentGrip(type,color,gripTarget)))));
    }
    Widget borderMove()=>handle('move',surface:const SizedBox.expand());
    final controls=Stack(clipBehavior:Clip.none,children:[Container(decoration:BoxDecoration(borderRadius:BorderRadius.circular(4),border:Border.all(color:active?color:Colors.transparent)),child:rotate?SizedBox(height:h,child:ClipRRect(borderRadius:BorderRadius.circular(10),child:IgnorePointer(ignoring:isAttachmentLocked(item),child:child))):IgnorePointer(ignoring:isAttachmentLocked(item),child:child)),if(active&&!isAttachmentLocked(item))...[
      if(rotate&&!item.containsKey('name')) Positioned.fill(child:borderMove()) else ...[
        Positioned(left:0,right:0,top:0,height:gripTarget/3,child:borderMove()),
        Positioned(left:0,right:0,bottom:0,height:gripTarget/3,child:borderMove()),
        Positioned(left:0,top:0,bottom:0,width:gripTarget/3,child:borderMove()),
        Positioned(right:0,top:0,bottom:0,width:gripTarget/3,child:borderMove()),
      ],
      Positioned(left:0,top:0,child:handle('tl')),Positioned(right:0,top:0,child:handle('tr')),
      Positioned(left:0,bottom:0,child:handle('bl')),Positioned(right:0,bottom:0,child:handle('br')),
      Positioned(left:0,top:0,bottom:0,child:Center(child:handle('left'))),Positioned(right:0,top:0,bottom:0,child:Center(child:handle('right'))),
      Positioned(left:math.max(0.0,(w-gripTarget)/2),top:0,child:handle('top')),Positioned(left:math.max(0.0,(w-gripTarget)/2),bottom:0,child:handle('bottom')),
    ]]);
    final tableOnly=item['rows'] is List && item['textBox']!=true;
    final tableMenu=Pill(radius:24,padding:const EdgeInsets.all(2),child:SizedBox(width:34,height:34,child:LunaMenuButton<String>(padding:const EdgeInsets.all(4),iconSize:17,tooltip:'Table options',onSelected:(cmd){if(cmd=='movePage'){unawaited(chooseAttachmentPage(owner,item));}else if(cmd=='duplicate'){duplicateAttachment(owner,item);}else if(cmd=='delete'){deleteElement(item,owner);}else{tableCommand(item,cmd);}},itemBuilder:(_)=>[
      PopupMenuItem(value:'movePage',enabled:pages.length>1,child:const Text('Move to page')),
      const PopupMenuItem(value:'duplicate',child:Text('Duplicate table')),
      const PopupMenuDivider(),
      const PopupMenuItem(value:'rowBefore',child:Text('Insert row above')),
      const PopupMenuItem(value:'row',child:Text('Insert row below')),
      const PopupMenuItem(value:'colBefore',child:Text('Insert column left')),
      const PopupMenuItem(value:'col',child:Text('Insert column right')),
      const PopupMenuItem(value:'delrow',child:Text('Remove selected row')),
      const PopupMenuItem(value:'delcol',child:Text('Remove selected column')),
      const PopupMenuDivider(),
      const PopupMenuItem(value:'delete',child:Text('Delete table')),
    ])));
    final object=GestureDetector(onSecondaryTapUp:desktop?(d)=>unawaited(attachmentContext(item,owner,d.globalPosition)):null,onLongPress:()=>offerAttachmentUnlock(item),child:Listener(key:key,onPointerDown:(e){if(e.kind==ui.PointerDeviceKind.mouse&&(e.buttons&kPrimaryButton)==0)return;if(isAttachmentLocked(item)){chooseElement(item['id'] as String);return;}attachmentPointer=e.pointer;final i=pages.indexOf(owner);if(i>=0&&index!=i)switchPage(i,reveal:false);chooseElement(item['id'] as String,hide:rotate);},child:SizedBox(width:w,child:controls)));
    final rotationZoom=zoom*basePageWidth/(owner['paperWidth'] as num? ?? basePageWidth).toDouble()*math.min(1.0,available/math.max(1.0,rotatedAttachmentSize(Size(w,h+2),a).width));
    final tableObject=tableOnly?LunaExternalMenuPortal(active:active&&!pinching&&!isAttachmentLocked(item),menu:tableMenu,child:object):object;
    final rotationObject=canRotate?LunaRotationPortal(active:active&&!pinching&&!isAttachmentLocked(item),zoom:rotationZoom,color:color,angle:liveRotation,grip:handle('rotate',surface:RotationGripSurface(color:color,zoom:rotationZoom,angle:liveRotation)),child:tableObject):tableObject;
    final frame=rotate?AttachmentFlowFrame(width:w,height:h+2,angle:a,alignment:(item['x'] as num? ?? .5).toDouble(),shrinkWrap:floatingWidth!=null,child:rotationObject):floatingWidth!=null?object:Padding(padding:EdgeInsets.only(left:x),child:Align(alignment:Alignment.centerLeft,child:object));
    return floatingWidth!=null?frame:Padding(padding:EdgeInsets.only(top:(item['y'] as num? ?? 0).toDouble().clamp(0.0,1800.0).toDouble()),child:frame);
  });

}
const elementGeometryKeys=['freeX','freeY','w','h','x','y','spatialY','anchorMode','angle','stretch','aspect','locked'];
Json elementState(Map item,{bool rows=false})=>{for(final key in [...elementGeometryKeys,if(rows)...['rows','cellStyles']])if(item.containsKey(key))key:copyJsonValue(item[key])};
void restoreElementState(Map item,Json state,{bool rows=false}){for(final key in [...elementGeometryKeys,if(rows)...['rows','cellStyles']]){if(state.containsKey(key)){item[key]=copyJsonValue(state[key]);}else{item.remove(key);}}}
Rect? attachmentVisualBounds(Map item,double pageWidth){if(item['freeX'] is! num||item['freeY'] is! num)return null;final w=((item['w'] as num? ?? .85)*math.max(40.0,pageWidth-64)).toDouble(),h=(item['h'] as num? ?? 140).toDouble();final a=item.containsKey('data')&&!item.containsKey('name')?(item['angle'] as num? ?? 0).toDouble():0.0;final center=Offset((item['freeX'] as num).toDouble()+16+w/2,(item['freeY'] as num).toDouble()+56+h/2);return Rect.fromCenter(center:center,width:w*math.cos(a).abs()+h*math.sin(a).abs(),height:w*math.sin(a).abs()+h*math.cos(a).abs());}
bool fitAttachmentToPaper(Map item,Size paper){final bounds=attachmentVisualBounds(item,paper.width);if(bounds==null)return true;if(bounds.width>paper.width||bounds.height>paper.height)return false;final dx=bounds.left<0?-bounds.left:bounds.right>paper.width?paper.width-bounds.right:0.0;final dy=bounds.top<0?-bounds.top:bounds.bottom>paper.height?paper.height-bounds.bottom:0.0;item['freeX']=(item['freeX'] as num).toDouble()+dx;item['freeY']=(item['freeY'] as num).toDouble()+dy;return true;}
double overlapArea(Rect? a,Rect b){if(a==null||!a.overlaps(b))return 0;final i=a.intersect(b);return i.width*i.height;}
bool newAttachmentOverlap(Map page,Map item,Json previous,double width){final current=attachmentVisualBounds(item,width);if(current==null)return false;final old=attachmentVisualBounds(previous,width);for(final entry in floatingItems(page)){final other=entry.$3;if(other['id']==item['id'])continue;final bounds=attachmentVisualBounds(other,width);if(bounds!=null&&overlapArea(current,bounds)>overlapArea(old,bounds)+1)return true;}return false;}
List<ClipboardPart> parseClipboardPayload(Map<String,String?> data)=>parseClipboardTables(data['html'],data['text'],explicit:data['explicit']=='1');
class AttachmentDrag {Json before={};double startX=.5,startSpatialY=0,scale=1,projectedW=0,projectedH=0;int? held;Offset origin=Offset.zero,globalOrigin=Offset.zero,startPosition=Offset.zero,center=Offset.zero;double startW=0,startH=0,startAngle=0;Size pageSize=Size.zero;bool wasFloating=false;}
Set<String> attachmentAnchorIds(Map page){final ids=<String>{};for(final op in page['delta'] as List? ?? []){final ins=op['insert'];if(ins is Map&&ins['custom'] is String){try{final id=(jsonDecode(ins['custom'] as String) as Map)['luna-element'];if(id is String)ids.add(id);}catch(_){}}}return ids;}
Json pruneInactiveAttachments(Json note,Map<Map,Set<String>> removed){final pages=note['pages'];if(pages is! List)return note;final sources=note['pdfSources'];final kept={for(final p in pages)if(PdfSourceRef.parse(p['pdfBackground'])!=null)PdfSourceRef.parse(p['pdfBackground'])!.id};if(removed.isEmpty&&(sources is! Map||sources.keys.every(kept.contains)))return note;return {...note,if(sources is Map)'pdfSources':{for(final e in sources.entries)if(kept.contains(e.key))e.key:e.value},'pages':[for(final raw in pages)if(raw['inlineVersion']==1&&removed.containsKey(raw))prunePageAttachments(raw as Map,removed[raw]!)else raw]};}
Json prunePageAttachments(Map page,Set<String> removed){final ids=attachmentAnchorIds(page);return {...Map<String,dynamic>.from(page),for(final kind in ['images','tables','audio'])kind:[for(final item in page[kind] as List? ?? [])if(!removed.contains(item['id'])||ids.contains(item['id']))item]};}
List<(String,int,Map)> floatingItems(Map page){final ids=attachmentAnchorIds(page);return [for(final kind in ['images','tables','audio'])for(var i=0;i<(page[kind] as List? ?? []).length;i++)if((page[kind] as List)[i]['freeX'] is num&&ids.contains((page[kind] as List)[i]['id']))(kind,i,(page[kind] as List)[i] as Map)];}
class CachedAttachmentImage extends StatefulWidget{const CachedAttachmentImage({super.key,required this.data,required this.fit,this.renderScale});final String data;final BoxFit fit;final double? renderScale;@override State<CachedAttachmentImage> createState()=>_CachedAttachmentImageState();}
class _AttachmentImagePool{static final _providers=Map<String,MemoryImage>.identity();static final _pending=Map<String,Future<MemoryImage>>.identity();static int bytes=0;static int _generation=0;static void clear(){_generation++;_providers.clear();bytes=0;}static Future<MemoryImage> get(String data){final hit=_providers.remove(data);if(hit!=null){_providers[data]=hit;return Future.value(hit);}final generation=_generation;return _pending.putIfAbsent(data,()async{try{final decoded=await compute(base64Decode,data);final p=MemoryImage(decoded);if(generation==_generation&&decoded.length<=16*1024*1024){while(_providers.isNotEmpty&&bytes+decoded.length>16*1024*1024){bytes-=_providers.remove(_providers.keys.first)!.bytes.length;} _providers[data]=p;bytes+=decoded.length;}return p;}finally{_pending.remove(data);}});}}
class _CachedAttachmentImageState extends State<CachedAttachmentImage>{late Future<MemoryImage> pending;@override void initState(){super.initState();pending=_AttachmentImagePool.get(widget.data);}@override void didUpdateWidget(covariant CachedAttachmentImage oldWidget){super.didUpdateWidget(oldWidget);if(oldWidget.data!=widget.data)pending=_AttachmentImagePool.get(widget.data);}@override Widget build(BuildContext context)=>RepaintBoundary(child:FutureBuilder<MemoryImage>(future:pending,builder:(_,s){if(s.hasData)return LayoutBuilder(builder:(context,box){final scale=widget.renderScale;ImageProvider image=s.data!;if(scale!=null&&box.maxWidth.isFinite){final pixels=box.maxWidth*scale*MediaQuery.devicePixelRatioOf(context);final target=pixels<=256?256:pixels<=512?512:pixels<=1024?1024:2048;image=ResizeImage.resizeIfNeeded(target,null,image);}return Image(image:image,width:double.infinity,height:double.infinity,fit:widget.fit,gaplessPlayback:true,filterQuality:scale!=null&&scale<.7?FilterQuality.low:FilterQuality.medium,errorBuilder:(_,__,___)=>const Center(child:Text('Image could not be displayed')));});if(s.hasError)return const Center(child:Text('Image could not be displayed'));return const SizedBox.expand();}));}

class ExpandedTapArea extends StatelessWidget{const ExpandedTapArea({super.key,required this.onTap});final VoidCallback onTap;@override Widget build(BuildContext context)=>GestureDetector(behavior:HitTestBehavior.opaque,onTap:onTap,child:const SizedBox(height:250,width:double.infinity));}
/// Interpolate without dropping any actual recorded samples from storage.
Path smoothInkPath(List<Offset> pts,double amount){final path=Path();if(pts.isEmpty)return path;path.moveTo(pts.first.dx,pts.first.dy);if(amount<=0){for(final p in pts.skip(1)){path.lineTo(p.dx,p.dy);}return path;}for(var i=1;i<pts.length-1;i++){final p=pts[i];final before=Offset.lerp(p,pts[i-1],amount*.5)!;final after=Offset.lerp(p,pts[i+1],amount*.5)!;path.lineTo(before.dx,before.dy);path.quadraticBezierTo(p.dx,p.dy,after.dx,after.dy);}if(pts.length>1)path.lineTo(pts.last.dx,pts.last.dy);return path;}
class _InkPicture { _InkPicture(this.picture,this.width,this.dark,this.tier,this.dpr,this.samples,this.sourceSamples);final ui.Picture picture;final double width,dpr;final bool dark;final int tier,samples,sourceSamples;
  bool matches(double w,bool isDark,double ratio)=>width==w&&dark==isDark&&dpr==ratio;
}
bool isHighlighterStroke(dynamic s)=>s is Map&&(s['highlight']==true||s['tool']=='highlighter');

/// Behind editable text and all ordinary strokes. Draw all same-color,
/// same-width highlighter paths in ONE drawPath pass, so overlapping swipes
/// never accumulate alpha. All saved ink remains vector and editable.
class HighlighterInkPainter extends CustomPainter {
  HighlighterInkPainter(this.strokes,{required this.dark,this.scale=1,this.dpr=1,this.region});
  final List strokes;final bool dark;final double scale,dpr;final Rect? region;
  static final _paths=RetainedInkPathCache();
  static void clearPaths()=>_paths.clear();
  @override void paint(Canvas canvas,Size size){
    final grouped=<(int,double,int),Path>{};
    final clip=canvas.getLocalClipBounds();final visible=region==null?clip:clip.intersect(region!);
    for(final raw in strokes){
      if(!isHighlighterStroke(raw))continue;
      final s=raw as Map;
      if((s['points'] as List? ?? const []).isEmpty)continue;
      final b=InkPainter.strokeBounds(s);
      final base=(s['width'] as num).toDouble()*(s['nativeCalibrated']==true?1.25:1.0);
      if(!visible.overlaps(Rect.fromLTRB(b.left*size.width,b.top,b.right*size.width,b.bottom).inflate(base+2)))continue;
      final renderer=_StrokeRenderer(s,dark,size.width);
      final opacity=(s['opacity'] as num? ?? 1).toDouble().clamp(0,1).toDouble();
      final key=(renderer.color.toARGB32()&0x00ffffff,renderer.base,(opacity*1000).round());
      final path=grouped.putIfAbsent(key,()=>Path());
      final tier=RenderLod.tier(scale);
      final retained=_paths.obtain((s,size.width,renderer.smoothing,tier,dpr),renderer.points.length,(){
        if(renderer.points.length==1){final p=renderer.pos(0);return Path()..moveTo(p.dx-.001,p.dy)..lineTo(p.dx+.001,p.dy);}
        final pts=[for(int i=0;i<renderer.points.length;i++)renderer.pos(i)];
        final indices=RenderLod.samples(pts,const [],renderer.base,tier,dpr);
        return smoothInkPath([for(final i in indices)pts[i]],renderer.smoothing);
      });
      path.addPath(retained,Offset.zero);
    }
    for(final entry in grouped.entries){
      final (rgb,thickness,milli)=entry.key;
      canvas.drawPath(entry.value,Paint()..color=Color(0xff000000|rgb).withValues(alpha:.35*milli/1000)
        ..style=PaintingStyle.stroke..strokeWidth=thickness
        ..strokeCap=StrokeCap.square..strokeJoin=StrokeJoin.round
        ..blendMode=(dark?BlendMode.screen:BlendMode.multiply));
    }
  }
  @override bool shouldRepaint(covariant HighlighterInkPainter old){
    if(region!=old.region||dark!=old.dark||RenderLod.tier(scale)!=RenderLod.tier(old.scale)||dpr!=old.dpr||strokes.length!=old.strokes.length)return true;
    for(var i=0;i<strokes.length;i++){if(!identical(strokes[i],old.strokes[i]))return true;}
    return false;
  }
}

class InkPainter extends CustomPainter {
  InkPainter(this.strokes,{required this.dark,this.scale=1,this.dpr=1,Listenable? repaint}):generation=_generation,super(repaint:repaint);
  final List strokes;final bool dark;final int generation;final double scale,dpr;
  static int _generation=0;
  static void invalidate(List strokes){explicitInvalidations+=strokes.length;_generation++;HighlighterInkPainter.clearPaths();for(final s in strokes){for(var tier=0;tier<4;tier++){_removePicture((s as Object,tier))?.picture.dispose();}_bounds.remove(s);if(s is Map)_preparedDigests[s]=null;}}
  static final _cache=<(Object,int),_InkPicture>{};
  // Charge recorded geometry, not the original point array once per tier.
  // Prefer dropping redundant, coarser variants to losing the only picture
  // of a stroke. A bounded four-tier probe keeps eviction out of full scans.
  static final _redundant=<(Object,int)>{};
  static const _sampleBudget=120000, _pictureBudget=2048;
  static int _cachedSamples=0,_cachedSourceSamples=0;
  static final _sourceCharges=Map<Object,(int,int)>.identity();
  static void _refreshRedundant(Object stroke){
    _InkPicture? finest;
    for(var tier=0;tier<4;tier++){
      final key=(stroke,tier),entry=_cache[key];
      if(entry==null){_redundant.remove(key);continue;}
      if(finest!=null&&entry.matches(finest.width,finest.dark,finest.dpr)){
        _redundant.add(key);
      }else{_redundant.remove(key);finest=entry;}
    }
  }
  static _InkPicture? _removePicture((Object,int) key){
    final entry=_cache.remove(key);
    if(entry!=null){
      _cachedSamples-=entry.samples;
      final charge=_sourceCharges[key.$1]!;
      if(charge.$1==1){_sourceCharges.remove(key.$1);_cachedSourceSamples-=charge.$2;}
      else{_sourceCharges[key.$1]=(charge.$1-1,charge.$2);}
      _refreshRedundant(key.$1);
    }
    return entry;
  }
  static void _retainPicture((Object,int) key,_InkPicture entry){
    if(entry.samples>_sampleBudget||entry.sourceSamples>_sampleBudget){entry.picture.dispose();return;}
    final charge=_sourceCharges[key.$1];
    if(charge==null){_sourceCharges[key.$1]=(1,entry.sourceSamples);_cachedSourceSamples+=entry.sourceSamples;}
    else{_sourceCharges[key.$1]=(charge.$1+1,charge.$2);}
    _cache[key]=entry;_cachedSamples+=entry.samples;_refreshRedundant(key.$1);
    while(_cache.length>_pictureBudget||_cachedSamples>_sampleBudget||_cachedSourceSamples>_sampleBudget){
      final victim=_redundant.isNotEmpty?_redundant.first:_cache.keys.first;
      if(_redundant.contains(victim))SettledTiles.strokeRedundantEvictions++;
      _removePicture(victim)!.picture.dispose();SettledTiles.strokeEvictions++;
    }
  }
  static void _touchPicture((Object,int) key,_InkPicture entry){
    _cache.remove(key);_cache[key]=entry;
    if(_redundant.remove(key))_redundant.add(key);
  }
  static final _bounds=Map<Object,Rect>.identity();
  static Expando<String> _preparedDigests=Expando<String>('prepared ink digest');
  static String strokeDigest(Map stroke)=>_preparedDigests[stroke]??=tileDigest(stroke);
  static Future<String> prepareStrokeDigest(Map stroke) async {
    final cached=_preparedDigests[stroke];
    if(cached!=null)return cached;
    final generation=_generation;
    final digest=await compute(tileDigest,stroke);
    if(generation==_generation)_preparedDigests[stroke]=digest;
    return digest;
  }
  static void seedPreparedBounds(Json note,List entries){
    final pages=note['pages'] as List;
    for(final item in entries){
      final row=item as List, page=pages[row[0] as int] as Map;
      final stroke=(page['ink'] as List)[row[1] as int] as Map;
      _bounds[stroke]=Rect.fromLTRB((row[2] as num).toDouble(),(row[3] as num).toDouble(),(row[4] as num).toDouble(),(row[5] as num).toDouble());
      _preparedDigests[stroke]=row[6] as String;
    }
    while(_bounds.length>8192){_bounds.remove(_bounds.keys.first);}
  }
  static int identityMisses=0,tierMisses=0,variantMisses=0,explicitInvalidations=0;
  static String get cacheMissReport=>'Stroke picture misses: new identity $identityMisses · tier $tierMisses · width/theme/DPR $variantMisses · invalidations $explicitInvalidations';
  static void resetMissMetrics(){identityMisses=tierMisses=variantMisses=explicitInvalidations=0;}
  static void clearCache(){HighlighterInkPainter.clearPaths();for(final entry in _cache.values){entry.picture.dispose();}_cache.clear();_redundant.clear();_sourceCharges.clear();_cachedSamples=_cachedSourceSamples=0;_bounds.clear();_preparedDigests=Expando<String>('prepared ink digest');}
  // Bounds are stored in normalized-x/page-y coordinates and calculated once
  // per immutable stroke. At high zoom, preserve full vector detail but avoid
  // painting strokes that are far outside the visible clipped region.
  static Rect strokeBounds(Map stroke){final saved=_bounds[stroke];if(saved!=null)return saved;
    final bounds=measureStrokeBounds(stroke);_bounds[stroke]=bounds;
    if(_bounds.length>8192)_bounds.remove(_bounds.keys.first);return bounds;
  }
  static Rect measureStrokeBounds(Map stroke){
    var left=double.infinity,top=double.infinity,right=double.negativeInfinity,bottom=double.negativeInfinity;
    for(final value in stroke['points'] as List? ?? const []){
      if(value is! List||value.length<2||value[0] is! num||value[1] is! num)continue;
      final x=(value[0] as num).toDouble(),y=(value[1] as num).toDouble();
      if(!x.isFinite||!y.isFinite)continue;
      left=math.min(left,x);right=math.max(right,x);top=math.min(top,y);bottom=math.max(bottom,y);
    }
    return left.isFinite?Rect.fromLTRB(left,top,right,bottom):Rect.zero;
  }
  @visibleForTesting static int get cachedSamples=>_cachedSamples;
  @visibleForTesting static int get cachedSourceSamples=>_cachedSourceSamples;
  @override void paint(Canvas canvas,Size size)=>paintStrokes(canvas,size);
  // Alternate tiers are display-only. Callers that record a tile fallback
  // propagate the result so it cannot supply a final texture or disk entry.
  bool paintStrokes(Canvas canvas,Size size,{bool zoomPreview=false}){
    var exact=true;
    final visible=canvas.getLocalClipBounds();
    for(final stroke in strokes){
      if(stroke is! Map||isHighlighterStroke(stroke))continue;
      final b=strokeBounds(stroke);
      if((stroke['points'] as List? ?? const []).isEmpty)continue;
      final pad=math.max(6.0,((stroke['width'] as num? ?? 2).toDouble())*2);
      if(!visible.overlaps(Rect.fromLTRB(b.left*size.width,b.top,b.right*size.width,b.bottom).inflate(pad)))continue;
      final tier=stroke['tool']=='pencil'?0:RenderLod.tier(scale);
      var cacheKey=(stroke as Object,tier);
      var cached=_cache[cacheKey];
      final variantMismatch=cached!=null&&!cached.matches(size.width,dark,dpr);
      if(cached!=null&&!cached.matches(size.width,dark,dpr)){
        _removePicture(cacheKey)!.picture.dispose();cached=null;
      }
      if(cached==null&&zoomPreview&&stroke['tool']!='pencil'){
        // At most three probes. A finer picture preserves the pressure and
        // geometry of the source; never magnify a coarser substitute.
        for(var other=0;other<tier;other++){
          final key=(stroke as Object,other),candidate=_cache[key];
          if(candidate==null||!candidate.matches(size.width,dark,dpr))continue;
          cacheKey=key;cached=candidate;
          exact=false;SettledTiles.strokePreviewHits++;break;
        }
      }
      if(cached==null){
        if(variantMismatch){variantMisses++;}else if(_sourceCharges.containsKey(stroke)){tierMisses++;}else{identityMisses++;}
        SettledTiles.strokeRecordings++;final recorder=ui.PictureRecorder();
        final bounds=Rect.fromLTRB(b.left*size.width,b.top,b.right*size.width,b.bottom).inflate(pad);
        final retained=paintRetainedStroke(Canvas(recorder,bounds),stroke,dark,size.width,tier:tier,dpr:dpr,countLod:true);
        cached=_InkPicture(recorder.endRecording(),size.width,dark,tier,dpr,retained,(stroke['points'] as List).length);
        SettledTiles.strokeRecordedSamples+=retained;
        canvas.drawPicture(cached.picture);
        _retainPicture(cacheKey,cached);
      }else{
        SettledTiles.strokeHits++;
        canvas.drawPicture(cached.picture);
        _touchPicture(cacheKey,cached);
      }
    }
    return exact;
  }
  @override bool shouldRepaint(covariant InkPainter old){if(dark!=old.dark||generation!=old.generation||RenderLod.tier(scale)!=RenderLod.tier(old.scale)||dpr!=old.dpr||strokes.length!=old.strokes.length)return true;if(identical(strokes,old.strokes))return false;for(var i=0;i<strokes.length;i++){if(!identical(strokes[i],old.strokes[i]))return true;}return false;}
}
/// An append does not invalidate unrelated tiles at other zoom levels.
/// Non-prefix edits, page geometry changes and style changes get a new scene.
class InkHierarchyScene {
  Object _scene=Object();
  List<dynamic> _strokes=const [];
  Size _size=Size.zero;bool? _dark;double? _dpr;int _generation=-1;
  Object update(List<dynamic> strokes,Size size,bool dark,double dpr){
    final compatible=_size==size&&_dark==dark&&_dpr==dpr&&_generation==InkPainter._generation;
    final prefix=compatible&&SettledTiles.isPrefix(_strokes,strokes,identical);
    if(!compatible){_scene=Object();}
    else if(prefix&&strokes.length>_strokes.length){
      for(final raw in strokes.skip(_strokes.length)){
        if(raw is! Map||isHighlighterStroke(raw)||(raw['points'] as List? ?? const []).isEmpty)continue;
        final b=InkPainter.strokeBounds(raw),pad=math.max(6.0,(raw['width'] as num? ?? 2).toDouble()*2)+32;
        final region=Rect.fromLTRB(b.left*size.width,b.top,b.right*size.width,b.bottom).inflate(pad);
        SettledTiles.appendPreviewRegion(_scene,region,(canvas)=>InkPainter([raw],dark:dark,scale:1,dpr:dpr).paint(canvas,size));
      }
    }
    else if(!prefix){
      final before=Set<Object>.identity()..addAll(_strokes.whereType<Object>());
      final after=Set<Object>.identity()..addAll(strokes.whereType<Object>());
      final commonBefore=_strokes.where(after.contains).toList(),commonAfter=strokes.where(before.contains).toList();
      if(!SettledTiles.isPrefix(commonBefore,commonAfter,identical)||commonBefore.length!=commonAfter.length)_scene=Object();
      for(final raw in [...before.difference(after),...after.difference(before)]){
        if(raw is! Map||isHighlighterStroke(raw)||(raw['points'] as List? ?? const []).isEmpty)continue;
        final b=InkPainter.strokeBounds(raw),pad=math.max(6.0,(raw['width'] as num? ?? 2).toDouble()*2)+32;
        SettledTiles.invalidatePreviewRegion(_scene,Rect.fromLTRB(b.left*size.width,b.top,b.right*size.width,b.bottom).inflate(pad));
      }
    }
    if(!prefix||_strokes.length!=strokes.length)_strokes=List<dynamic>.of(strokes);
    _size=size;_dark=dark;_dpr=dpr;_generation=InkPainter._generation;return _scene;
  }
}
/// Keep the canonical vector renderer, and retain screen-resolution pixels
/// in independently invalidated tiles for dense pages.
class _PageInkView extends InheritedWidget {
  const _PageInkView({required this.region,required this.scale,required this.pinching,required super.child});
  final bool pinching;
  final Rect region;
  final double scale;
  @override bool updateShouldNotify(_PageInkView old)=>region!=old.region||scale!=old.scale||pinching!=old.pinching;
}
class CompletedInkLayer extends StatefulWidget {
  const CompletedInkLayer({super.key,required this.strokes,required this.dark,required this.scale,this.isBusy,this.fixedScale=false,this.immutableStrokes=false,this.region,this.sharedPreviewScene,this.viewportKey});
  final GlobalKey? viewportKey;
  final List<dynamic> strokes;final bool dark,fixedScale,immutableStrokes;final double scale;final bool Function()? isBusy;final Rect? region;final Object? sharedPreviewScene;
  @override State<CompletedInkLayer> createState()=>_CompletedInkLayerState();
}
class _CompletedInkLayerState extends State<CompletedInkLayer> {
  List<dynamic> _previous=const [];
  List<dynamic>? _previousSource;
  Size _previousSize=Size.zero;
  double _previousTile=0;
  int _previousGeneration=-1;
  final _zoomLatch=TileZoomLatch();
  final _hierarchy=InkHierarchyScene();
  Timer? _zoomTimer;
  double? _lastActual,_detailScale;
  @override void dispose(){_zoomTimer?.cancel();super.dispose();}
  void _settleZoom(){
    _zoomTimer=null;
    if(!mounted||widget.fixedScale)return;
    if(SettledTiles.interacting||_busy()){
      _zoomTimer=Timer(const Duration(milliseconds:200),_settleZoom);return;
    }
    final actual=_lastActual!;
    final before=_zoomLatch.update(actual,settle:false);
    final after=_zoomLatch.update(actual,settle:true);
    final detailChanged=RenderLod.tier(actual)!=RenderLod.tier(_detailScale!);
    if(detailChanged){_detailScale=actual;SettledTiles.noteDetailTransitions++;}
    if(before!=after||detailChanged)setState((){});
  }
  double _cacheScale(double actual,double dpr,Rect view){
    if(widget.fixedScale){
      _zoomTimer?.cancel();_zoomTimer=null;_lastActual=null;_detailScale=actual;return actual;
    }
    _detailScale??=actual;
    if(_lastActual!=actual){
      _lastActual=actual;
      _zoomTimer??=Timer(const Duration(milliseconds:200),_settleZoom);
    }
    final held=_zoomLatch.update(actual,settle:false);
    if(actual>=held*.60||!view.isFinite||view.isEmpty)return held;
    final span=SettledTiles.settledSpan(held*dpr);
    if(SettledTiles.settledSpan(actual*dpr)==span)return held;
    final cols=(view.right/span).ceil()-(view.left/span).floor();
    final rows=(view.bottom/span).ceil()-(view.top/span).floor();
    // Coarsen a large exposed window directly to the current scale. A small
    // window can keep its mounted grid through repeated threshold crossings.
    return _zoomLatch.navigate(actual,hold:cols*rows<=64);
  }
  Object? _windowKey;
  Widget? _window;
  bool _busy()=>widget.isBusy?.call()==true;
  final _grids=<double,Map<(int,int),List<dynamic>>>{};

  @override Widget build(BuildContext context)=>LayoutBuilder(builder:(context,box){
    final camera=widget.region==null?context.dependOnInheritedWidgetOfExactType<_PageInkView>():null;
    final strokes=widget.strokes,dark=widget.dark;
    final dpr=MediaQuery.devicePixelRatioOf(context);
    final size=Size(box.maxWidth,box.maxHeight);
    final page=Offset.zero&size;
    final view=(widget.region??camera?.region??page).intersect(page);
    final scale=_cacheScale(camera?.scale??widget.scale,dpr,view),detail=_detailScale!;
    Widget whole()=>RepaintBoundary(child:CustomPaint(isComplex:true,painter:InkPainter(strokes,dark:dark,scale:detail,dpr:dpr)));
    if(!size.width.isFinite||!size.height.isFinite||size.isEmpty||(widget.region==null&&strokes.length<12&&!strokes.any((s)=>s is Map&&((s['points'] as List? ?? const []).length>=256||(s['tool']=='pencil'&&(s['points'] as List? ?? const []).length>=48))))){_previous=const [];_previousSource=null;_previousSize=Size.zero;_previousTile=0;_previousGeneration=-1;_grids.clear();_window=null;_windowKey=null;return whole();}
    // Only occupied regions receive paint nodes. Each keeps its own cached
    // pixels, with the identical vector renderer as a fallback on edits.
    final tile=SettledTiles.settledSpan(scale*dpr);
    final sameGeometry=_previousSize==size&&_previousGeneration==InkPainter._generation;
    final unchanged=widget.immutableStrokes&&identical(_previousSource,strokes)&&_previous.length==strokes.length;
    final append=sameGeometry&&(unchanged||SettledTiles.isPrefix(_previous,strokes,identical));
    final sameContent=append&&_previous.length==strokes.length;
    final previewScene=widget.sharedPreviewScene??_hierarchy.update(strokes,size,dark,dpr);
    if(!append){_grids.clear();}
    Map<(int,int),List<dynamic>> extend(double span,Map<(int,int),List<dynamic>> previous,Iterable<dynamic> added){
      final columns=(size.width/span).ceil(),rows=(size.height/span).ceil();
      final bins=Map<(int,int),List<dynamic>>.of(previous),copied=<(int,int)>{};
      for(final raw in added){
        if(raw is! Map||isHighlighterStroke(raw)||(raw['points'] as List? ?? const []).isEmpty)continue;
        final b=InkPainter.strokeBounds(raw),pad=math.max(6.0,(raw['width'] as num? ?? 2).toDouble()*2)+32;
        final r=Rect.fromLTRB(b.left*size.width,b.top,b.right*size.width,b.bottom).inflate(pad);
        if(!r.overlaps(Offset.zero&size))continue;
        final left=(r.left/span).floor().clamp(0,columns-1).toInt(),right=(r.right/span).floor().clamp(0,columns-1).toInt();
        final top=(r.top/span).floor().clamp(0,rows-1).toInt(),bottom=(r.bottom/span).floor().clamp(0,rows-1).toInt();
        for(var y=top;y<=bottom;y++)for(var x=left;x<=right;x++){
          final key=(x,y);if(copied.add(key)&&bins.containsKey(key))bins[key]=List<dynamic>.of(bins[key]!);
          bins.putIfAbsent(key,()=>[]).add(raw);
        }
      }
      return bins;
    }
    if(append&&strokes.length>_previous.length){for(final span in _grids.keys.toList()){_grids[span]=extend(span,_grids[span]!,strokes.skip(_previous.length));}}
    final bins=_grids.remove(tile)??extend(tile,const <(int,int),List<dynamic>>{},strokes);
    _grids[tile]=bins;while(_grids.length>4){_grids.remove(_grids.keys.first);}
    if(_previousTile>0&&_previousTile!=tile)SettledTiles.noteGridTransitions++;
    if(!sameContent||_previousTile!=tile)SettledTiles.recordScene('Notes page',strokes.length,strokes.fold<int>(0,(n,s)=>n+(s is Map?(s['points'] as List? ?? const []).length:0)),bins.length);
    if(!sameContent)_previous=List<dynamic>.of(strokes);_previousSource=widget.immutableStrokes?strokes:null;_previousSize=size;_previousTile=tile;_previousGeneration=InkPainter._generation;

    // A tile's visibility changes only at cell boundaries. The Writing Pad
    // keeps its existing precision window and smaller prefetch margin.
    final visible=view.isEmpty?Rect.zero:Rect.fromLTRB((view.left/tile).floor()*tile,
        (view.top/tile).floor()*tile,(view.right/tile).ceil()*tile,(view.bottom/tile).ceil()*tile);
    final warm=view.isEmpty?Rect.zero:(widget.region!=null?view.inflate(tile*.35):visible.inflate(tile)).intersect(page);
    final x0=(warm.left/tile).floor(),x1=(warm.right/tile).ceil();
    final y0=(warm.top/tile).floor(),y1=(warm.bottom/tile).ceil();
    // The fallback is display-only at every camera position, not just
    // between pointer down/up. Exact-detail bakes still use paintRegion.
    final zoomPreview=!widget.fixedScale;
    final key=(zoomPreview,bins,tile,visible,x0,x1,y0,y1,size,scale,detail,dpr,dark,previewScene);
    if(_window!=null&&_windowKey==key){SettledTiles.gridReuses++;return _window!;}
    _windowKey=key;SettledTiles.gridRebuilds++;
    final children=<Widget>[];
    void add(int x,int y,List<dynamic> members){
      final world=Rect.fromLTWH(x*tile,y*tile,tile,tile).intersect(page);
      children.add(Positioned.fromRect(key:ValueKey((tile,(x,y))),rect:world,
        child:SettledTile(size:world.size,physicalScale:scale*dpr,isBusy:_busy,prefetch:true,
          previewScene:previewScene,worldViewport:visible,worldRect:world,gridReplaced:()=>_previousTile>0&&tile!=_previousTile,
          painter:_InkTilePainter(InkPainter(members,dark:dark,scale:detail,dpr:dpr),size,world.topLeft,zoomPreview:zoomPreview))));
    }
    if((x1-x0)*(y1-y0)<=bins.length){
      for(var y=y0;y<y1;y++)for(var x=x0;x<x1;x++){final members=bins[(x,y)];if(members!=null)add(x,y,members);}
    }else{
      for(final entry in bins.entries){final (x,y)=entry.key;if(x>=x0&&x<x1&&y>=y0&&y<y1)add(x,y,entry.value);}
    }
    return _window=RepaintBoundary(child:Stack(clipBehavior:Clip.hardEdge,children:children));
  });
}
class _InkTilePainter extends AppendableTilePainter {
  _InkTilePainter(this.ink,this.pageSize,this.origin,{this.zoomPreview=false});
  final bool zoomPreview;
  @override bool paintFallbackRegion(Canvas canvas,Size size,Rect region){
    if(!zoomPreview){paintRegion(canvas,size,region);return true;}
    canvas.save();canvas.clipRect(region,doAntiAlias:false);canvas.translate(-origin.dx,-origin.dy);
    final exact=ink.paintStrokes(canvas,pageSize,zoomPreview:true);canvas.restore();return exact;
  }
  @override Object get identityMembership => ink.strokes;
  @override Object get identityStyle => (pageSize,origin,ink.dark,RenderLod.tier(ink.scale),ink.dpr,ink.generation);
  @override bool get cacheSnapshotValid => ink.generation==InkPainter._generation;
  @override Future<String?> prepareIdentity(bool Function() current) async {
    final stable=<String>[];
    for(final stroke in ink.strokes){
      if(stable.isNotEmpty&&stable.length%32==0)await Future<void>.delayed(Duration.zero);
      if(!current())return null;
      stable.add(InkPainter._preparedDigests[stroke as Map]??await InkPainter.prepareStrokeDigest(stroke));
    }
    if(stable.isEmpty)return null;
    final payload=[ink.strokes.any((s)=>s is Map&&s['tool']=='pencil')?'note-hard-pencil46':'note-brush39',pageSize.width,pageSize.height,origin.dx,origin.dy,ink.dark,RenderLod.tier(ink.scale),ink.dpr,stable];
    return stable.length>32?await compute(tileDigest,payload):tileDigest(payload);
  }
  final InkPainter ink;final Size pageSize;final Offset origin;
  @override void paint(Canvas canvas,Size size)=>paintRegion(canvas,size,Offset.zero&size);
  @override void paintRegion(Canvas canvas,Size size,Rect region){canvas.save();canvas.clipRect(region,doAntiAlias:false);canvas.translate(-origin.dx,-origin.dy);ink.paint(canvas,pageSize);canvas.restore();}
  @override bool canReusePreview(covariant _InkTilePainter old){
    if(pageSize!=old.pageSize||origin!=old.origin||ink.dark!=old.ink.dark||ink.generation!=old.ink.generation||ink.strokes.length!=old.ink.strokes.length)return false;
    if(identical(ink.strokes,old.ink.strokes))return true;
    for(var i=0;i<ink.strokes.length;i++){if(!identical(ink.strokes[i],old.ink.strokes[i]))return false;}
    return true;
  }
  @override bool shouldRepaint(covariant _InkTilePainter old)=>pageSize!=old.pageSize||origin!=old.origin||ink.shouldRepaint(old.ink);
  @override CustomPainter? appendedSince(covariant _InkTilePainter previous){
    final old=previous.ink;
    if(pageSize!=previous.pageSize||origin!=previous.origin||ink.dark!=old.dark||ink.generation!=old.generation||RenderLod.tier(ink.scale)!=RenderLod.tier(old.scale)||ink.dpr!=old.dpr||ink.strokes.length<=old.strokes.length)return null;
    for(var i=0;i<old.strokes.length;i++){if(!identical(ink.strokes[i],old.strokes[i]))return null;}
    return _InkTilePainter(InkPainter(ink.strokes.sublist(old.strokes.length),dark:ink.dark,scale:ink.scale,dpr:ink.dpr),pageSize,origin);
  }
}
/// The live tail is small even during long strokes. Stable 12-segment chunks
/// are recorded once (including deterministic pencil grain), not regenerated
/// on every pointer move. The highlighter is a single path to avoid overlaps.
class LiveInkCache {
  Map? owner;double width=0;bool dark=false;int next=1;
  final chunks=<ui.Picture>[];
  Path? highlighterPath;
  _StrokeRenderer? _renderer;
  int highlighterNext=1;
  void clear(){for(final p in chunks){p.dispose();}chunks.clear();owner=null;_renderer=null;next=1;highlighterPath=null;highlighterNext=1;}
  void paint(Canvas canvas,Size size,Map s,bool isDark,{int tier=0,double dpr=1}){
    final count=(s['points'] as List).length;
    if(!identical(owner,s)||width!=size.width||dark!=isDark||next>count||highlighterNext>count){clear();owner=s;width=size.width;dark=isDark;}
    final renderer=_renderer??=_StrokeRenderer(s,isDark,size.width);
    if(renderer.points.length<2){renderer.paint(canvas);return;}
    if(tier!=0&&renderer.kind!='pencil'&&renderer.kind!='highlighter'&&s['highlight']!=true){paintRetainedStroke(canvas,s,isDark,size.width,tier:tier,dpr:dpr);return;}
    if(tier!=0&&(renderer.kind=='highlighter'||s['highlight']==true)){
      final points=[for(var i=0;i<renderer.points.length;i++)renderer.pos(i)];
      final selected=RenderLod.samples(points,const [],renderer.base,tier,dpr);
      canvas.drawPath(smoothInkPath([for(final i in selected)points[i]],renderer.smoothing),Paint()..color=renderer.color.withValues(alpha:BrushMath.highlightAlpha(renderer.color.a))..style=PaintingStyle.stroke..strokeWidth=renderer.base..strokeCap=StrokeCap.square..strokeJoin=StrokeJoin.round..blendMode=isDark?BlendMode.screen:BlendMode.multiply);return;
    }
    if(renderer.kind=='highlighter'||s['highlight']==true){
      // Highlighter opacity must be applied only once even where the path
      // crosses itself. A cached path avoids rebuilding every prior segment
      // for each incoming S Pen sample; just the unstable tail is redrawn.
      highlighterPath??=Path()..moveTo(renderer.pos(0).dx,renderer.pos(0).dy);
      final smoothing=renderer.smoothing;
      while(highlighterNext<renderer.points.length-1){
        final i=highlighterNext++,p=renderer.pos(i);
        if(smoothing<=0){highlighterPath!.lineTo(p.dx,p.dy);}
        else{
          final before=Offset.lerp(p,renderer.pos(i-1),smoothing*.5)!;
          final after=Offset.lerp(p,renderer.pos(i+1),smoothing*.5)!;
          highlighterPath!..lineTo(before.dx,before.dy)..quadraticBezierTo(p.dx,p.dy,after.dx,after.dy);
        }
      }
      final last=renderer.pos(renderer.points.length-1);
      final path=Path.from(highlighterPath!)..lineTo(last.dx,last.dy);
      canvas.drawPath(path,Paint()..color=renderer.color.withValues(alpha:BrushMath.highlightAlpha(renderer.color.a))..style=PaintingStyle.stroke..strokeWidth=renderer.base..strokeCap=StrokeCap.square..strokeJoin=StrokeJoin.round
        ..blendMode=(isDark?BlendMode.screen:BlendMode.multiply));
      return;
    }
    if(renderer.wholePath){renderer.paint(canvas);return;}
    // Bounded tail for all freehand brushes, especially graphite pencil.
    // Finished chunks are cheap retained pictures, not re-rasterized points.
    const chunkSize=12;
    while(next+chunkSize<=renderer.points.length-1){final rec=ui.PictureRecorder();renderer.paintSegments(Canvas(rec),next,next+chunkSize,tail:false);chunks.add(rec.endRecording());next+=chunkSize;}
    for(final pic in chunks){canvas.drawPicture(pic);}
    renderer.paintSegments(canvas,next,renderer.points.length,tail:true);
  }
}
class _EmptyPadInk extends CustomPainter{_EmptyPadInk(Listenable repaint):super(repaint:repaint);@override void paint(Canvas canvas,Size size){}@override bool shouldRepaint(covariant _EmptyPadInk old)=>false;}
class _EasyLiveInkPainter extends CustomPainter{
  _EasyLiveInkPainter(this.points,this.pressures,Listenable repaint,this.cache,this.anchor,this.scale,this.pageSize,this.dark,Map<String,dynamic> style):stroke={...style,'points':<List<double>>[]},super(repaint:repaint);
  final List<Offset> points;final List<double> pressures;final LiveInkCache cache;final Offset anchor;final double scale;final Size pageSize;final bool dark;final Map<String,dynamic> stroke;
  @override void paint(Canvas canvas,Size size){
    final samples=stroke['points'] as List<List<double>>;
    if(points.isEmpty){samples.clear();cache.clear();return;}
    if(samples.length>points.length){samples.clear();cache.clear();}
    for(var i=samples.length;i<points.length;i++){final p=anchor+points[i]/scale;samples.add([p.dx/pageSize.width,p.dy,i<pressures.length?pressures[i]:1]);}
    canvas.save();canvas.clipRect(Offset.zero&size);canvas.scale(scale);canvas.translate(-anchor.dx,-anchor.dy);cache.paint(canvas,pageSize,stroke,dark);canvas.restore();
  }
  @override bool shouldRepaint(covariant _EasyLiveInkPainter old)=>true;
}
class LiveInkPainter extends CustomPainter {
  LiveInkPainter(this.stroke,this.cache,{required this.dark,required Listenable repaint,this.scale=1,this.dpr=1}):super(repaint:repaint);final Json? Function() stroke;final LiveInkCache cache;final bool dark;final double scale,dpr;
  @override void paint(Canvas canvas,Size size){final s=stroke();if(s==null){cache.clear();return;}cache.paint(canvas,size,s,dark,tier:RenderLod.tier(scale),dpr:dpr);}
  @override bool shouldRepaint(covariant LiveInkPainter old)=>true;
}
/// Shared completed brush path. The input is never mutated, including export.
int paintRetainedStroke(Canvas canvas,Map stroke,bool dark,double pageWidth,{int tier=0,double dpr=1,bool countLod=false}){
  final renderer=_StrokeRenderer(stroke,dark,pageWidth);
  if(tier==0||renderer.kind=='pencil'||renderer.wholePath||renderer.points.length<3){renderer.paint(canvas);return renderer.points.length;}
  final pts=[for(var i=0;i<renderer.points.length;i++)renderer.pos(i)];
  final pressure=[for(var i=0;i<pts.length;i++)renderer.pressureAt(i)];
  if(countLod){SettledTiles.strokeLodRuns++;SettledTiles.strokeLodSamples+=pts.length;}
  final indices=RenderLod.samples(pts,pressure,renderer.base,tier,dpr);
  final simplified={...stroke,'points':[for(final i in indices)renderer.points[i]]};
  _StrokeRenderer(simplified,dark,pageWidth).paint(canvas);
  return indices.length;
}

class _GrainRandom { _GrainRandom(this.state);int state;double nextDouble(){state=(state^(state<<13))&0xffffffff;state=(state^(state>>>17))&0xffffffff;state=(state^(state<<5))&0xffffffff;return (state>>>8)/16777216;}}
class _StrokeRenderer {
  _StrokeRenderer(this.stroke,this.dark,this.pageWidth);
  final Map stroke;final bool dark;final double pageWidth;
  List get points=>stroke['points'] as List;
  late final String kind=stroke['tool'] as String? ?? 'pen';
  bool get wholePath=>stroke['highlight']==true||['line','rectangle','ellipse','triangle','polygon'].contains(kind);
  late final double base=(stroke['width'] as num).toDouble()*(stroke['nativeCalibrated']==true?1.25:1.0);
  late final double smoothing=(stroke['smooth'] as num? ?? (['line','rectangle','ellipse','triangle','polygon'].contains(kind)?0.0:.65)).toDouble().clamp(0,1).toDouble();
  late final Color color=Color(dark&&Color(stroke['color'] as int).computeLuminance()<.025?0xffeeeeee:stroke['color'] as int).withValues(alpha:(stroke['opacity'] as num? ?? 1).toDouble().clamp(0,1).toDouble());
  Offset pos(int i){final p=points[i];return Offset((p[0] as num).toDouble()*pageWidth,(p[1] as num).toDouble());}
  double pressureAt(int i){final p=points[i];return p.length>2?(p[2] as num).toDouble().clamp(.08,1).toDouble():1;}
  double factor(int i)=>stroke['pressureWidth']==true?pressureWidth(pressureAt(i)):kind=='fountain' ? .2+.8*pressureAt(i) : 1.0;
  void paint(Canvas canvas){if(points.isEmpty)return;if(points.length==1){final p=pos(0);if(kind=='pencil'){
    final pressure=pressureAt(0),w=BrushMath.pencilHardWidth(base,pressure,stroke['pressureWidth']==true),rng=_GrainRandom(9173),grain=Paint()..strokeCap=StrokeCap.round;
    final n=(w*w*5).toInt().clamp(12,240).toInt();for(var i=0;i<n;i++){final a=rng.nextDouble()*2*math.pi,r=math.sqrt(rng.nextDouble())*w/2,opacity=rng.nextDouble(),radius=rng.nextDouble();grain..color=color.withValues(alpha:color.a*BrushMath.pencilGrainAlpha(pressure,opacity))..strokeWidth=BrushMath.pencilGrainDiameter(radius);canvas.drawPoints(ui.PointMode.points,[p+Offset(math.cos(a)*r,math.sin(a)*r)],grain);}return;
    }if(stroke['highlight']==true){canvas.drawLine(p,p+const Offset(.01,0),Paint()..color=color.withValues(alpha:BrushMath.highlightAlpha(color.a))..strokeWidth=base..strokeCap=StrokeCap.square);}else{canvas.drawCircle(p,base*factor(0)/2,Paint()..color=color);}return;}if(wholePath){final pts=[for(var i=0;i<points.length;i++)pos(i)];canvas.drawPath(smoothInkPath(pts,smoothing),Paint()..color=(stroke['highlight']==true?color.withValues(alpha:BrushMath.highlightAlpha(color.a)):color)..style=PaintingStyle.stroke..strokeWidth=base..strokeCap=(stroke['highlight']==true?StrokeCap.square:StrokeCap.round)..strokeJoin=StrokeJoin.round);return;}if(kind=='pencil'){for(var i=1;i<points.length;i+=12){final end=math.min(i+12,points.length);paintSegments(canvas,i,end,tail:end==points.length);}}else{paintSegments(canvas,1,points.length,tail:true);}}
  final _segmentPaint=Paint()..strokeCap=StrokeCap.round..strokeJoin=StrokeJoin.round..style=PaintingStyle.stroke;
  final _segmentPath=Path();
  final _fillPaint=Paint();
  final _grainPaint=Paint();
  late final _pencilGroups=List.generate(48,(_)=><Offset>[]);
  void paintSegments(Canvas canvas,int first,int end,{required bool tail}){final c=color,w=base,smooth=smoothing;final brush=kind;final paint=_segmentPaint..color=c;final fill=_fillPaint..color=c;final grain=_grainPaint;final pencilGrains=brush=='pencil'?_pencilGroups:null;if(pencilGrains!=null){for(final group in pencilGrains){group.clear();}}late final a=(stroke['angle'] as num? ?? 45)*math.pi/180;late final nib=Offset(math.cos(a)*w/2,math.sin(a)*w/2);
    for(int i=first;i<end;i++){final prev=pos(i-1),next=pos(i);final start=i==1?prev:Offset.lerp(prev,pos(i-2),smooth*.5)!;final stop=Offset.lerp(prev,next,1-smooth*.5)!;
      if(brush=='calligraphy'||brush=='fountain'){final p=nib*factor(i-1),q=nib*factor(i);canvas.drawPath(_segmentPath..reset()..moveTo(prev.dx+p.dx,prev.dy+p.dy)..lineTo(next.dx+q.dx,next.dy+q.dy)..lineTo(next.dx-q.dx,next.dy-q.dy)..lineTo(prev.dx-p.dx,prev.dy-p.dy)..close(),fill);continue;}
      if(brush=='pencil'){
        final d=next-prev,len=d.distance;if(len<.001)continue;
        final normal=Offset(-d.dy/len,d.dx/len),rng=_GrainRandom(9173+i*131);
        final pressure=pressureAt(i),pencilWidth=BrushMath.pencilHardWidth(w,pressure,stroke['pressureWidth']==true);
        // Keep every recorded pen sample, but don't submit one GPU operation
        // per graphite speck. Group specks by opacity: four batched drawPoints
        // calls replace hundreds of drawCircle calls on dense shaded strokes.
        final count=BrushMath.pencilGrainCount(len,pencilWidth);
        final pressureBucket=(pressure*4).floor().clamp(0,3).toInt();
        // Graphite is deposited as fine grains, not a translucent solid pen core.
        for(var j=0;j<count;j++){
          final t=(j+rng.nextDouble())/count,shift=((rng.nextDouble()+rng.nextDouble())*.5-.5)*pencilWidth;
          final opacity=rng.nextDouble(),radius=rng.nextDouble();
          final bucket=(opacity*4).floor().clamp(0,3).toInt()*3+(radius*3).floor().clamp(0,2).toInt();
          pencilGrains![pressureBucket*12+bucket].add(prev+d*t+normal*shift);
        }
        continue;
      }
      paint.color=c;paint.strokeWidth=w*(factor(i-1)+factor(i))/2;canvas.drawPath(_segmentPath..reset()..moveTo(start.dx,start.dy)..quadraticBezierTo(prev.dx,prev.dy,stop.dx,stop.dy),paint);if(tail&&i==points.length-1)canvas.drawLine(stop,next,paint);
    }
    // Submit graphite by opacity/radius/pressure bucket once per stable chunk.
    // Identical chunk boundaries in wet and dry rendering keep pen-up stable.
    if(pencilGrains!=null){for(var pb=0;pb<4;pb++)for(var alpha=0;alpha<4;alpha++)for(var radius=0;radius<3;radius++){
      final group=pencilGrains[pb*12+alpha*3+radius];if(group.isEmpty)continue;
      final pressure=(pb+.5)/4;
      grain..color=c.withValues(alpha:(c.a*BrushMath.pencilGrainAlpha(pressure,(alpha+.5)/4)).clamp(0,1).toDouble())
        ..strokeCap=StrokeCap.round..strokeWidth=BrushMath.pencilGrainDiameter((radius+.5)/3);
      canvas.drawPoints(ui.PointMode.points,group,grain);
    }}
  }
}

class SelectionPainter extends CustomPainter {
  SelectionPainter(this.points,this.bounds,this.color); final List<Offset> points; final Rect? bounds;final Color color;
  @override void paint(Canvas canvas,Size size){final p=Paint()..color=color..style=PaintingStyle.stroke..strokeWidth=1.5;
    if(points.length>1){final path=Path()..addPolygon(points,false);canvas.drawPath(path,p);}
    if(bounds!=null){canvas.drawRRect(RRect.fromRectAndRadius(bounds!.inflate(8),const Radius.circular(4)),p);}
  }
  @override bool shouldRepaint(covariant SelectionPainter oldDelegate)=>true;
}

class PaperPainter extends CustomPainter {
  final String pattern;final bool dark;final double scale;const PaperPainter(this.pattern,this.dark,{this.scale=1});
  @override void paint(Canvas c,Size s){if(pattern=='Blank')return;final p=Paint()..color=(dark?Colors.white:Colors.blueGrey).withValues(alpha:.20)..strokeWidth=.65;var step=pattern=='Wide lined'?36.0:pattern=='Narrow lined'?18.0:pattern=='Graph'?12.0:24.0;
    while(scale>0&&step*scale<5)step*=2;
    if(pattern=='Dotted'){final dots=<Offset>[];for(double x=12;x<s.width;x+=step){for(double y=12;y<s.height;y+=step){dots.add(Offset(x,y));}}c.drawPoints(ui.PointMode.points,dots,p..strokeWidth=1.7..strokeCap=StrokeCap.round);return;}
    for(double y=step;y<s.height;y+=step){c.drawLine(Offset(0,y),Offset(s.width,y),p);if(pattern=='Double lined')c.drawLine(Offset(0,y+5),Offset(s.width,y+5),p);}
    if(pattern=='Graph'||pattern=='Grid'){for(double x=step;x<s.width;x+=step){c.drawLine(Offset(x,0),Offset(x,s.height),p);}}
    if(pattern=='College ruled'||pattern=='Cornell'){final red=Paint()..color=Colors.red.withValues(alpha:.35)..strokeWidth=1;final x=pattern=='Cornell'?s.width*.27:32.0;c.drawLine(Offset(x,0),Offset(x,s.height),red);if(pattern=='Cornell'){c.drawLine(Offset(0,70),Offset(s.width,70),red);c.drawLine(Offset(0,s.height-120),Offset(s.width,s.height-120),red);}}
  }
  @override bool shouldRepaint(covariant PaperPainter old)=>old.pattern!=pattern||old.dark!=dark||old.scale!=scale;
}
class ReadPage extends StatefulWidget{const ReadPage({super.key,required this.data,required this.paper,required this.dark,required this.pattern,this.thumbnail=false,this.precisionScale,this.precisionRegion,this.sharedController,this.inkChanges,this.inkSource,this.precisionScene,this.precisionAttachment,this.isInkBusy,this.exportImages,this.exportPdf});final Json data;final Map<String,ImageProvider>? exportImages;final ImageProvider? exportPdf;final Color paper;final bool dark,thumbnail;final String pattern;final double? precisionScale;final Rect? precisionRegion;final q.QuillController? sharedController;final ValueListenable<int>? inkChanges;final List Function()? inkSource;final Object Function()? precisionScene;final Widget Function(String,double)? precisionAttachment;final bool Function()? isInkBusy;@override State<ReadPage> createState()=>_ReadPageState();}
class _ReadPageState extends State<ReadPage>{late q.QuillController c;final f=FocusNode(canRequestFocus:false);final scroll=ScrollController();final spatialKey=GlobalKey();@override void initState(){super.initState();c=widget.sharedController??q.QuillController(document:q.Document.fromJson(widget.data['delta'] as List),selection:const TextSelection.collapsed(offset:0),readOnly:true);}@override void dispose(){if(widget.sharedController==null)c.dispose();f.dispose();scroll.dispose();super.dispose();}
Widget readSingleEmbed(String id,{double? spatialWidth}){for(final kind in attachmentKinds){for(final item in (widget.data[kind] as List? ?? [])){if(item['id']!=id)continue;return LayoutBuilder(builder:(context,b){final maxW=math.max(40.0,(spatialWidth??b.maxWidth)-32);final minW=math.min(kind=='audio'?160.0:80.0,maxW);final w=((item['w'] as num? ?? .85)*maxW).clamp(minW,maxW).toDouble();final h=(item['h'] as num? ?? 140).toDouble();final x=(item['x'] as num? ?? .5).toDouble();final angle=kind=='images'?(item['angle'] as num? ?? 0).toDouble():0.0;
  Widget content;if(kind=='audio'){content=Container(height:h,padding:const EdgeInsets.all(10),decoration:BoxDecoration(border:Border.all(color:Colors.grey),borderRadius:BorderRadius.circular(10)),child:Row(children:[const Icon(Icons.audiotrack),const SizedBox(width:8),Expanded(child:Text(item['name'] as String? ?? 'Audio recording',overflow:TextOverflow.ellipsis))]));}else if(kind=='images'){final provider=widget.exportImages?[item['data']];content=SizedBox(height:h,child:provider!=null?Image(image:provider,fit:item['stretch']==true?BoxFit.fill:BoxFit.contain,filterQuality:FilterQuality.high):CachedAttachmentImage(data:item['data'] as String,fit:item['stretch']==true?BoxFit.fill:BoxFit.contain,renderScale:widget.precisionScale));}else{final rows=item['rows'] as List;content=Table(border:TableBorder.all(color:Colors.grey),children:[for(var r=0;r<rows.length;r++)TableRow(children:[for(var c=0;c<(rows[r] as List).length;c++)Container(color:clipboardCellBackground(cellFormatting(item,r,c)),constraints:BoxConstraints(minHeight:(h/rows.length).clamp(35.0,300.0).toDouble()),padding:const EdgeInsets.all(7),child:Text.rich(styledCellSpan('${rows[r][c]}',cellFormatting(item,r,c)),style:clipboardCellStyle(cellFormatting(item,r,c)),textAlign:clipboardCellAlign(cellFormatting(item,r,c))))])]);}
  final object=SizedBox(width:w,child:kind=='tables'?Padding(padding:const EdgeInsets.all(1),child:content):SizedBox(height:h+2,child:Padding(padding:const EdgeInsets.all(1),child:content)));final frame=kind=='tables'?object:AttachmentFlowFrame(width:w,height:h+2,angle:angle,alignment:x,shrinkWrap:true,child:object);return spatialWidth!=null?frame:Padding(padding:EdgeInsets.only(top:(item['y'] as num? ?? 0).toDouble().clamp(0.0,1800.0).toDouble()),child:frame);
});}}return const SizedBox.shrink();}
Widget readInk(bool highlight){
  Widget layer(){final strokes=[for(final entry in (widget.inkSource?.call()??widget.data['ink'] as List))if(isHighlighterStroke(entry)==highlight)entry];final scale=widget.precisionScale??(widget.thumbnail ? .25 : 1.0);
    if(highlight)return RepaintBoundary(child:CustomPaint(painter:HighlighterInkPainter(strokes,dark:widget.dark,scale:scale,dpr:MediaQuery.devicePixelRatioOf(context),region:widget.precisionRegion)));
    if(widget.precisionScale!=null)return CompletedInkLayer(strokes:strokes,dark:widget.dark,scale:scale,fixedScale:true,region:widget.precisionRegion,sharedPreviewScene:widget.precisionScene?.call(),isBusy:widget.isInkBusy);
    return CustomPaint(painter:InkPainter(strokes,dark:widget.dark,scale:scale));}
  final changes=widget.inkChanges;return changes==null?layer():ValueListenableBuilder<int>(valueListenable:changes,builder:(_,__,___)=>layer());
}
@override Widget build(BuildContext context)=>Theme(data:pageTheme(context,widget.dark),child:DefaultTextStyle.merge(style:TextStyle(color:widget.dark?const Color(0xffeeeeee):const Color(0xff202124)),child:Container(color:widget.paper,child:Stack(children:[Positioned.fill(child:CustomPaint(painter:PaperPainter(widget.pattern,widget.dark))),if(widget.exportPdf!=null)Positioned.fill(child:Image(image:widget.exportPdf!,fit:BoxFit.contain,filterQuality:FilterQuality.high)) else if(widget.data['pdfBackground'] is String)Positioned.fill(child:PdfPageRaster(data:widget.data['pdfBackground'] as String,dark:widget.dark,source:widget.data['viewPdfSource'] as String?,thumbnail:widget.thumbnail,scale:widget.precisionScale??1)),Positioned.fill(child:IgnorePointer(child:readInk(true))),ConstrainedBox(constraints:BoxConstraints.tightFor(height:(widget.data['height'] as num).toDouble()),child:Padding(padding:const EdgeInsets.all(15),child:IgnorePointer(child:SpatialPageEditor(surfaceKey:spatialKey,controller:c,focus:f,page:widget.data,orderedSeed:(widget.data['viewOrderedSeed'] as num?)?.toInt()??0,continuesParagraph:widget.data['viewContinuesParagraph']==true,attachment:widget.precisionAttachment??((id,w)=>readSingleEmbed(id,spatialWidth:w)),minHeight:math.max(0.0,(widget.data['height'] as num).toDouble()-30),editable:false,showCursor:false,paintRegion:widget.precisionRegion?.shift(const Offset(-15,-15)),detailScale:widget.precisionScale??(widget.thumbnail ? .25 : 1))))),Positioned.fill(child:IgnorePointer(child:readInk(false)))]))));}

// Local display transform only; original PDF bytes and synchronized annotations are untouched.
ThemeData pageTheme(BuildContext context,bool dark){final theme=Theme.of(context);if((theme.brightness==Brightness.dark)==dark)return theme;return ThemeData(useMaterial3:true,colorScheme:ColorScheme.fromSeed(seedColor:theme.colorScheme.primary,brightness:dark?Brightness.dark:Brightness.light).copyWith(primary:theme.colorScheme.primary),extensions:theme.extensions.values.toList());}
/// Invert only the rendered PDF; handwriting and other objects are separate layers.
const List<double> pdfDarkMatrix=<double>[-1,0,0,0,255,0,-1,0,0,255,0,0,-1,0,255,0,0,0,1,0];
class PdfPageRaster extends StatefulWidget{
  const PdfPageRaster({super.key,required this.data,required this.dark,this.source,this.thumbnail=false,this.scale=1});final String data;final bool dark,thumbnail;final String? source;final double scale;
  @override State<PdfPageRaster> createState()=>_PdfPageRasterState();
}
class _PdfPageRasterState extends State<PdfPageRaster>{
  late Future<ImageProvider> pending;
  ImageProvider? lastNativeProvider;
  Timer? resolutionTimer;
  int? requestedEdge;
  int requestGeneration=0;

  int? displayedEdge;
  int edge(PdfPageRaster w,PdfSourceRef ref)=>pdfPageDisplayEdge(ref.edge,w.scale,thumbnail:w.thumbnail);
  void load({bool exact=false}){
    final generation=++requestGeneration;
    final ref=PdfSourceRef.parse(widget.data);
    if(ref==null){requestedEdge=null;pending=_AttachmentImagePool.get(widget.data);return;}
    final target=edge(widget,ref);requestedEdge=target;
    final cache=NativePdfCache.instance,source=widget.source;
    final requested=PdfSourceRef(ref.id,ref.page,target);
    final job=exact?cache.provider(requested,source,background:true).then((image)=>(image:image,edge:target)):cache.preview(requested,source,thumbnail:widget.thumbnail);
    pending=job.timeout(const Duration(seconds:65),onTimeout:(){const failure=PdfImportFailure('display','PDF_DISPLAY_TIMEOUT','PDF page did not become ready. Retry the page.');cache.rememberFailure(requested,failure);throw failure;}).then((result){
      if(mounted&&generation==requestGeneration){
        lastNativeProvider=result.image;displayedEdge=result.edge;
        // The bounded preview is immediately usable; don't refine offscreen
        // thumbnails or interrupt handwriting just to increase resolution.
        if(!exact&&!widget.thumbnail&&result.edge<target)scheduleResolution(refine:true);
      }
      return result.image;
    });
  }
  @override void initState(){super.initState();load();}
  @override void didUpdateWidget(covariant PdfPageRaster oldWidget){
    super.didUpdateWidget(oldWidget);
    if(oldWidget.data!=widget.data||(oldWidget.source==null)!=(widget.source==null)){
      resolutionTimer?.cancel();lastNativeProvider=null;displayedEdge=null;load();return;
    }
    final ref=PdfSourceRef.parse(widget.data);
    if(ref!=null&&(oldWidget.thumbnail!=widget.thumbnail||edge(oldWidget,ref)!=edge(widget,ref))){
      resolutionTimer?.cancel();if(edge(widget,ref)!=requestedEdge||(!widget.thumbnail&&(displayedEdge??0)<edge(widget,ref)))scheduleResolution(refine:true);
    }
  }
  void scheduleResolution({bool refine=false}){
    resolutionTimer?.cancel();resolutionTimer=Timer(const Duration(milliseconds:350),(){
      if(!mounted||ModalRoute.of(context)?.isCurrent==false)return;
      final ref=PdfSourceRef.parse(widget.data);
      if(ref==null||widget.thumbnail)return;
      final target=edge(widget,ref);
      if(target==requestedEdge&&(!refine||displayedEdge==null||(displayedEdge??0)>=target))return;
      if(lastNativeProvider!=null&&(displayedEdge??0)>=target){requestedEdge=target;return;}
      if(SettledTiles.interacting){scheduleResolution(refine:refine);return;}
      // Keep the old image for zoom changes. Refinement is a low-priority job
      // behind pages that have not been displayed yet.
      setState(()=>load(exact:lastNativeProvider!=null));
    });
  }
  @override void dispose(){resolutionTimer?.cancel();requestGeneration++;super.dispose();}
  Widget render(ImageProvider p){final ImageProvider display=PdfSourceRef.parse(widget.data)!=null?p:widget.scale<.35?ResizeImage.resizeIfNeeded(512,null,p):widget.scale<.7?ResizeImage.resizeIfNeeded(1024,null,p):p;final image=Image(image:display,fit:BoxFit.contain,gaplessPlayback:true,filterQuality:widget.scale<.7?FilterQuality.low:FilterQuality.medium,errorBuilder:(_,error,___)=>Center(child:TextButton(onPressed:()async{if(p is FileImage){try{await p.evict();if(await p.file.exists())await p.file.delete();}catch(_){}}if(mounted)setState((){lastNativeProvider=null;displayedEdge=null;load();});},child:Text('Retry PDF page (${pdfFailure(error,"decode").code})'))));return RepaintBoundary(child:widget.dark?ColorFiltered(colorFilter:const ColorFilter.matrix(pdfDarkMatrix),child:image):image);}
  @override Widget build(BuildContext context)=>FutureBuilder<ImageProvider>(
    // Reuse the snapshot only for resolution changes of the same source page.
    key:ValueKey((widget.data,widget.source!=null)),future:pending,builder:(_,s){
      if(s.connectionState==ConnectionState.done&&s.hasData)return render(s.data!);
      final fallback=lastNativeProvider;
      if(fallback!=null)return render(fallback);
      if(s.hasError){if(widget.thumbnail)return const Center(child:Icon(Icons.error_outline,size:20));return Center(child:Padding(padding:const EdgeInsets.all(8),child:FittedBox(fit:BoxFit.scaleDown,child:Column(mainAxisSize:MainAxisSize.min,children:[Text('PDF page could not load (${pdfFailure(s.error!,"render").code})',textAlign:TextAlign.center),TextButton(onPressed:()=>setState(load),child:const Text('Retry PDF page')),TextButton(onPressed:()=>showPdfImportError(context,s.error!,stage:'render',title:'PDF page failed'),child:const Text('Diagnostics')),const Text('Also available in the page menu.',style:TextStyle(fontSize:11))]))));}
      return const Center(child:SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:1.5)));
    });
}

class MinimalAttachmentGrip extends CustomPainter {
  MinimalAttachmentGrip(this.kind,this.color,this.target);
  final String kind; final Color color; final double target;
  @override void paint(Canvas canvas,Size size){
    final p=Paint()..color=color..strokeWidth=target*.13..strokeCap=StrokeCap.round..strokeJoin=StrokeJoin.round..style=PaintingStyle.stroke;
    final d=target*.08, len=target*.45, m=target/2;
    if(kind.length==2){final x=kind.endsWith('l')?d:target-d,y=kind.startsWith('t')?d:target-d;final sx=kind.endsWith('l')?1:-1,sy=kind.startsWith('t')?1:-1;canvas.drawPath(Path()..moveTo(x,y+sy*len)..lineTo(x,y)..lineTo(x+sx*len,y),p);}
    else if(kind=='top'||kind=='bottom'){final y=kind=='top'?d:target-d;canvas.drawLine(Offset(m-len/2,y),Offset(m+len/2,y),p);}
    else{final x=kind=='left'?d:target-d;canvas.drawLine(Offset(x,m-len/2),Offset(x,m+len/2),p);}
  }
  @override bool shouldRepaint(covariant MinimalAttachmentGrip oldDelegate)=>oldDelegate.kind!=kind||oldDelegate.color!=color||oldDelegate.target!=target;
}

/// Paints outside the touch box without adding document layout or collision space.
class RotationGripSurface extends StatelessWidget {
  const RotationGripSurface({super.key,required this.color,required this.zoom,this.angle});
  final Color color;final double zoom;final double? angle;
  @override Widget build(BuildContext context)=>SizedBox(width:44/zoom,height:44/zoom,child:Stack(clipBehavior:Clip.none,alignment:Alignment.center,children:[
    Positioned(top:31.5/zoom,height:20/zoom,width:1.3/zoom,child:ColoredBox(color:color)),
    Icon(Icons.rotate_right,size:20/zoom,color:color),
    if(angle!=null)Positioned(left:35/zoom,top:0,child:IgnorePointer(child:Text('${((angle!*180/math.pi)%360).round()}°',style:TextStyle(color:color,fontSize:12/zoom))))
  ]));
}
/// Overlay follower keeps the external grip hit-testable without inflating the image.
class LunaRotationPortal extends StatefulWidget {
  const LunaRotationPortal({super.key,required this.active,required this.zoom,required this.color,required this.grip,required this.child,this.angle});
  final bool active;final double zoom;final Color color;final Widget grip,child;final double? angle;
  @override State<LunaRotationPortal> createState()=>_LunaRotationPortalState();
}
class _LunaRotationPortalState extends State<LunaRotationPortal> {
  final link=LayerLink();final portal=OverlayPortalController();
  @override void initState(){super.initState();sync();}
  @override void didUpdateWidget(covariant LunaRotationPortal old){super.didUpdateWidget(old);if(old.active!=widget.active)sync();}
  void sync(){WidgetsBinding.instance.addPostFrameCallback((_){if(!mounted)return;if(widget.active){portal.show();}else{portal.hide();}});}
  @override Widget build(BuildContext context)=>OverlayPortal(controller:portal,overlayChildBuilder:(_)=>SizedBox.expand(child:Stack(clipBehavior:Clip.none,children:[Positioned(left:0,top:0,child:CompositedTransformFollower(link:link,showWhenUnlinked:false,targetAnchor:Alignment.topCenter,followerAnchor:Alignment.center,offset:Offset(0,-29.5/widget.zoom),child:widget.grip))])),child:CompositedTransformTarget(link:link,child:widget.child));
}

/// External anchored table menu: outside layout bounds, remains hit-testable,
/// right edge exactly aligned with the table's right edge.
class LunaExternalMenuPortal extends StatefulWidget {
  const LunaExternalMenuPortal({super.key,required this.active,required this.menu,required this.child});
  final bool active;final Widget menu,child;
  @override State<LunaExternalMenuPortal> createState()=>_LunaExternalMenuPortalState();
}
class _LunaExternalMenuPortalState extends State<LunaExternalMenuPortal> {
  final link=LayerLink();final controller=OverlayPortalController();
  @override void initState(){super.initState();update();}
  @override void didUpdateWidget(covariant LunaExternalMenuPortal old){super.didUpdateWidget(old);if(old.active!=widget.active)update();}
  void update(){WidgetsBinding.instance.addPostFrameCallback((_){if(!mounted)return;if(widget.active){controller.show();}else{controller.hide();}});}
  @override Widget build(BuildContext context)=>OverlayPortal(controller:controller,overlayChildBuilder:(_)=>SizedBox.expand(child:Stack(children:[Positioned(left:0,top:0,child:CompositedTransformFollower(link:link,showWhenUnlinked:false,targetAnchor:Alignment.topRight,followerAnchor:Alignment.bottomRight,offset:const Offset(0,-8),child:widget.menu))])),child:CompositedTransformTarget(link:link,child:widget.child));
}
