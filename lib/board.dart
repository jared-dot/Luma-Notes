// Creative-board functionality adapted from the supplied Saber Reimagined v1.1.4 patch.
import 'editor.dart' show Pill, HeaderCircle, showLunaPopup, lunaAnchor, headerAction, LunaMenuButton, LunaChoiceMenu, lunaZoomControls, LunaGlassEdge, stylusPressure, pressureWidth, smoothInkPath, InkInputMetrics, MinimalAttachmentGrip, RotationGripSurface, LiveInkCache, paintRetainedStroke;
import 'model.dart';
import 'smooth_wheel.dart';
import 'luna_glass.dart' show LunaAlertDialog, LunaSimpleDialog, showLunaSheet;
import 'windows_platform.dart';
import 'rich_clipboard.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'shared_pen_toolbar.dart';
import 'change_ink_style.dart';
import 'responsive_layout.dart';
import 'desktop_workspace.dart';
import 'photo_crop.dart';
import 'hold_to_shape.dart';
import 'native_ink.dart';
import 'retained_ink_path.dart';
import 'render_lod.dart';
import 'settled_tiles.dart';
import 'board_spatial_index.dart';
import 'local_tile_cache.dart';
import 'package:file_picker/file_picker.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'creative_board_model.dart';
import 'board_history.dart';
import 'render_bins.dart';

/// Creative workspace deliberately does not use the paginated Quill editor,
/// note sync paths, or original scratch-board storage.
class BoardEditor extends StatefulWidget {
  const BoardEditor({super.key,required this.vault,required this.record,this.desktopLease,this.cacheDirectory});
  final Vault vault;final Json record;final DesktopEditorLease? desktopLease;
  // Optional isolated preview cache for integration/widget harnesses.
  final Directory? cacheDirectory;
  @override State<BoardEditor> createState()=>_CreativeBoardState();
}
class _CreativeBoardState extends State<BoardEditor> with WidgetsBindingObserver {
  CreativeStore store=CreativeStore();
  BoardSpatialIndex? _spatial;
  BoardSpatialIndex spatial(CreativeBoardData b){final old=_spatial;if(old!=null&&identical(old.board,b)&&old.indexedRevision==b.renderRevision.value)return old;return _spatial=BoardSpatialIndex(b);}
  // All ordinary state mutations invalidate mutable card snapshots. Camera-only
  // state and append-only handwriting preserve the retained spatial index.
  void modelState(VoidCallback fn){super.setState((){_spatial?.board.renderRevision.invalidate();try{fn();}finally{_spatial=null;}});}
  void cameraState(VoidCallback fn)=>super.setState(fn);
  late final LunaWheelCamera _wheelCamera=LunaWheelCamera(read:()=>origin,
    write:(next){SettledTiles.interaction();cameraState(()=>origin=next);},
    allowed:()=>mounted&&!busy&&rawPen==null&&stylePointer==null&&!nativeBusy&&!pinching&&action==null&&selectionTransformHandle==null&&fingers.isEmpty&&board!=null&&ModalRoute.of(context)?.isCurrent==true,
    onSettled:(){if(mounted)unawaited(loadImages());});
  void wheelBoardPan(PointerScrollEvent event){
    if(busy||rawPen!=null||stylePointer!=null||nativeBusy||pinching||action!=null||selectionTransformHandle!=null||fingers.isNotEmpty)return;
    final d=HardwareKeyboard.instance.isShiftPressed&&event.kind==ui.PointerDeviceKind.mouse?Offset(event.scrollDelta.dy,event.scrollDelta.dx):event.scrollDelta;
    if(wheelMotionAllowed(context)&&discreteWheel(event)){_wheelCamera.add(-d);}
    else{_wheelCamera.cancel();LunaWheelMotion.directSignals++;SettledTiles.interaction();cameraState(()=>origin-=d);unawaited(loadImages());}
  }
  void appendIndexedInk(CreativeBoardData b,CreativeCard c){b.renderRevision.invalidate();b.cards.add(c);final index=_spatial;if(index!=null&&identical(index.board,b)){index.appendInk(c);}else{_spatial=null;}}
  final _assetDigests=<String,(String,String)>{};
  String? assetDigest(String id){final data=assets[id];if(data==null)return null;final cached=_assetDigests[id];if(cached!=null&&identical(cached.$1,data))return cached.$2;final value=tileDigest(data);_assetDigests[id]=(data,value);return value;}

  Future<String?> prepareAssetDigest(String id) async {
    final data=assets[id];
    if(data==null)return null;
    final cached=_assetDigests[id];
    if(cached!=null&&identical(cached.$1,data))return cached.$2;
    final digest=await compute(tileDigest,data);
    if(!identical(assets[id],data))return null;
    _assetDigests[id]=(data,digest);return digest;
  }

  final assets=<String,String>{}; final fingerprints=<String,String>{}; final known=<String>{};
  late Directory directory;
  bool ready=false,busy=false,grid=true,snap=true,minimap=true,multi=false,shotsView=false;
  String? error,folder,active,connectFrom,connectSide;Offset? connectPointer;String? connectCandidate;final boardCanvasKey=GlobalKey();bool showBoardToolsOnPhone=false,penTrayVisible=false,penTrayMinimized=false;String selectedBoardPen='pen';Rect? selectionTransformBounds;Offset? selectionTransformStart;String? selectionTransformHandle;Map<String,CreativeCard> selectionTransformOriginal={};String lassoMode='freehand';final lassoPath=<Offset>[];
  String tool='Select', toolBeforeView='Select';
  final selected=<String>{};
  // Session-local object clipboard, preserving card fields, ink and internal links.
  List<Map<String,dynamic>> copiedCards=[];
  List<List<String>> copiedEdges=[];
  int pasteCount=0;

  final history=BoardHistory();
  String? _transactionBefore,_transactionOwner;
  String get historyOwner=>active??folder??(widget.record['id'] as String);
  void commitHistory(){final before=_transactionBefore,owner=_transactionOwner;_transactionBefore=null;_transactionOwner=null;if(before!=null&&owner!=null)history.recordChange(owner,before,store);}
  void cancelHistory(){final before=_transactionBefore;_transactionBefore=null;_transactionOwner=null;if(before!=null){_spatial?.board.renderRevision.invalidate();store=CreativeStore.decode(before);_spatial=null;}}
  final images=<String,ui.Image>{};
  final loadingImages=<String>{};final decodedImageTiers=<String,int>{};
  void clearBoardInk()=>_CreativePainter.clearInkPictures();
  @override void didHaveMemoryPressure(){SettledTiles.clear();if(mounted)setState((){_spatial?.board.renderRevision.invalidate();clearBoardInk();for(final image in images.values){image.dispose();}images.clear();decodedImageTiers.clear();_CreativePainter.clearTextCache();});}

  Offset origin=const Offset(20,20),anchor=Offset.zero,gesturePoint=Offset.zero;
  double zoom=1,startZoom=1,inkWidth=3;
  Color? ink;
  Size viewport=const Size(400,400);
  String? action;
  Map<String,Rect> original={};
  Offset? lassoEnd;
  final stroke=<Offset>[];
  final strokePressure=<double>[];
  final activeInkRepaint=ValueNotifier<int>(0);final liveBoardCache=_BoardLiveInkCache();final fingers=<int,Offset>{};
  bool pinching=false,ignoreGesture=false,nativeBusy=false;int? rawPen,stylePointer;
  BoardSpatialIndex? styleBoardIndex;Offset? styleBoardPrevious;final styledCards=<String>{};
  void clearBoardStyle(){stylePointer=null;styleBoardIndex=null;styleBoardPrevious=null;styledCards.clear();}
  void styleBoardAt(Offset at){
    final source=styleBoardIndex;if(source==null||board!=source.board)return;final from=styleBoardPrevious??at;styleBoardPrevious=at;final radius=12/zoom;final touched=<CreativeCard>[];final brush=widget.vault.preferences['changeStyleBrush'] as String? ?? 'keep';
    for(final c in source.query(Rect.fromPoints(from,at).inflate(radius))){if(c.kind!='Ink'||styledCards.contains(c.id)||isBoardLocked(c))continue;
      final w=double.tryParse(c.fields['width']??'')??3;final points=c.points.map((p)=>Offset(c.rect.left+p.dx*c.rect.width,c.rect.top+p.dy*c.rect.height));
      if(!inkPathTouched(points,from,at,radius+w/2))continue;styledCards.add(c.id);final targetColor=(ink??scheme.primary).withValues(alpha:Color(c.color).a).toARGB32();if(c.color!=targetColor||w!=inkWidth||(styleBrushes.contains(brush)&&brush!='keep'&&c.fields['tool']!=brush))touched.add(c);
    }if(touched.isEmpty)return;
    if(!recorded){remember();recorded=true;}
    modelState((){for(final c in touched){c.color=(ink??scheme.primary).withValues(alpha:Color(c.color).a).toARGB32();c.fields['width']='$inkWidth';if(styleBrushes.contains(brush)&&brush!='keep')c.fields['tool']=brush;}});
  }
  void finishBoardStyle({bool cancel=false,bool repaint=true}){if(stylePointer==null)return;clearBoardStyle();widget.vault.inkInProgress=false;if(cancel){if(recorded)cancelHistory();recorded=false;action=null;if(repaint&&mounted)cameraState((){});inkSave?.cancel();inkSave=Timer(const Duration(milliseconds:1200),saveInkWhenIdle);}else{finish(repaint:repaint);}}Timer? inkSave;
  double currentPressure=.5;DateTime lastInkMotion=DateTime.now();Offset? lastInkMotionAt;
  void pointerDown(PointerDownEvent e){if(e.kind==ui.PointerDeviceKind.mouse&&(e.buttons&kPrimaryButton)==0)return;InkInputMetrics.record(e);
    if(fingers.isEmpty&&!pinching)ignoreGesture=false;
    currentPressure=widget.vault.preferences['stylusPressure']!=false?stylusPressure(e):.5;
    if((rawPen!=null||stylePointer!=null)&&e.kind==ui.PointerDeviceKind.touch&&fingers.isEmpty)return; // palm while stylus is writing
    if(tool=='Pen'&&!nativeBusy&&rawPen==null&&!pinching&&fingers.isEmpty&&(e.kind!=ui.PointerDeviceKind.touch||widget.vault.preferences['fingerDrawing']==true)){lastInkMotion=DateTime.now();lastInkMotionAt=e.localPosition;rawPen=e.pointer;inkSave?.cancel();widget.vault.inkInProgress=true;widget.vault.lastEdit=DateTime.now();ink??=scheme.primary;action='draw';liveBoardCache.clear();stroke..clear()..add(world(e.localPosition));strokePressure..clear()..add(currentPressure);activeInkRepaint.value++;}
    if(tool=='Change Style'&&(e.kind!=ui.PointerDeviceKind.mouse||(e.buttons&kPrimaryButton)!=0)&&!nativeBusy&&rawPen==null&&stylePointer==null&&!pinching&&fingers.isEmpty&&board!=null){clearBoardStyle();stylePointer=e.pointer;styleBoardIndex=spatial(board!);recorded=false;action='style';inkSave?.cancel();widget.vault.inkInProgress=true;widget.vault.lastEdit=DateTime.now();styleBoardAt(world(e.localPosition));}
    if(e.kind!=ui.PointerDeviceKind.touch)return;
    fingers[e.pointer]=e.localPosition;
    if(fingers.length==2){
      // Roll back a provisional drag/erase rather than commit it as a pinch.
      if(stylePointer!=null){finishBoardStyle(cancel:true);}else if(recorded){cancelHistory();}
      recorded=false;original.clear();stroke.clear();strokePressure.clear();lassoEnd=null;action=null;rawPen=null;widget.vault.inkInProgress=false;inkSave=Timer(const Duration(milliseconds:1200),saveInkWhenIdle);activeInkRepaint.value++;
      cameraState((){pinching=true;ignoreGesture=true;});
    }
  }
  void pointerMove(PointerMoveEvent e){InkInputMetrics.record(e);
    if(e.kind==ui.PointerDeviceKind.stylus||e.kind==ui.PointerDeviceKind.invertedStylus)currentPressure=widget.vault.preferences['stylusPressure']!=false?stylusPressure(e):.5;
    if(rawPen==e.pointer&&!pinching){if(lastInkMotionAt==null||(e.localPosition-lastInkMotionAt!).distance>2){lastInkMotionAt=e.localPosition;lastInkMotion=DateTime.now();}final w=world(e.localPosition);if(stroke.isEmpty||stroke.last!=w){stroke.add(w);strokePressure.add(currentPressure);activeInkRepaint.value++;}}
    if(stylePointer==e.pointer&&!pinching){widget.vault.lastEdit=DateTime.now();styleBoardAt(world(e.localPosition));return;}
    if(!fingers.containsKey(e.pointer))return;
    final oldA=fingers.values.first;final oldB=fingers.length>1?fingers.values.elementAt(1):oldA;fingers[e.pointer]=e.localPosition;
    // With finger drawing off, a single finger pans while the S Pen still
    // inks. Do not require switching from Pen to Pan just to move the board.
    if(!pinching&&tool=='Pen'&&widget.vault.preferences['fingerDrawing']!=true&&fingers.length==1&&!nativeBusy){
      SettledTiles.interaction();cameraState(()=>origin+=e.delta);
      return;
    }
    if(!pinching||fingers.length<2)return;
    final nextA=fingers.values.first,nextB=fingers.values.elementAt(1);final a=(oldA-oldB).distance,b=(nextA-nextB).distance;
    if(a<=1||b<=1)return;
    if((b-a).abs()>1e-6)SettledTiles.zoomInteraction(b<a);else SettledTiles.interaction();
    final focal=world((oldA+oldB)/2);
    cameraState((){zoom=(zoom*b/a).clamp(.08,6.0).toDouble();origin=(nextA+nextB)/2-focal*zoom;});
  }
  void pointerEnd(PointerEvent e){InkInputMetrics.record(e);if(stylePointer==e.pointer){if(e is PointerUpEvent)styleBoardAt(world(e.localPosition));finishBoardStyle(cancel:e is PointerCancelEvent);}if(e is PointerCancelEvent&&recorded){cancelHistory();recorded=false;action=null;original.clear();cameraState((){});}if(rawPen==e.pointer){rawPen=null;widget.vault.inkInProgress=false;if(e is PointerUpEvent){final w=world(e.localPosition);if(stroke.isNotEmpty&&stroke.last!=w){stroke.add(w);strokePressure.add(strokePressure.last);}finish();}else{stroke.clear();strokePressure.clear();liveBoardCache.clear();action=null;activeInkRepaint.value++;inkSave=Timer(const Duration(milliseconds:1200),saveInkWhenIdle);}}if(fingers.remove(e.pointer)==null)return;if(pinching&&fingers.isEmpty){cameraState(()=>pinching=false);}if(fingers.isEmpty){unawaited(loadImages());}}
  String get encodedPressure=>strokePressure.join(',');
  bool recorded=false;
  CreativeBoardData? get board=>active==null?null:store.board(active!);
  ColorScheme get scheme=>Theme.of(context).colorScheme;
  static const shotFields=['Shot size','Camera','Lens','Movement','FPS','Shutter','Aperture','ISO','Aspect ratio','Duration (s)','Location','Lighting'];
  static const templateNames=['Film production','Moodboard','Storyboard','Lighting plan','Mind map','Photography shoot','Project planner','Blank canvas'];
  StreamSubscription<List<String>>? dropSubscription;
  bool handlingDrop=false;
  Future<void> handleBoardDrop(List<String> paths)async{
    if(!mounted||ModalRoute.of(context)?.isCurrent!=true||busy||handlingDrop||rawPen!=null||stylePointer!=null||nativeBusy)return;
    if(widget.desktopLease!=null){paths=paths.where((p)=>notesDropKind(p)!=NotesDropKind.pdf&&notesDropKind(p)!=NotesDropKind.note).toList();if(paths.isEmpty)return;}
    handlingDrop=true;final owner=active;
    try{for(final path in paths){if(!mounted||active!=owner||ModalRoute.of(context)?.isCurrent!=true)break;
      final kind=switch(notesDropKind(path)){NotesDropKind.image=>'Image',NotesDropKind.audio=>'Audio',NotesDropKind.video=>'Video',_=>'File'};
      await importAsset(kind,droppedPath:path);
    }}finally{handlingDrop=false;}
  }
  Future<void> boardContext(Offset local,Offset global)async{
    final b=board;if(b==null||busy||rawPen!=null||stylePointer!=null||nativeBusy)return;
    final card=hit(world(local));if(card!=null&&!selected.contains(card.id)){setState(()=>selected..clear()..add(card.id));}
    final has=selected.isNotEmpty;
    final action=await showLunaPopup<String>(context,Rect.fromLTWH(global.dx,global.dy,1,1),(c,_)=>Column(mainAxisSize:MainAxisSize.min,children:[for(final e in [('copy','Copy',Icons.content_copy,has),('cut','Cut',Icons.content_cut,has),('paste','Paste',Icons.content_paste,true),('all','Select all',Icons.select_all,b.visible.isNotEmpty),('delete','Delete',Icons.delete_outline,has)])ListTile(dense:true,leading:Icon(e.$3,size:19),title:Text(e.$2),enabled:e.$4,onTap:e.$4?()=>Navigator.pop(c,e.$1):null)]),width:224,focusMenu:true);
    if(!mounted||board!=b||action==null)return;if(action=='copy')await copyBoardSelection();if(action=='cut')await cutWindowsBoard();if(action=='paste')await pasteWindowsBoard();if(action=='all')setState(()=>selected..clear()..addAll(b.visible.map((c)=>c.id)));if(action=='delete')await removeSelection();
  }
  bool desktopKey(KeyEvent event){
    if(widget.desktopLease!=null&&!widget.desktopLease!.focused())return false;
    if(!Platform.isWindows||!mounted||!ready||busy||rawPen!=null||stylePointer!=null||nativeBusy||ModalRoute.of(context)?.isCurrent!=true||event is! KeyDownEvent)return false;
    final primary=FocusManager.instance.primaryFocus?.context;
    if(primary!=null&&(primary.widget is EditableText||primary.findAncestorWidgetOfExactType<EditableText>()!=null))return false;
    final keyboard=HardwareKeyboard.instance,key=event.logicalKey;
    if(keyboard.isControlPressed){
      if(key==LogicalKeyboardKey.keyZ){undoRedo(keyboard.isShiftPressed);return true;}
      if(key==LogicalKeyboardKey.keyY){undoRedo(true);return true;}
      if(key==LogicalKeyboardKey.keyS){save();return true;}
      if(key==LogicalKeyboardKey.keyC&&selected.isNotEmpty){unawaited(copyBoardSelection());return true;}
      if(key==LogicalKeyboardKey.keyX&&selected.isNotEmpty){unawaited(cutWindowsBoard());return true;}
      if(key==LogicalKeyboardKey.keyV&&board!=null){unawaited(pasteWindowsBoard());return true;}
      if(key==LogicalKeyboardKey.keyA&&board!=null){setState(()=>selected..clear()..addAll(board!.visible.map((c)=>c.id)));return true;}
      if(key==LogicalKeyboardKey.digit0){fit();return true;}
    }
    if(key==LogicalKeyboardKey.delete&&selected.isNotEmpty){unawaited(removeSelection());return true;}
    if(key==LogicalKeyboardKey.escape){final workspace=DesktopWorkspaceActions.of(context);if(selected.isEmpty&&workspace?.focusMode==true){workspace!.exitFocus();return true;}setState(()=>selected.clear());return true;}
    return false;
  }
  @override void initState(){super.initState();widget.desktopLease?.canClose=()=>mounted&&!busy&&!handlingDrop&&rawPen==null&&stylePointer==null&&!nativeBusy&&!pinching;widget.desktopLease?.flush=(){finish();rememberBoardView();save();if(error?.startsWith('Workspace save failed:')==true)throw StateError(error!);};if(Platform.isWindows){dropSubscription=WindowsPlatform.drops.listen((paths)=>unawaited(handleBoardDrop(paths)));HardwareKeyboard.instance.addHandler(desktopKey);}WidgetsBinding.instance.addObserver(this);unawaited(load());}
  CreativeBoardData fromLuna(Json r){
    final id=r['id'] as String;
    final b=CreativeBoardData(id,r['title'] as String,parent:r['parentBoard'] as String?,folder:r['boardFolder']==true);
    for(final raw in (r['cards'] as List? ?? [])){
      final c=Map<String,dynamic>.from(raw as Map);
      if(c['rect'] is List){final card=CreativeCard.fromJson(c);if(!c.containsKey('followAccent')&&card.kind!='Ink'&&card.kind!='Swatch'&&const [0xffdcb12c,0xff4389ef,0xff9270da,0xff45a77b,0xffdc777e,0xffd47743,0xffcf4545,0xff289caa,0xff555760,0xff9b785d].contains(card.color))card.followAccent=true;final target=widget.vault.records[card.target];if(card.kind=='Board'&&(target?['trash']==true||target?['deleted']==true))continue;if(card.kind=='Board'&&target!=null&&target['title'] is String)card.title=titleOf(target);b.cards.add(card);continue;}
      final type=({'text':'Note','check':'Checklist','shot':'Shot','story':'Storyboard','swatch':'Swatch','light':'Lighting','group':'Group','board':'Board','image':'Image'})[c['type']]??'Note';
      final card=CreativeCard(c['id'] as String,type,(c['text'] as String? ?? '').split('\n').first,Rect.fromLTWH((c['x'] as num? ?? 0).toDouble(),(c['y'] as num? ?? 0).toDouble(),(c['w'] as num? ?? 220).toDouble(),(c['h'] as num? ?? 155).toDouble()),body:c['text'] as String? ?? '',parent:c['parent'] as String?,target:c['target'] as String?,done:c['done']==true,collapsed:c['collapsed']==true,color:0xffe4c96c,followAccent:type!='Swatch');
      if(c['data'] is String){final name='${card.id}.jpg';assets[name]=c['data'] as String;card.asset=name;}
      b.cards.add(card);
    }
    for(final e in (r['edges'] as List? ?? [])){b.edges.add(List<String>.from(e as List));}
    return b;
  }
  Map<String,String> usedAssets(CreativeBoardData b)=>{for(final c in b.cards)if(c.asset!=null&&assets[c.asset]!=null)c.asset!:assets[c.asset]!};
  Future<void> load()async{
    try{
      directory=widget.cacheDirectory??Directory(p.join((await getApplicationSupportDirectory()).path,'luna-creative-cache'));
      await directory.create(recursive:true);
      _spatial?.board.renderRevision.invalidate();
      store=CreativeStore();assets.clear();known.clear();fingerprints.clear();
      for(final r in widget.vault.records.values.where((r)=>r['kind']=='board'&&r['deleted']!=true&&r['trash']!=true)){
        final map=r['assets'];if(map is Map){assets.addAll(Map<String,String>.from(map));}
        final b=fromLuna(r);store.boards.add(b);known.add(b.id);fingerprints[b.id]=jsonEncode(b.toJson());
      }
      // Recover owned children whose link was removed by earlier builds. Never delete orphan content.
      for(final child in store.boards.toList()){final parent=child.parent==null?null:store.board(child.parent!);if(parent==null||parent.folder||child.folder||parent.cards.any((c)=>c.kind=='Board'&&c.target==child.id))continue;final x=parent.cards.isEmpty?0.0:parent.bounds(parent.cards).right+48;parent.cards.add(CreativeCard(store.id(),'Board',child.name,Rect.fromLTWH(x,0,210,120),target:child.id,followAccent:true));}
      for(final r in widget.vault.records.values.where((r)=>r['deleted']!=true)){
        if(r['kind']=='boardPreset'){store.presets[r['title'] as String]=Map<String,String>.from(r['fields'] as Map? ?? {});}
        if(r['kind']=='boardTemplate'){store.templates[r['title'] as String]=r['template'] as String;final map=r['assets'];if(map is Map)assets.addAll(Map<String,String>.from(map));}
      }
      // Materialize files only when opening or decoding the requested asset.
      if(!mounted)return;
      final initial=store.board(widget.record['id'] as String);setState((){ready=true;error=null;active=initial?.folder==false?initial?.id:null;folder=initial?.folder==true?initial?.id:initial?.parent;if(active!=null)restoreBoardView(active!);});unawaited(loadImages());
    }catch(e){if(mounted)setState(()=>error='Cannot open workspace: $e');}
  }
  void saveInkWhenIdle(){if(nativeBusy||rawPen!=null||stylePointer!=null||pinching||SettledTiles.interacting){inkSave=Timer(const Duration(milliseconds:1200),saveInkWhenIdle);return;}save();}
  void save(){inkSave?.cancel();inkSave=null;if(!ready)return;final vault=widget.vault;
    try{
      final present=store.boards.map((b)=>b.id).toSet();
      for(final id in known.difference(present)){if(vault.records[id]?['trash']!=true&&vault.records[id]!=null)vault.trash(id,true);fingerprints.remove(id);}
      for(final b in store.boards){final fingerprint=jsonEncode(b.toJson());if(fingerprints[b.id]==fingerprint&&vault.records[b.id]?['trash']!=true)continue;
        final old=vault.records[b.id];final r=old==null?newBoard():copyJson(old);r.addAll({'id':b.id,'kind':'board','title':b.name,'parentBoard':b.parent,'boardFolder':b.folder,'trash':false,'deleted':false,'cards':b.cards.map((c)=>c.toJson()).toList(),'edges':b.edges,'assets':usedAssets(b)});vault.save(r);fingerprints[b.id]=fingerprint;}
      known..clear()..addAll(present);
      for(final e in store.presets.entries){final existing=vault.records.values.where((r)=>r['kind']=='boardPreset'&&r['title']==e.key&&r['deleted']!=true).firstOrNull;final r=existing==null?newFolder(e.key):copyJson(existing);r.addAll({'kind':'boardPreset','fields':e.value});vault.save(r);}
      for(final e in store.templates.entries){final existing=vault.records.values.where((r)=>r['kind']=='boardTemplate'&&r['title']==e.key&&r['deleted']!=true).firstOrNull;final r=existing==null?newFolder(e.key):copyJson(existing);final templateAssets=<String,String>{};for(final b in store.templateBoards(e.value)){templateAssets.addAll(usedAssets(b));}r.addAll({'kind':'boardTemplate','template':e.value,'assets':templateAssets});vault.save(r);}
    }catch(e){widget.vault.protectDraft(widget.record['id'] as String);if(mounted)setState(()=>error='Workspace save failed: $e');}
  }
  void remember(){_transactionBefore??=store.encode();_transactionOwner??=historyOwner;}
  void mutate(VoidCallback fn){_wheelCamera.cancel();remember();try{modelState(fn);commitHistory();save();}catch(_){cancelHistory();if(mounted)cameraState((){});rethrow;}}
  // Undo and redo should reveal what was changed, even when the user has
  // navigated away from that board or panned far from the affected object.
  (String,Offset)? _changedBoardLocation(CreativeStore before,CreativeStore after){
    final ordered=[if(active!=null)active!,...after.boards.map((b)=>b.id),...before.boards.map((b)=>b.id)].toSet();
    for(final id in ordered){
      final old=before.board(id),next=after.board(id);
      if(old==null&&next==null)continue;
      final ids=<String>{...(old?.cards.map((c)=>c.id)??<String>[]),...(next?.cards.map((c)=>c.id)??<String>[])};
      for(final cardId in ids){
        final a=old?.card(cardId),b=next?.card(cardId);
        if(a!=null&&b!=null&&jsonValuesEqual(a.toJson(),b.toJson()))continue;
        return (id,(b??a)!.rect.center);
      }
    }
    return null;
  }
  void _revealBoardHistory(String id,Offset worldPoint){
    final b=store.board(id);if(b==null||b.folder)return;
    final same=active==id;
    if(!same){active=id;folder=b.parent;}
    final visible=Rect.fromLTRB(24,90,math.max(25.0,viewport.width-24),math.max(91.0,viewport.height-100));
    if(!same||!visible.contains(origin+worldPoint*zoom))origin=visible.center-worldPoint*zoom;
    rememberBoardView();
  }
  void undoRedo(bool forward){
    if(nativeBusy||rawPen!=null||pinching||recorded||selectionTransformHandle!=null)return;
    final previous=CreativeStore.decode(store.encode());
    if(!history.step(historyOwner,store,redo:forward)){return;}
    final changed=_changedBoardLocation(previous,store);
    modelState((){
      selected.clear();connectFrom=null;
      if(active!=null&&store.board(active!)==null)active=null;
      if(folder!=null&&store.board(folder!)==null)folder=null;
      if(changed!=null)_revealBoardHistory(changed.$1,changed.$2);
    });
    save();loadImages();
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state){if(state==AppLifecycleState.inactive||state==AppLifecycleState.paused){_wheelCamera.cancel();finish();rememberBoardView();save();}}
  @override void dispose(){_wheelCamera.dispose();widget.desktopLease?.release();dropSubscription?.cancel();if(Platform.isWindows)HardwareKeyboard.instance.removeHandler(desktopKey);WidgetsBinding.instance.removeObserver(this);finish(repaint:false);save();_spatial?.board.renderRevision.invalidate();clearBoardInk();for(final image in images.values)image.dispose();activeInkRepaint.dispose();liveBoardCache.clear();_CreativePainter.clearTextCache();_CreativePainter.clearInkPictures();super.dispose();}
  void notify(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  Future<String?> prompt(String title,[String initial=''])async{final c=TextEditingController(text:initial);try{return await showDialog<String>(context:context,builder:(ctx)=>LunaAlertDialog(title:Text(title),content:TextField(controller:c,autofocus:true,onSubmitted:(s)=>Navigator.pop(ctx,s.trim())),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,c.text.trim()),child:const Text('Save'))]));}finally{c.dispose();}}
  Future<bool> confirm(String title,String body)async=>(await showDialog<bool>(context:context,builder:(ctx)=>LunaAlertDialog(title:Text(title),content:Text(body),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Confirm'))])))==true;
  List<CreativeBoardData> children(String? parent)=>store.boards.where((b)=>b.parent==parent).toList();
  void rememberBoardView(){final id=active;if(id==null)return;widget.vault.setPreference('boardView-$id',[origin.dx,origin.dy,zoom]);}
  String? _recoverInitialView;
  void restoreBoardView(String id){final data=widget.vault.preferences['boardView-$id'];if(data is List&&data.length==3&&data.every((v)=>v is num&&v.isFinite)&&(data[2] as num)>0){origin=Offset((data[0] as num).toDouble(),(data[1] as num).toDouble());zoom=(data[2] as num).toDouble().clamp(.08,6.0).toDouble();_recoverInitialView=null;}else{origin=const Offset(20,20);zoom=1;_recoverInitialView=id;}}
  void recoverInitialView(CreativeBoardData b){if(_recoverInitialView!=b.id||viewport.isEmpty)return;_recoverInitialView=null;final index=spatial(b);final view=Rect.fromPoints(world(Offset.zero),world(Offset(viewport.width,viewport.height)));if(index.ordered.isNotEmpty&&index.query(view).isEmpty){WidgetsBinding.instance.addPostFrameCallback((_){if(mounted&&active==b.id&&!pinching&&fingers.isEmpty&&rawPen==null&&!nativeBusy)fit();});}}
  void open(CreativeBoardData b){_wheelCamera.cancel();rememberBoardView();setState((){if(b.folder){folder=b.id;active=null;}else{active=b.id;folder=b.parent;restoreBoardView(b.id);}selected.clear();connectFrom=null;shotsView=false;});loadImages();}
  Future<void> create(bool isFolder,{bool nested=false})async{final parent=nested?active:folder;final name=await prompt(isFolder?'New folder':'New board');if(name==null||name.isEmpty||!mounted)return;
    CreativeBoardData? b;mutate((){b=store.create(name,parent:parent,folder:isFolder);if(nested&&board!=null){final c=addCard('Board',name);c.target=b!.id;}});if(!nested)open(b!);
  }
  CreativeCard addCard(String kind,String title,{Offset? at}){
    final loc=at??world(Offset(viewport.width*.45,viewport.height*.42));
    var pos=snap?creativeSnap(loc,24):loc;if(at==null){for(var i=0;i<100&&board!.cards.any((c)=>c.rect.overlaps(Rect.fromLTWH(pos.dx,pos.dy,210,215)));i++){pos+=const Offset(240,0);}}
    final r=Rect.fromLTWH(pos.dx,pos.dy,kind=='Swatch'?132:kind=='Equipment'?120:210,kind=='Shot'?215:kind=='Image'?180:kind=='Equipment'?100:kind=='Swatch'?82:120);
    final c=CreativeCard(store.id(),kind,title,r,color:scheme.primary.toARGB32(),followAccent:kind!='Swatch');board!.cards.add(c);selected..clear()..add(c.id);return c;
  }
  Future<void> boardMenu(CreativeBoardData b,String v)async{
    if(v=='rename'){final name=await prompt('Rename',b.name);if(name!=null&&name.isNotEmpty&&mounted)mutate(()=>b.name=name);}
    if(v=='move'){
      final destinations=store.boards.where((x)=>x.folder&&store.canMove(b.id,x.id)).toList();
      final dest=await showDialog<String>(context:context,builder:(ctx)=>LunaSimpleDialog(title:const Text('Move to folder'),children:[SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,''),child:const Text('Workspace root')),for(final d in destinations)SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,d.id),child:Text(breadcrumb(d)))]));
      if(dest!=null&&mounted)mutate(()=>b.parent=dest.isEmpty?null:dest);
    }
    if(v=='delete'&&await confirm('Delete ${b.name}?','This removes this board or folder and its nested contents. Undo is available during this session. Attachments are retained locally.')&&mounted){mutate((){final ids={b.id};bool more=true;while(more){more=false;for(final x in store.boards){if(ids.contains(x.parent)&&ids.add(x.id))more=true;}}store.boards.removeWhere((x)=>ids.contains(x.id));for(final x in store.boards){final links=x.cards.where((c)=>ids.contains(c.target)).map((c)=>c.id).toSet();x.remove(links);}if(ids.contains(active))active=null;if(ids.contains(folder))folder=b.parent;selected.clear();});}
  }
  String breadcrumb(CreativeBoardData b){final names=[b.name],seen={b.id};var id=b.parent;while(id!=null&&seen.add(id)){final x=store.board(id);if(x==null)break;names.insert(0,x.name);id=x.parent;}return names.join(' / ');}

  File assetFile(String asset)=>File(p.join(directory.path,'assets-v25',assetDigest(asset)??'missing',p.basename(asset)));
  Future<File> ensureAsset(String name)async{final f=assetFile(name);if(!await f.exists()){final data=assets[name];if(data==null)throw StateError('Attachment missing');await f.parent.create(recursive:true);await f.writeAsBytes(base64Decode(data),flush:true);}return f;}
  Future<void> loadImages()async{
    final b=board;if(b==null)return;
    final visible=Rect.fromPoints(world(Offset.zero),world(Offset(viewport.width,viewport.height))).inflate(200/zoom);
    final cards=spatial(b).query(visible);
    var loaded=0;
    for(final c in cards){
      if(!mounted||board!=b)break;
      final a=c.asset;
      if(a==null||(c.kind!='Image'&&c.kind!='Shot'&&c.kind!='Reference'))continue;
      final pixels=c.rect.width*zoom*MediaQuery.devicePixelRatioOf(context);
      final tier=pixels<=256?256:pixels<=512?512:pixels<=1024?1024:2048;
      if(images.containsKey(a)&&(decodedImageTiers[a]??0)>=tier)continue;
      if(!loadingImages.add(a))continue;
      try{
        // 800px thumbnails plus a bounded cache limit decode & GPU pressure
        // on midrange tablets while keeping board detail legible at normal zoom.
        final codec=await ui.instantiateImageCodec(
          await (await ensureAsset(a)).readAsBytes(),targetWidth:tier,allowUpscaling:false);
        try{
          final frame=await codec.getNextFrame();
          if(!mounted||board!=b){frame.image.dispose();break;}
          b.renderRevision.invalidate();
          if(identical(_spatial?.board,b))_spatial!.indexedRevision=b.renderRevision.value;
          final bytes=frame.image.width*frame.image.height*4;
          while(images.isNotEmpty&&images.values.fold<int>(0,(n,i)=>n+i.width*i.height*4)+bytes>32*1024*1024){
            final discarded=images.keys.first;images.remove(discarded)?.dispose();decodedImageTiers.remove(discarded);
          }
          images.remove(a)?.dispose();images[a]=frame.image;decodedImageTiers[a]=tier;
          loaded++;
          // Batch UI repaints: 20 visible images should not trigger 20
          // full board paints while their thumbnails are being decoded.
          if(loaded%3==0)cameraState((){});
        }finally{codec.dispose();}
      }catch(_){/* Keep the original attachment available on disk. */}
      finally{loadingImages.remove(a);}
    }
    if(loaded%3!=0&&mounted&&board==b)cameraState((){});
  }
  Future<void> importAsset(String kind,{CreativeCard? existing,String? droppedPath,Uint8List? clipboardBytes})async{if(busy)return;setState(()=>busy=true);final boardId=active;PlatformFile? file;try{final picked=droppedPath==null&&clipboardBytes==null?await FilePicker.platform.pickFiles(type:FileType.any,withData:false):null;file=clipboardBytes!=null?PlatformFile(name:clipboardBytes.length>=2&&clipboardBytes[0]==66&&clipboardBytes[1]==77?'Clipboard.bmp':'Clipboard.png',size:clipboardBytes.length):droppedPath==null?picked?.files.single:PlatformFile(name:File(droppedPath).uri.pathSegments.last,path:droppedPath,size:await File(droppedPath).length());if(file==null||(file.path==null&&clipboardBytes==null)||!mounted||active!=boardId)return;if(file.size>64*1024*1024)throw const FormatException('Attachment exceeds 64 MiB');var bytes=clipboardBytes??await File(file.path!).readAsBytes();if(bytes.isEmpty||bytes.length>64*1024*1024)throw const FormatException('Attachment is empty or exceeds 64 MiB');var ext=p.extension(file.name).replaceAll(RegExp(r'[^a-zA-Z0-9.]'),'');if(kind=='Image'||kind=='Reference'){if(!mounted||active!=boardId)return;final cropped=await cropPhoto(context,bytes);if(cropped==null||!mounted||active!=boardId)return;if(!identical(cropped,bytes))ext='.png';bytes=cropped;}final name='${DateTime.now().microsecondsSinceEpoch}-${store.serial}$ext';assets[name]=base64Encode(bytes);final dest=assetFile(name);await dest.parent.create(recursive:true);await dest.writeAsBytes(bytes,flush:true);if(!mounted||active!=boardId)return;
    mutate((){final c=existing??addCard(kind,file!.name);c.asset=name;if(existing==null)c.body=file!.name;});unawaited(loadImages());
  }catch(e){notify('Import failed: $e');}finally{if(mounted)setState(()=>busy=false);}}
  Future<void> openAsset(CreativeCard c)async{if(c.asset==null)return;try{final f=await ensureAsset(c.asset!);await OpenFilex.open(f.path);}catch(e){notify('Cannot open attachment: $e');}}
  Future<void> editCard(CreativeCard c)async{if(isBoardLocked(c)){await offerUnlock(c);return;}
    final title=TextEditingController(text:c.title),body=TextEditingController(text:c.body);
    final fields={for(final key in shotFields)key:TextEditingController(text:c.fields[key]??'')};
    bool done=c.done,followAccent=c.followAccent;int color=c.color;double angle=c.angle;String? target=c.target;
    try{final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh)=>LunaAlertDialog(title:Text('Edit ${c.kind.toLowerCase()}'),content:SizedBox(width:420,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:title,decoration:const InputDecoration(labelText:'Title')),TextField(controller:body,maxLines:3,decoration:InputDecoration(labelText:c.kind=='Checklist'?'One task per line':'Notes / description')),
      if(c.kind=='Shot')...[if(store.presets.isNotEmpty)LunaMenuButton<String>(tooltip:'Apply preset',onSelected:(v)=>refresh((){for(final e in store.presets[v]!.entries){fields[e.key]?.text=e.value;}}),itemBuilder:(_)=>[for(final k in store.presets.keys)PopupMenuItem(value:k,child:Text(k))],child:const ListTile(title:Text('Apply camera preset'),trailing:Icon(Icons.expand_more))),for(final e in fields.entries)TextField(controller:e.value,decoration:InputDecoration(labelText:e.key)),CheckboxListTile(title:const Text('Captured'),value:done,onChanged:(v)=>refresh(()=>done=v??false))],
      if(c.kind=='Equipment')...[Text('Direction: ${angle.round()}°'),Slider(value:angle,min:0,max:360,onChanged:(v)=>refresh(()=>angle=v))],
      if(c.kind=='Board')LunaChoiceMenu<String>(isExpanded:true,hint:'Choose board',value:store.board(target??'')!=null&&target!=active&&store.board(target!)?.folder==false ? target : null,decoration:const InputDecoration(labelText:'Linked board'),items:[for(final b in store.boards.where((b)=>!b.folder&&b.id!=active))DropdownMenuItem(value:b.id,child:Text(b.name,overflow:TextOverflow.ellipsis))],onChanged:(v)=>refresh(()=>target=v)),
      if(c.kind!='Ink'&&c.kind!='Swatch')SwitchListTile(title:const Text('Follow app accent'),value:followAccent,onChanged:(v)=>refresh(()=>followAccent=v)),Wrap(spacing:6,children:[for(final a in [0xffe5dcfb,0xffffe5b4,0xffcce8df,0xffd9e7fb,0xfff4cfd9,0xffe5e7eb,0xff3d4656,0xffdf916b])IconButton(tooltip:'Color',onPressed:()=>refresh((){color=a;followAccent=false;}),icon:Icon(color==a?Icons.check_circle:Icons.circle,color:Color(a)))])]))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Save'))])));
      if(ok==true&&mounted){mutate((){c.title=title.text;c.body=body.text;c.done=done;c.color=color;c.followAccent=followAccent;c.angle=angle;c.target=target;if(c.kind=='Shot'){c.fields..clear()..addAll({for(final e in fields.entries)if(e.value.text.isNotEmpty)e.key:e.value.text});}});}
    }finally{title.dispose();body.dispose();for(final x in fields.values)x.dispose();}
  }
  Future<void> savePreset(CreativeCard c)async{final name=await prompt('Save shot preset');if(name!=null&&name.isNotEmpty&&mounted)mutate(()=>store.presets[name]=Map.of(c.fields));}
  Future<void> saveTemplate()async{final b=board;if(b==null)return;final name=await prompt('Save board as template',b.name);if(name!=null&&name.isNotEmpty&&mounted)mutate(()=>store.templates[name]=store.templateSnapshot(b));}
  Future<void> templatePicker()async{final b=board;if(b==null)return;final name=await showDialog<String>(context:context,builder:(ctx)=>LunaSimpleDialog(title:const Text('Insert template'),children:[for(final n in templateNames)SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,'built:$n'),child:Text(n)),for(final n in store.templates.keys)SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,'custom:$n'),child:Text('$n (custom)'))]));if(name==null||!mounted||board!=b)return;mutate((){if(name.startsWith('custom:')){store.applyTemplate(b,store.templates[name.substring(7)]!);return;}seed(name.substring(6));});fit();loadImages();}
  void seed(String name){final b=board!;final x=b.cards.isEmpty?0.0:b.bounds(b.cards).right+50;CreativeCard make(String k,String t,double dx,double y,{String body=''}){final c=addCard(k,t,at:Offset(x+dx,y));c.body=body;return c;}
    switch(name){
      case 'Film production':for(final (i,n) in ['Moodboard','Scenes & shots','Location scouting','Equipment'].indexed){final sub=store.create(n,parent:b.id);final c=make('Board',n,i%2*250.0,i~/2*170.0);c.target=sub.id;}break;
      case 'Moodboard':make('Note','Visual direction',0,0,body:'Lighting, texture and mood');for(var i=0;i<3;i++)make('Swatch','Color ${i+1}',i*150.0,160).color=[0xffdf916b,0xff788b76,0xff3d4656][i];make('Reference','Reference image',260,0);break;
      case 'Storyboard':for(var i=0;i<3;i++){final c=make('Shot','Shot ${i+1}',i*250.0,0);if(i>0)b.connect(b.cards[b.cards.length-2].id,c.id);}break;
      case 'Lighting plan':make('Equipment','Subject',170,145);make('Equipment','Camera',170,320);make('Equipment','Key light',0,20).angle=315;make('Equipment','Fill light',350,20).angle=45;break;
      case 'Mind map':final c=make('Note','Central idea',250,140);for(final (i,n) in ['Idea A','Idea B','Idea C'].indexed){final k=make('Note',n,i*250.0,0);b.connect(c.id,k.id);}break;
      case 'Photography shoot':make('Shot','Portrait',0,0);make('Reference','Pose reference',250,0);make('Checklist','Equipment',500,0,body:'Camera\nLenses\nBatteries\nMemory cards');break;
      case 'Project planner':for(final (i,n) in ['To do','In progress','Done'].indexed){make('Column',n,i*250.0,0);}break;
    }selected.clear();
  }
  Offset world(Offset screen)=>(screen-origin)/zoom;
  Offset screen(Offset pt)=>pt*zoom+origin;
  void zoomBy(double k){_wheelCamera.cancel();SettledTiles.zoomInteraction(k<1);final center=Offset(viewport.width/2,viewport.height/2),w=world(center);cameraState((){zoom=(zoom*k).clamp(.08,6.0).toDouble();origin=center-w*zoom;});unawaited(loadImages());}
  void fit({bool onlySelected=false}){final b=board;if(b==null)return;final items=b.visible.where((c)=>!onlySelected||selected.contains(c.id));final r=b.bounds(items).inflate(36);cameraState((){zoom=math.min(viewport.width/math.max(1,r.width),viewport.height/math.max(1,r.height)).clamp(.08,3.0).toDouble();origin=Offset(viewport.width/2,viewport.height/2)-r.center*zoom;});unawaited(loadImages());}
  CreativeCard? hit(Offset w){final b=board!;final candidates=spatial(b).query(Rect.fromCircle(center:w,radius:math.max(1.0,4/zoom)));for(final c in candidates.reversed){if(!c.container&&b.visualRect(c).inflate(4/zoom).contains(w))return c;}for(final c in candidates.reversed){if(c.container&&b.visualRect(c).contains(w))return c;}return null;}
  CreativeCard? hitInk(Offset w){final b=board;if(b==null)return null;for(final c in spatial(b).query(Rect.fromCircle(center:w,radius:math.max(1.0,8/zoom))).reversed){if(c.kind!='Ink')continue;final radius=8/zoom+(double.tryParse(c.fields['width']??'')??3)/2;if(!c.rect.inflate(radius).contains(w))continue;final pts=c.points.map((p)=>Offset(c.rect.left+p.dx*c.rect.width,c.rect.top+p.dy*c.rect.height)).toList();if(pts.isNotEmpty&&(pts.first-w).distance<=radius)return c;for(var i=1;i<pts.length;i++){final a=pts[i-1],d=pts[i]-a;final len=d.distanceSquared;if(len==0)continue;final t=(((w-a).dx*d.dx+(w-a).dy*d.dy)/len).clamp(0.0,1.0).toDouble();if((w-a-d*t).distance<=radius)return c;}}return null;}
  // Area erasing clips vector ink into independent surviving fragments.
  // Coordinates and per-sample pressure are retained; other cards are untouched.
  bool eraseInkArea(Offset center) {
    final b=board;if(b==null)return false;
    final changes=<CreativeCard, List<CreativeCard>>{};
    for(final c in b.cards.where((c)=>c.kind=='Ink').toList()){
      final radius=math.max(2.0, inkWidth/2)+
          (double.tryParse(c.fields['width']??'')??3)/2;
      if(!c.rect.inflate(radius).contains(center))continue;
      final pts=[for(final pt in c.points) Offset(c.rect.left+pt.dx*c.rect.width,c.rect.top+pt.dy*c.rect.height)];
      if(pts.isEmpty)continue;
      final pressures=c.fields['pressure']?.split(',').map((v)=>double.tryParse(v)??1.0).toList()??<double>[];
      final runs=<List<(Offset,double)>>[];
      var run=<(Offset,double)>[];
      var touched=false;
      void flush(){if(run.isNotEmpty){runs.add(run);run=<(Offset,double)>[];}}
      // Resample long segments so an eraser crossing between stored points
      // cannot leave an unerased bridge. Keep pressure interpolation smooth.
      for(var i=0;i<pts.length;i++){
        final a=pts[i],pa=i<pressures.length?pressures[i]:1.0;
        final prev=i==0?a:pts[i-1];
        final pp=i==0?pa:(i-1<pressures.length?pressures[i-1]:1.0);
        final steps=i==0?1:math.max(1,((a-prev).distance/math.max(.75,radius/3)).ceil());
        for(var j=i==0?0:1;j<=steps;j++){
          final t=j/steps,point=Offset.lerp(prev,a,t)!,pressure=pp+(pa-pp)*t;
          if((point-center).distance<=radius){touched=true;flush();}
          else {run.add((point,pressure));}
        }
      }
      flush();if(!touched)continue;
      final fragments=<CreativeCard>[];
      for(final segment in runs){
        if(segment.isEmpty)continue;
        var left=segment.first.$1.dx,right=left,top=segment.first.$1.dy,bottom=top;
        for(final item in segment){left=math.min(left,item.$1.dx);right=math.max(right,item.$1.dx);top=math.min(top,item.$1.dy);bottom=math.max(bottom,item.$1.dy);}
        final r=Rect.fromLTRB(left-2,top-2,right+2,bottom+2);
        fragments.add(CreativeCard(store.id(),'Ink',c.title,r,color:c.color,
          fields:{...c.fields,'pressure':segment.map((v)=>v.$2.toStringAsFixed(3)).join(',')},
          points:[for(final v in segment) Offset((v.$1.dx-r.left)/r.width,(v.$1.dy-r.top)/r.height)]));
      }
      changes[c]=fragments;
    }
    if(changes.isEmpty)return false;
    if(!recorded){remember();recorded=true;}
    modelState((){for(final entry in changes.entries){final index=b.cards.indexOf(entry.key);if(index<0)continue;b.cards..removeAt(index)..insertAll(index,entry.value);}});
    clearBoardInk();return true;
  }
  void eraseBoardAt(Offset point){
    if(selectedBoardPen=='area'){eraseInkArea(point);return;}
    final c=hitInk(point);if(c==null)return;
    if(!recorded){remember();recorded=true;}
    modelState(()=>board?.remove({c.id}));
  }
  Rect? get selectionBounds{final b=board;if(b==null||selected.isEmpty)return null;return b.bounds(b.visible.where((c)=>selected.contains(c.id)));}
  void tap(TapUpDetails d){if(ignoreGesture||pinching||tool=='Pen'||tool=='Change Style')return;final b=board;if(b==null)return;final w=world(d.localPosition),c=hit(w);
    if(tool=='Connect'){setState((){selected.clear();if(c!=null)selected.add(c.id);});return;}
    if(tool=='Erase'){recorded=false;eraseBoardAt(w);if(recorded){recorded=false;commitHistory();save();}return;}
    if(tool=='Pen'){mutate(()=>b.cards.add(CreativeCard(store.id(),'Ink','Ink',Rect.fromCenter(center:w,width:4,height:4),color:(ink??scheme.primary).toARGB32(),fields:{'width':'$inkWidth','pressure':currentPressure.toString(),'tool':selectedBoardPen},points:[const Offset(.5,.5)])));return;}
    if(tool=='Lasso'){if(c==null)setState(()=>selected.clear());return;}if(tool!='Select')return;
    final already=c!=null&&selected.contains(c.id);setState((){showBoardToolsOnPhone=false;if(c==null){selected.clear();}else if(multi){if(!selected.add(c.id))selected.remove(c.id);}else{selected..clear()..add(c.id);}});if(already&&c.kind!='Ink'&&c.kind!='Swatch'&&!isBoardLocked(c))unawaited(editCard(c));
  }
  void start(ScaleStartDetails d){if(ignoreGesture||pinching||tool=='Pen'||tool=='Change Style')return;final b=board;if(b==null)return;gesturePoint=d.localFocalPoint;anchor=world(gesturePoint);startZoom=zoom;recorded=false;original={};lassoEnd=null;stroke.clear();strokePressure.clear();
    if(d.pointerCount>1||tool=='Pan'){action='pan';return;}
    if(tool=='Pen'){ink??=scheme.primary;action='draw';stroke.add(anchor);strokePressure.add(currentPressure);setState((){});return;}
    if(tool=='Lasso'){final picked=hit(anchor);if(picked!=null&&selected.contains(picked.id)&&!selectionIsLocked){action=selectionIsLocked?'pan':'move';for(final id in b.expandedSelection(selected)){final item=b.card(id);if(item!=null&&!isBoardLocked(item))original[id]=item.rect;}return;}if(selected.isNotEmpty)setState(()=>selected.clear());action='lasso';lassoEnd=anchor;lassoPath..clear()..add(anchor);setState((){});return;}
    final c=hit(anchor);
    if(tool=='Erase'){action='erase';eraseBoardAt(anchor);return;}
    if(tool=='Connect'){if(c==null){action='pan';setState(()=>selected.clear());return;}setState((){selected..clear()..add(c.id);});action=selectionIsLocked?'pan':'move';for(final id in b.expandedSelection(selected)){final item=b.card(id);if(item!=null&&!isBoardLocked(item))original[id]=item.rect;}return;}
    final bounds=selectionBounds;
    if(bounds!=null&&selected.length==1&&!selectionIsLocked&&(screen(bounds.bottomRight)-gesturePoint).distance<23){action='resize';final id=selected.first;original[id]=b.card(id)!.rect;return;}
    if(c==null){action='pan';setState(()=>selected.clear());return;}
    setState((){if(multi){selected.add(c.id);}else if(!selected.contains(c.id)){selected..clear()..add(c.id);}});
    action=selectionIsLocked?'pan':'move';for(final id in b.expandedSelection(selected)){final item=b.card(id);if(item!=null&&!isBoardLocked(item))original[id]=item.rect;}
  }
  Offset aligned(Offset delta){if(original.isEmpty)return delta;final first=original.values.first;var result=delta;if(snap)result=creativeSnap(first.topLeft+delta,24)-first.topLeft;
    if(!snap)return result;
    final r=first.shift(result);double? dx,dy;final tolerance=7/zoom;
    // Snap only to currently visible objects. Off-screen cards should neither
    // slow down drag gestures nor pull objects toward invisible guides.
    final snapViewport=Rect.fromPoints(world(Offset.zero),world(Offset(viewport.width,viewport.height))).inflate(60/zoom);
    for(final c in spatial(board!).query(snapViewport)){if(original.containsKey(c.id)||c.container||!snapViewport.overlaps(c.rect))continue;for(final a in [r.left,r.center.dx,r.right]){for(final b in [c.rect.left,c.rect.center.dx,c.rect.right]){final diff=b-a;if(diff.abs()<tolerance&&(dx==null||diff.abs()<dx.abs()))dx=diff;}}for(final a in [r.top,r.center.dy,r.bottom]){for(final b in [c.rect.top,c.rect.center.dy,c.rect.bottom]){final diff=b-a;if(diff.abs()<tolerance&&(dy==null||diff.abs()<dy.abs()))dy=diff;}}}return result+Offset(dx??0,dy??0);
  }
  void update(ScaleUpdateDetails d){SettledTiles.interaction();if(ignoreGesture||pinching||tool=='Pen'||tool=='Change Style')return;final b=board;if(b==null)return;
    if(d.pointerCount>1){if(action!='pan'){if(recorded){cancelHistory();recorded=false;}stroke.clear();strokePressure.clear();lassoEnd=null;anchor=world(d.localFocalPoint);startZoom=zoom/math.max(.001,d.scale);action='pan';}final next=(startZoom*d.scale).clamp(.08,6.0).toDouble();if((next-zoom).abs()>1e-6)SettledTiles.zoomInteraction(next<zoom);cameraState((){zoom=next;origin=d.localFocalPoint-anchor*zoom;});return;}
    if(action=='pan'){cameraState(()=>origin=d.localFocalPoint-anchor*zoom);return;}
    final w=world(d.localFocalPoint),delta=w-anchor;
    if(action=='erase'){eraseBoardAt(w);return;}
    if(action=='draw'){if(stroke.isEmpty||stroke.last!=w){stroke.add(w);strokePressure.add(currentPressure);activeInkRepaint.value++;}return;}
    if(action=='lasso'){setState((){lassoEnd=w;if(lassoMode=='freehand')lassoPath.add(w);});return;}
    if(action!='move'&&action!='resize'||original.isEmpty)return;
    if(!recorded){if(delta.distance*zoom<3)return;remember();recorded=true;}
    modelState((){if(action=='move'){final shift=aligned(delta);for(final e in original.entries)b.card(e.key)?.rect=e.value.shift(shift);}else{final e=original.entries.first,r=e.value;final end=snap?creativeSnap(r.bottomRight+delta,24):r.bottomRight+delta;b.card(e.key)?.rect=Rect.fromLTWH(r.left,r.top,math.max(40.0,end.dx-r.left),math.max(32.0,end.dy-r.top));}});
  }
  void finish({bool repaint=true}){clearBoardStyle();rawPen=null;widget.vault.inkInProgress=false;final b=board;bool changed=recorded;final wasDraw=action=='draw';if(b!=null&&wasDraw&&stroke.isNotEmpty){if(selectedBoardPen!='highlighter'&&DateTime.now().difference(lastInkMotion).inMilliseconds>=500){final result=lunaRecognizeHeldStroke(stroke);if(result!=null){liveBoardCache.clear();stroke..clear()..addAll(result.points);strokePressure..clear()..addAll(List<double>.filled(stroke.length,1));}}final r=Rect.fromPoints(stroke.first,stroke.first);var bounds=r;for(final w in stroke)bounds=bounds.expandToInclude(Rect.fromPoints(w,w));bounds=bounds.inflate(2);if(bounds.width<4||bounds.height<4)bounds=bounds.inflate(3);final pts=[for(final w in stroke)Offset((w.dx-bounds.left)/bounds.width,(w.dy-bounds.top)/bounds.height)];final card=CreativeCard(store.id(),'Ink','Ink',bounds,color:(ink??const Color(0xffdcb12c)).toARGB32(),fields:{'width':'$inkWidth','pressure':encodedPressure,'tool':selectedBoardPen,'pressureWidth':'${widget.vault.preferences['stylusPressure']!=false}','brushVersion':'2'},points:pts);appendIndexedInk(b,card);history.recordAppend(b.id,card);changed=true;}
    if(b!=null&&action=='lasso'&&lassoEnd!=null){selected.clear();if(lassoMode=='rectangle'||lassoPath.length<3){final r=Rect.fromPoints(anchor,lassoEnd!);selected.addAll(spatial(b).query(r).where((c)=>r.overlaps(b.visualRect(c))).map((c)=>c.id));}else{final path=Path()..addPolygon(lassoPath,true);for(final c in spatial(b).query(path.getBounds())){final r=b.visualRect(c);if(path.contains(r.center)||[r.topLeft,r.topRight,r.bottomLeft,r.bottomRight].any(path.contains))selected.add(c.id);}}showBoardToolsOnPhone=false;}
    if(recorded)commitHistory();action=null;stroke.clear();strokePressure.clear();liveBoardCache.clear();lassoEnd=null;lassoPath.clear();recorded=false;original.clear();if(changed){if(wasDraw&&repaint){inkSave?.cancel();inkSave=Timer(const Duration(milliseconds:1200),saveInkWhenIdle);}else{save();}}if(repaint&&mounted){if(wasDraw)cameraState((){penTrayMinimized=true;});else setState((){});}
  }
  void group(){final b=board;if(b==null||selected.length<2)return;mutate((){final ids=b.expandedSelection(selected);final roots=b.cards.where((c)=>ids.contains(c.id)&&!ids.contains(c.parent)).toList();final bounds=b.bounds(roots).inflate(18);final c=CreativeCard(store.id(),'Group','Group',Rect.fromLTRB(bounds.left,bounds.top-30,bounds.right,bounds.bottom));b.cards.insert(0,c);for(final child in roots)child.parent=c.id;selected..clear()..add(c.id);});}
  void ungroup(CreativeCard c){mutate((){board!.remove({c.id});selected.clear();});}
  Future<void> placeInGroup()async{final b=board;if(b==null||selected.isEmpty)return;final ids=b.expandedSelection(selected);final groups=b.cards.where((c)=>c.container&&!ids.contains(c.id)).toList();
    final group=await showDialog<String>(context:context,builder:(ctx)=>LunaSimpleDialog(title:const Text('Move selection into group or column'),children:[SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,''),child:const Text('Remove from group')),for(final g in groups)SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,g.id),child:Text(g.title))]));
    if(group==null||!mounted||board!=b)return;mutate((){final roots=b.cards.where((c)=>selected.contains(c.id)&&!ids.contains(c.parent)).toList();for(final c in roots)c.parent=group.isEmpty?null:group;if(group.isNotEmpty){final g=b.card(group)!;if(g.collapsed)g.collapsed=false;final children=b.cards.where((c)=>c.parent==group).toList();if(g.kind=='Column'){var y=g.rect.top+48;var maxWidth=g.rect.width;for(final c in children){final delta=Offset(g.rect.left+12,y)-c.rect.topLeft;for(final id in b.expandedSelection({c.id})){final item=b.card(id)!;item.rect=item.rect.shift(delta);}y+=c.rect.height+12;maxWidth=math.max(maxWidth,c.rect.width+24);}g.rect=Rect.fromLTWH(g.rect.left,g.rect.top,maxWidth,math.max(g.rect.height,y-g.rect.top));}else{g.rect=g.rect.expandToInclude(b.bounds(children).inflate(12));}}});
  }
  Future<void> nestedBoards()async{final b=board;if(b==null)return;final list=children(b.id).where((child)=>!child.folder).toList();final id=await showDialog<String>(context:context,builder:(ctx)=>LunaSimpleDialog(title:const Text('Nested boards'),children:[if(list.isEmpty)const Padding(padding:EdgeInsets.all(16),child:Text('No nested boards')),for(final child in list)SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,child.id),child:Text(child.name))]));if(id!=null&&mounted&&store.board(id)!=null)open(store.board(id)!);}

  Future<void> removeSelection()async{final b=board;if(b==null||selected.isEmpty)return;final targets=b.cards.where((c)=>selected.contains(c.id)&&c.kind=='Board'&&c.target!=null&&store.board(c.target!)?.parent==b.id).map((c)=>c.target!).toSet();if(targets.isNotEmpty&&!await confirm('Delete nested boards?','The selected nested boards and their contents will move to Recently deleted.'))return;if(!mounted||board!=b)return;mutate((){final ids={...targets};bool more=true;while(more){more=false;for(final child in store.boards){if(ids.contains(child.parent)&&ids.add(child.id))more=true;}}store.boards.removeWhere((x)=>ids.contains(x.id));for(final x in store.boards){x.remove(x.cards.where((c)=>ids.contains(c.target)).map((c)=>c.id).toSet());}b.remove(Set.of(selected));selected.clear();connectFrom=null;});}
  Future<void> export(String format)async{final b=board;if(b==null||busy)return;setState(()=>busy=true);final exportImages=<String,ui.Image>{};try{Uint8List bytes;
    if(format=='checklist'){final shots=b.cards.where((c)=>c.kind=='Shot').toList();final doc=pw.Document();doc.addPage(pw.MultiPage(pageFormat:PdfPageFormat.a4,build:(_)=>[pw.Text('${b.name} - Shot checklist',style:pw.TextStyle(fontSize:22)),pw.SizedBox(height:12),for(final c in shots)pw.Padding(padding:const pw.EdgeInsets.only(bottom:10),child:pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.start,children:[pw.Text('[${c.done?'X':' '}] ${c.title}'),pw.Text(c.fields.entries.map((e)=>'${e.key}: ${e.value}').join(' | '),style:pw.TextStyle(fontSize:9)),pw.Text(c.body,style:pw.TextStyle(fontSize:10))]))]));bytes=await doc.save();}
    else{final items=b.visible.where((c)=>selected.isEmpty||selected.contains(c.id)||b.expandedSelection(selected).contains(c.id)).toList();int imageBytes=0;for(final c in items){final a=c.asset;if(a==null||!['Image','Reference','Shot'].contains(c.kind)||exportImages.containsKey(a))continue;final codec=await ui.instantiateImageCodec(await (await ensureAsset(a)).readAsBytes(),targetWidth:800,allowUpscaling:false);try{final frame=await codec.getNextFrame();imageBytes+=frame.image.width*frame.image.height*4;if(imageBytes>64*1024*1024){frame.image.dispose();throw StateError('Board image export exceeds 64 MiB decoded-image budget; select a smaller section');}exportImages[a]=frame.image;}finally{codec.dispose();}}if(!mounted)return;final r=b.bounds(items).inflate(50);final factor=math.min(2.0,math.min(4096/math.max(1,r.width),4096/math.max(1,r.height)));final width=math.max(1,(r.width*factor).ceil()),height=math.max(1,(r.height*factor).ceil());final recorder=ui.PictureRecorder();final canvas=Canvas(recorder);canvas.scale(factor);canvas.translate(-r.left,-r.top);canvas.drawRect(r,Paint()..color=Colors.white);_CreativePainter.drawContent(canvas,b,items,exportImages,Colors.black,scheme.primary);final picture=recorder.endRecording();final image=await picture.toImage(width,height);picture.dispose();try{final data=await image.toByteData(format:ui.ImageByteFormat.png);if(data==null)throw StateError('Cannot encode board');bytes=data.buffer.asUint8List(data.offsetInBytes,data.lengthInBytes);}finally{image.dispose();}if(format=='pdf'){final doc=pw.Document();final png=pw.MemoryImage(bytes);doc.addPage(pw.Page(pageFormat:PdfPageFormat.a4.landscape,build:(_)=>pw.Center(child:pw.Image(png,fit:pw.BoxFit.contain))));bytes=await doc.save();}}
    if(mounted)await saveNotesFile(fileName:'${b.name.replaceAll(RegExp(r'[^a-zA-Z0-9 _-]'),'_')}${format=='checklist'?'_checklist':''}.${format=='png'?'png':'pdf'}',bytes:bytes);
  }catch(e){notify('Export failed: $e');}finally{for(final i in exportImages.values)i.dispose();if(mounted)setState(()=>busy=false);}}
  Future<void> addMenu(String kind)async{if(kind=='Board'){await create(false,nested:true);return;}if(['Image','Reference','Audio','Video','File'].contains(kind)){await importAsset(kind);return;}
    if(kind=='Lighting'){mutate(()=>seed('Lighting plan'));fit();return;}
    mutate(()=>addCard(kind,kind=='Checklist'?'Checklist':kind=='Shot'?'New shot':kind=='Equipment'?'Light':kind));final c=board!.card(selected.first)!;await editCard(c);
  }
  Widget button(String label,IconData icon,VoidCallback? on)=>TextButton.icon(onPressed:on,icon:Icon(icon,size:22),label:Text(label));

  Widget shotList(CreativeBoardData b){
    final shots=b.cards.where((c)=>c.kind=='Shot').toList();
    final captured=shots.where((c)=>c.done).length;
    // Lazy rows: large production shot lists no longer create every tile
    // when only a handful of entries fit on screen.
    return ListView.builder(itemCount:shots.length+1,itemBuilder:(context,index){
      if(index==0)return ListTile(
        title:Text('$captured/${shots.length} captured'),
        trailing:TextButton.icon(onPressed:busy?null:()=>export('checklist'),
          icon:const Icon(Icons.print),label:const Text('Checklist PDF')));
      final c=shots[index-1];
      return CheckboxListTile(
        value:c.done,onChanged:(v)=>mutate(()=>c.done=v??false),
        title:Text(c.title),
        subtitle:Text(c.fields.entries.map((e)=>'${e.key}: ${e.value}').join(' · ')),
        secondary:IconButton(onPressed:()=>editCard(c),icon:const Icon(Icons.edit_outlined)));
    });
  }
  Widget boardHeaderHistory()=>Pill(radius:23,padding:const EdgeInsets.symmetric(horizontal:2,vertical:2),child:Row(mainAxisSize:MainAxisSize.min,children:[
    SizedBox(width:37,height:36,child:IconButton(tooltip:'Undo',onPressed:!history.canUndo(historyOwner)?null:()=>undoRedo(false),icon:const Icon(Icons.undo),padding:EdgeInsets.zero,iconSize:20)),
    SizedBox(width:37,height:36,child:IconButton(tooltip:'Redo',onPressed:!history.canRedo(historyOwner)?null:()=>undoRedo(true),icon:const Icon(Icons.redo),padding:EdgeInsets.zero,iconSize:20)),
  ]));
  Widget boardInkUtilities(CreativeBoardData b,Widget style,bool singleRow){
    final tools=<Widget>[for(final (name,icon) in [('Pan',Icons.pan_tool_outlined),('Lasso',Icons.gesture),('Connect',Icons.alt_route)])SizedBox.square(dimension:38,child:IconButton(tooltip:name,onPressed:()=>chooseTool(name),padding:EdgeInsets.zero,icon:Icon(icon,size:24,color:tool==name?scheme.primary:null))),style,SizedBox.square(dimension:38,child:LunaMenuButton<String>(padding:EdgeInsets.zero,icon:const Icon(Icons.add_circle_outline,size:24),tooltip:'Add to board',onSelected:addMenu,itemBuilder:(_)=>[for(final name in ['Note','Board','Shot','Image','Reference','Checklist','Column','Swatch','Audio','Video','File','Equipment','Lighting'])PopupMenuItem(value:name,child:Text(name))]))];
    return singleRow?Row(mainAxisSize:MainAxisSize.min,children:tools):Column(mainAxisSize:MainAxisSize.min,children:[Row(mainAxisSize:MainAxisSize.min,children:tools.take(3).toList()),Row(mainAxisSize:MainAxisSize.min,children:tools.skip(3).toList())]);
  }
  Widget toolbar(CreativeBoardData b,{bool embedded=false})=>embedded?Column(mainAxisSize:MainAxisSize.min,children:[for(final row in [[('Pan',Icons.pan_tool_outlined),('Lasso',Icons.gesture)],[('Connect',Icons.alt_route)]])Row(mainAxisSize:MainAxisSize.min,children:[for(final (name,icon) in row)SizedBox.square(dimension:38,child:IconButton(tooltip:name,onPressed:()=>chooseTool(name),padding:EdgeInsets.zero,iconSize:24,icon:Icon(icon,color:tool==name?scheme.primary:null))),if(row.length==1)SizedBox.square(dimension:38,child:LunaMenuButton<String>(padding:EdgeInsets.zero,icon:const Icon(Icons.add_circle_outline,size:24),tooltip:'Add to board',onSelected:addMenu,itemBuilder:(_)=>[for(final name in ['Note','Board','Shot','Image','Reference','Checklist','Column','Swatch','Audio','Video','File','Equipment','Lighting'])PopupMenuItem(value:name,child:Text(name))]))])]):SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(mainAxisSize:MainAxisSize.min,children:[
    for(final (name,icon) in [('Select',Icons.mouse_outlined),('Pan',Icons.pan_tool_outlined),('Lasso',Icons.gesture),('Connect',Icons.alt_route)])
      IconButton(tooltip:name,onPressed:()=>chooseTool(name),constraints:const BoxConstraints.tightFor(width:44,height:44),iconSize:24,style:IconButton.styleFrom(backgroundColor:tool==name?scheme.primary.withValues(alpha:.15):Colors.transparent),icon:Icon(icon,color:tool==name?scheme.primary:null)),
    if(tool=='Lasso'&&selected.isEmpty)LunaMenuButton<String>(icon:const Icon(Icons.arrow_drop_down),tooltip:'Lasso shape',onSelected:(choice)=>setState(()=>lassoMode=choice),itemBuilder:(_)=>[CheckedPopupMenuItem(value:'freehand',checked:lassoMode=='freehand',child:const Text('Freehand lasso')),CheckedPopupMenuItem(value:'rectangle',checked:lassoMode=='rectangle',child:const Text('Rectangle lasso'))]),
    const SizedBox(height:30,child:VerticalDivider(width:8)),
    LunaMenuButton<String>(icon:const Icon(Icons.add_circle_outline),tooltip:'Add to board',onSelected:addMenu,itemBuilder:(_)=>[for(final name in ['Note','Board','Shot','Image','Reference','Checklist','Column','Swatch','Audio','Video','File','Equipment','Lighting'])PopupMenuItem(value:name,child:Text(name))]),
  ]));
  Widget _selectionAction(String label,IconData icon,VoidCallback on){return Tooltip(message:label,child:InkWell(onTap:on,borderRadius:BorderRadius.circular(12),child:Container(width:58,height:56,padding:const EdgeInsets.all(4),alignment:Alignment.center,child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[Icon(icon,size:24,color:label=='Delete'?Colors.red.shade400:null),const SizedBox(height:3),Text(label,style:const TextStyle(fontSize:9),maxLines:1,overflow:TextOverflow.ellipsis)]))));}
  static final _boardClipboard=Expando<(String,List<Map<String,dynamic>>,List<List<String>>,Map<String,String>)>();
  Future<void> pasteWindowsBoard()async{
    final owner=board;if(owner==null)return;
    try{
      final payload=await readClipboardPayload();if(!mounted||board!=owner||busy||ModalRoute.of(context)?.isCurrent!=true)return;
      final shared=_boardClipboard[widget.vault];final rich=parseRichClipboard(payload?['html'] as String?);
      if(shared!=null&&rich?.token==shared.$1){copiedCards=shared.$2;copiedEdges=shared.$3;assets.addAll(shared.$4);pasteBoardSelection();unawaited(loadImages());return;}
      final image=payload?['image'];if(image is Uint8List){await importAsset('Image',clipboardBytes:image);return;}
      final text=payload?['text'] as String? ?? (await Clipboard.getData(Clipboard.kTextPlain))?.text;
      if(!mounted||board!=owner||text==null||text.trim().isEmpty||text.length>1024*1024)return;
      mutate(()=>addCard('Note',text.split('\n').first).body=text);
    }catch(e){if(mounted)notify('Paste failed: $e');}
  }
  Future<void> cutWindowsBoard()async{
    final owner=board,ids=Set<String>.of(selected);if(owner==null)return;
    // Cutting a link to an owned child must not delete the child's data.
    if(owner.cards.any((c)=>ids.contains(c.id)&&c.kind=='Board'&&c.target!=null&&store.board(c.target!)?.parent==owner.id)){notify('Use the board move action for nested boards.');return;}
    if(selectionIsLocked)return;
    if(await copyBoardSelection()&&mounted&&board==owner&&selected.length==ids.length&&selected.containsAll(ids))await removeSelection();
  }
  Future<bool> copyBoardSelection()async{
    final b=board;if(b==null||selected.isEmpty)return false;
    final ids=b.expandedSelection(selected);
    copiedCards=[for(final c in b.cards)if(ids.contains(c.id))Map<String,dynamic>.from(c.toJson())];
    copiedEdges=[for(final e in b.edges)if(e.length>=2&&ids.contains(e[0])&&ids.contains(e[1]))List<String>.of(e)];
    pasteCount=0;
    if(Platform.isWindows){final token=newId();final copiedAssets=<String,String>{for(final c in b.cards)if(ids.contains(c.id)&&c.asset!=null&&assets[c.asset]!=null)c.asset!:assets[c.asset]!};_boardClipboard[widget.vault]=(token,copiedCards,copiedEdges,copiedAssets);try{await writeRichClipboard('[Notes board objects]',Delta()..insert('[Notes board objects]'),token);}catch(e){if(mounted)notify('Clipboard copy failed: $e');return false;}}
    if(mounted)setState((){});
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Copied ${copiedCards.length} object${copiedCards.length==1?'':'s'}')));
    return true;
  }
  void pasteBoardSelection(){
    final b=board;if(b==null||copiedCards.isEmpty)return;
    final originals=[for(final raw in copiedCards)CreativeCard.fromJson(Map<String,dynamic>.from(raw))];
    final ids={for(final c in originals)c.id:store.id()};
    final shift=Offset(24.0*(pasteCount+1),24.0*(pasteCount+1));
    final pasted=<CreativeCard>[];
    mutate((){
      for(final c in originals){
        final raw=Map<String,dynamic>.from(c.toJson());
        raw['id']=ids[c.id];
        // Keep links only when their endpoints were copied as part of this selection.
        raw['parent']=ids[c.parent];
        // Copy as link: both cards open the same existing nested board.
        // Keep the original target; never clone the linked board contents.
        final r=c.rect.shift(shift);
        raw['rect']=[r.left,r.top,r.width,r.height];
        final clone=CreativeCard.fromJson(raw);
        b.cards.add(clone);pasted.add(clone);
      }
      for(final edge in copiedEdges){
        final from=ids[edge[0]],to=ids[edge[1]];
        if(from!=null&&to!=null)b.connect(from,to,fromSide:edge.length>2?edge[2]:null,toSide:edge.length>3?edge[3]:null);
      }
      selected..clear()..addAll(pasted.map((c)=>c.id));
      showBoardToolsOnPhone=false;
      pasteCount++;
    });
    clearBoardInk();
  }
  void cancelBoardCopy(){setState((){copiedCards=[];copiedEdges=[];pasteCount=0;});}
  bool isBoardLocked(CreativeCard c)=>c.fields['locked']=='true';
  bool get selectionIsLocked{final b=board;return b!=null&&selected.any((id){final c=b.card(id);return c!=null&&isBoardLocked(c);});}
  void toggleBoardLock(){final b=board;if(b==null||selected.isEmpty)return;final lock=!selectionIsLocked;
    mutate((){for(final id in b.expandedSelection(selected)){final c=b.card(id);if(c!=null){if(lock){c.fields['locked']='true';}else{c.fields.remove('locked');}}}if(lock)selected.clear();});
  }
  Future<void> offerUnlock(CreativeCard c)async{if(!isBoardLocked(c))return;
    final unlock=await showLunaSheet<bool>(context:context,builder:(ctx)=>SafeArea(child:ListTile(leading:const Icon(Icons.lock_open_outlined),title:const Text('Unlock object'),subtitle:Text(c.title),onTap:()=>Navigator.pop(ctx,true))));
    if(unlock==true&&mounted)mutate(()=>c.fields.remove('locked'));
  }

  Widget floatingPasteControl()=>Pill(radius:20,child:Row(mainAxisSize:MainAxisSize.min,children:[
    TextButton.icon(onPressed:pasteBoardSelection,icon:const Icon(Icons.content_paste_outlined,size:19),label:const Text('Paste')),
    const SizedBox(height:25,child:VerticalDivider(width:8)),
    IconButton(tooltip:'Cancel copied objects',onPressed:cancelBoardCopy,icon:const Icon(Icons.close,size:19),constraints:const BoxConstraints(minWidth:40,minHeight:40)),
  ]));
  Widget lassoShapeBar(){return Pill(radius:22,child:Row(mainAxisSize:MainAxisSize.min,children:[
    _selectionAction('Freehand',Icons.gesture,()=>setState(()=>lassoMode='freehand')),
    _selectionAction('Rectangle',Icons.crop_square,()=>setState(()=>lassoMode='rectangle')),
    _selectionAction('Tools',Icons.arrow_back,()=>setState(()=>showBoardToolsOnPhone=true)),
  ]));}
  Widget selectionBar(CreativeBoardData b){if(selected.isEmpty)return const SizedBox.shrink();final c=selected.length==1?b.card(selected.first):null;return Pill(radius:22,child:SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(mainAxisSize:MainAxisSize.min,children:[
    if(c!=null)...[_selectionAction('Edit',Icons.edit_outlined,()=>editCard(c)),
      if(c.kind=='Board'&&c.target!=null&&store.board(c.target!)!=null)_selectionAction('Open board',Icons.open_in_new,()=>open(store.board(c.target!)!)),
      if(c.kind=='Shot')...[_selectionAction(c.done?'Planned':'Captured',Icons.check,()=>mutate(()=>c.done=!c.done)),_selectionAction('Preset',Icons.bookmark_add_outlined,()=>savePreset(c)),_selectionAction('Frame',Icons.image_outlined,()=>importAsset('Image',existing:c))],
      if(c.asset!=null)_selectionAction('Open file',Icons.attach_file,()=>openAsset(c)),
      if(c.kind=='Checklist')_selectionAction('Tasks',Icons.checklist,()=>checkTasks(c)),
      if(c.container)_selectionAction(c.collapsed?'Expand':'Collapse',Icons.unfold_more,()=>mutate(()=>c.collapsed=!c.collapsed)),
    ],
    _selectionAction('Copy',Icons.copy_outlined,copyBoardSelection),
    _selectionAction(selectionIsLocked?'Unlock':'Lock',selectionIsLocked?Icons.lock_open_outlined:Icons.lock_outline,toggleBoardLock),
    if(selected.length>1)_selectionAction('Group',Icons.dashboard_customize,group),
    _selectionAction('Column',Icons.folder_open,placeInGroup),
    _selectionAction('Delete',Icons.delete_outline,removeSelection),
    _selectionAction('Clear',Icons.close,()=>setState(()=>selected.clear())),
    if(b.edges.isNotEmpty)_selectionAction('Connections',Icons.alt_route,()=>connections(b)),
    _selectionAction('Tools',Icons.arrow_back,()=>setState(()=>showBoardToolsOnPhone=true)),
  ])));
  }
  Future<void> checkTasks(CreativeCard c)async{final tasks=c.body.split('\n').where((x)=>x.trim().isNotEmpty).toList();final checked=(c.fields['checked']??'').split(',').where((x)=>x.isNotEmpty).toSet();final yes=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh)=>LunaAlertDialog(title:Text(c.title),content:SizedBox(width:350,child:ListView(shrinkWrap:true,children:[for(final (i,t) in tasks.indexed)CheckboxListTile(title:Text(t),value:checked.contains('$i'),onChanged:(v)=>refresh((){if(v==true)checked.add('$i');else checked.remove('$i');}))])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Save'))])));if(yes==true&&mounted)mutate(()=>c.fields['checked']=checked.join(','));}
  Future<void> connections(CreativeBoardData b)async{await showDialog<void>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh)=>LunaAlertDialog(title:const Text('Connections'),content:SizedBox(width:350,child:ListView(shrinkWrap:true,children:[for(final e in b.edges)ListTile(title:Text('${b.card(e[0])?.title??''} → ${b.card(e[1])?.title??''}'),trailing:IconButton(icon:const Icon(Icons.delete_outline),onPressed:(){mutate(()=>b.edges.remove(e));refresh((){});}))])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Done'))])));}
  void beginNativeInk(){_wheelCamera.cancel();SettledTiles.interaction();nativeBusy=true;inkSave?.cancel();widget.vault.inkInProgress=true;widget.vault.lastEdit=DateTime.now();}
  void cancelNativeInk(){nativeBusy=false;widget.vault.inkInProgress=false;inkSave?.cancel();inkSave=Timer(const Duration(milliseconds:1200),saveInkWhenIdle);}
  void commitNativeInk(CreativeBoardData b,Offset capturedOrigin,double capturedZoom,Color capturedColor,double capturedWidth,String capturedTool,List<double> samples,{bool heldAtEnd=false}){
    SettledTiles.interaction();nativeBusy=false;widget.vault.inkInProgress=false;
    if(!mounted||board!=b){cancelNativeInk();return;}
    final pts=nativeInkPoints(samples,pageWidth:1);if(pts.isEmpty){cancelNativeInk();return;}
    var worldPoints=[for(final pt in pts)(Offset(pt[0],pt[1])-capturedOrigin)/capturedZoom];
    var pressures=[for(final pt in pts)pt[2]];
    if(heldAtEnd&&capturedTool!='highlighter'){final recognized=lunaRecognizeHeldStroke(worldPoints);if(recognized!=null){worldPoints=List<Offset>.of(recognized.points);pressures=List<double>.filled(worldPoints.length,1);}}
    var bounds=Rect.fromPoints(worldPoints.first,worldPoints.first);for(final w in worldPoints){bounds=bounds.expandToInclude(Rect.fromPoints(w,w));}bounds=bounds.inflate(math.max(2.0,capturedWidth));
    final card=CreativeCard(store.id(),'Ink','Ink',bounds,color:capturedColor.toARGB32(),fields:{'width':'$capturedWidth','pressure':pressures.map((p)=>p.toString()).join(','),'tool':capturedTool,'pressureWidth':'${widget.vault.preferences['stylusPressure']!=false}','brushVersion':'2'},points:[for(final w in worldPoints)Offset((w.dx-bounds.left)/bounds.width,(w.dy-bounds.top)/bounds.height)]);
    appendIndexedInk(b,card);history.recordAppend(b.id,card);
    inkSave?.cancel();inkSave=Timer(const Duration(milliseconds:1200),saveInkWhenIdle);cameraState((){penTrayMinimized=true;});
  }
  Widget canvas(CreativeBoardData b)=>LayoutBuilder(builder:(ctx,c){viewport=Size(c.maxWidth,c.maxHeight);recoverInitialView(b);final capturedOrigin=origin,capturedZoom=zoom,capturedColor=ink??scheme.primary,capturedWidth=inkWidth;final capturedTool=selectedBoardPen;
    final index=spatial(b);
    final tiled=index.ordered.isNotEmpty;
    final dpr=MediaQuery.devicePixelRatioOf(context);
    final layout=LunaLayoutSpec.of(context);final separate=widget.desktopLease!=null||layout.separateEditorHeader;
    final miniTop=layout.wide?(separate?12.0:MediaQuery.paddingOf(context).top+76):null;
    final miniBottom=layout.wide?null:(tool=='Pan'?8.0:(tool=='Pen'||tool=='Erase'||tool=='Change Style')?132.0:96.0);
    final miniExclusion=Rect.fromLTWH(math.max(0.0,c.maxWidth-140),math.max(0.0,miniTop??(c.maxHeight-(miniBottom??0)-94)),140,94);
    return Stack(key:boardCanvasKey,children:[Positioned.fill(child:ClipRect(child:NativeInkRegion(enabled:tool=='Pen'&&['pen','fountain','pencil','calligraphy','highlighter'].contains(capturedTool)&&RenderLod.tier(zoom)==0&&widget.vault.preferences['nativeInk']!=false&&!pinching&&rawPen==null&&!busy,width:inkWidth*zoom,color:capturedColor.toARGB32(),style:{'tool':capturedTool,'highlight':capturedTool=='highlighter','width':capturedWidth,'color':capturedColor.toARGB32(),'opacity':capturedColor.a,'pressureWidth':widget.vault.preferences['stylusPressure']!=false,'smooth':.65,'brushZoom':capturedZoom,'brushOriginX':capturedOrigin.dx,'brushOriginY':capturedOrigin.dy},pressure:widget.vault.preferences['stylusPressure']!=false,exclusions:minimap?[miniExclusion]:const [],onBegin:beginNativeInk,onCancel:cancelNativeInk,onCommit:(samples,{heldAtEnd=false})=>commitNativeInk(b,capturedOrigin,capturedZoom,capturedColor,capturedWidth,capturedTool,samples,heldAtEnd:heldAtEnd),child:Listener(onPointerDown:pointerDown,onPointerMove:pointerMove,onPointerUp:pointerEnd,onPointerCancel:pointerEnd,onPointerSignal:(event){if(event is PointerScrollEvent){if(Platform.isWindows&&!HardwareKeyboard.instance.isControlPressed){wheelBoardPan(event);}else{_wheelCamera.cancel();if(Platform.isWindows&&(busy||rawPen!=null||stylePointer!=null||nativeBusy||pinching||action!=null||selectionTransformHandle!=null))return;final factor=event.scrollDelta.dy>0 ? .9 : 1.1;if(Platform.isWindows){final focal=event.localPosition,anchor=world(focal);SettledTiles.zoomInteraction(factor<1);cameraState((){zoom=(zoom*factor).clamp(.08,6.0).toDouble();origin=focal-anchor*zoom;});unawaited(loadImages());}else{zoomBy(factor);}}}},child:GestureDetector(behavior:HitTestBehavior.opaque,onSecondaryTapUp:Platform.isWindows?(d)=>unawaited(boardContext(d.localPosition,d.globalPosition)):null,onTapUp:tap,onLongPressStart:(d){if(tool=='Select'||tool=='Lasso'){final c=hit(world(d.localPosition));if(c!=null&&isBoardLocked(c))unawaited(offerUnlock(c));}},onScaleStart:start,onScaleUpdate:update,onScaleEnd:(_){if(!ignoreGesture&&!pinching&&tool!='Pen'&&tool!='Change Style')finish();unawaited(loadImages());},child:Stack(fit:StackFit.expand,children:[RepaintBoundary(child:CustomPaint(painter:_CreativePainter(b,scheme,origin,zoom,grid,selected,connectFrom,const [],const [],ink??scheme.primary,inkWidth,lassoEnd==null?null:Rect.fromPoints(anchor,lassoEnd!),images,lassoPath:lassoMode=='freehand'?List<Offset>.of(lassoPath):const [],showConnectGrips:tool=='Connect',dpr:dpr,omitOrdinaryInk:tiled,index:index),size:Size.infinite)),if(tiled)IgnorePointer(child:_BoardInkTiles(key:ValueKey(b.id),board:b,index:index,assetDigest:prepareAssetDigest,origin:origin,zoom:zoom,viewport:viewport,dpr:dpr,scheme:scheme,images:images,isBusy:()=>nativeBusy||rawPen!=null||stylePointer!=null||pinching||fingers.isNotEmpty||action=='move'||action=='resize'||selectionTransformHandle!=null)),if(tiled&&(selected.isNotEmpty||lassoEnd!=null||connectFrom!=null))IgnorePointer(child:CustomPaint(painter:_CreativePainter(b,scheme,origin,zoom,false,selected,connectFrom,const [],const [],ink??scheme.primary,inkWidth,lassoEnd==null?null:Rect.fromPoints(anchor,lassoEnd!),images,lassoPath:lassoMode=='freehand'?List<Offset>.of(lassoPath):const [],dpr:dpr,index:index,overlayOnly:true))),IgnorePointer(child:RepaintBoundary(child:CustomPaint(painter:_BoardActiveInk(origin,zoom,stroke,strokePressure,ink??scheme.primary,inkWidth,selectedBoardPen,liveBoardCache,activeInkRepaint,dpr:MediaQuery.devicePixelRatioOf(context),pressureSensitive:widget.vault.preferences['stylusPressure']!=false))))])))))),if(minimap)Positioned(right:12,top:miniTop,bottom:miniBottom,child:NativeInkUiShield(child:GestureDetector(onTapDown:(d)=>miniPan(d.localPosition),onPanUpdate:(d)=>miniPan(d.localPosition),child:Pill(radius:12,child:RepaintBoundary(child:CustomPaint(size:const Size(116,86),painter:_MiniPainter(b,origin,zoom,viewport,scheme,index))))))),if(tool=='Connect'&&connectPointer!=null&&connectFrom!=null)Positioned.fill(child:IgnorePointer(child:CustomPaint(painter:_ConnectPreviewPainter(screen(connectAnchor(b.visualRect(b.card(connectFrom!)!),connectSide??'right')),screen(connectPointer!),scheme.primary)))),if(tool=='Connect')Positioned.fill(child:connectGrips(b)) else if(selected.isNotEmpty)Positioned.fill(child:selectionHandles(b))]);});
  Offset? _canvasLocal(Offset global){final box=boardCanvasKey.currentContext?.findRenderObject();return box is RenderBox&&box.hasSize?box.globalToLocal(global):null;}
  Offset connectAnchor(Rect rect,String side)=>switch(side){'top'=>rect.topCenter,'right'=>rect.centerRight,'bottom'=>rect.bottomCenter,_=>rect.centerLeft};
  void beginConnection(CreativeCard c,String side){setState((){selected..clear()..add(c.id);connectFrom=c.id;connectSide=side;connectCandidate=null;connectPointer=connectAnchor(board!.visualRect(c),side);});}
  void moveConnection(Offset global){final local=_canvasLocal(global);if(local==null)return;final pt=world(local);final hitCard=hit(pt);setState((){connectPointer=pt;connectCandidate=hitCard!=null&&hitCard.id!=connectFrom?hitCard.id:null;});}
  void finishConnection(){final b=board,from=connectFrom,to=connectCandidate,side=connectSide;setState((){connectFrom=null;connectSide=null;connectCandidate=null;connectPointer=null;});if(b!=null&&from!=null&&to!=null&&side!=null){final a=b.card(from),z=b.card(to);if(a!=null&&z!=null){final target=b.visualRect(z),start=b.visualRect(a);final delta=target.center-start.center;final destination=delta.dx.abs()>delta.dy.abs()?(delta.dx>0?'left':'right'):(delta.dy>0?'top':'bottom');mutate(()=>b.connect(from,to,fromSide:side,toSide:destination));}}}
  void startSelectionHandle(String handle,Offset global){final b=board,local=_canvasLocal(global);if(b==null||local==null||selected.isEmpty)return;final cards=[for(final c in b.visible)if(selected.contains(c.id))c];if(cards.isEmpty||cards.any(isBoardLocked))return;remember();selectionTransformBounds=b.bounds(cards);selectionTransformStart=world(local);selectionTransformHandle=handle;selectionTransformOriginal={for(final c in cards)c.id:CreativeCard.fromJson(c.toJson())};}
  void updateSelectionHandle(Offset global){final b=board,start=selectionTransformStart,bounds=selectionTransformBounds,handle=selectionTransformHandle,local=_canvasLocal(global);if(b==null||start==null||bounds==null||handle==null||local==null)return;final delta=world(local)-start;final x=delta.dx,y=delta.dy;var sx=1.0,sy=1.0;final left=handle=='tl'||handle=='bl'||handle=='left',right=handle=='tr'||handle=='br'||handle=='right',top=handle=='tl'||handle=='tr'||handle=='top',bottom=handle=='bl'||handle=='br'||handle=='bottom';
    if(left)sx=(1-x/math.max(bounds.width,1)).clamp(.15,8).toDouble();if(right)sx=(1+x/math.max(bounds.width,1)).clamp(.15,8).toDouble();if(top)sy=(1-y/math.max(bounds.height,1)).clamp(.15,8).toDouble();if(bottom)sy=(1+y/math.max(bounds.height,1)).clamp(.15,8).toDouble();
    final pivot=Offset(left?bounds.right:bounds.left,top?bounds.bottom:bounds.top);if(handle=='tl'||handle=='tr'||handle=='bl'||handle=='br'){final k=math.max(.15,(sx+sy)/2);sx=k;sy=k;}
    if(handle=='rotate'&&selectionTransformOriginal.values.any((c)=>c.kind!='Ink'))return;
    final v0=start-bounds.center,v1=world(local)-bounds.center;var angle=handle=='rotate'?math.atan2(v1.dy,v1.dx)-math.atan2(v0.dy,v0.dx):0.0;final cardinal=(angle/(math.pi/2)).round()*(math.pi/2);if((angle-cardinal).abs()<.045)angle=cardinal;
    modelState((){for(final source in selectionTransformOriginal.values){final dest=b.card(source.id);if(dest==null)continue;final r=source.rect;
      if(handle=='rotate'){final points=[for(final p in source.points)Offset(r.left+p.dx*r.width,r.top+p.dy*r.height)];if(points.isEmpty)continue;final rotated=[for(final p in points)bounds.center+Offset((p-bounds.center).dx*math.cos(angle)-(p-bounds.center).dy*math.sin(angle),(p-bounds.center).dx*math.sin(angle)+(p-bounds.center).dy*math.cos(angle))];var newRect=Rect.fromPoints(rotated.first,rotated.first);for(final p in rotated)newRect=newRect.expandToInclude(Rect.fromPoints(p,p));newRect=newRect.inflate(1);final replacement=dest.toJson()..['rect']=[newRect.left,newRect.top,newRect.width,newRect.height]..['points']=[for(final p in rotated)[(p.dx-newRect.left)/math.max(.001,newRect.width),(p.dy-newRect.top)/math.max(.001,newRect.height)]];b.cards[b.cards.indexOf(dest)]=CreativeCard.fromJson(replacement);
      }else{dest.rect=Rect.fromLTWH(pivot.dx+(r.left-pivot.dx)*sx,pivot.dy+(r.top-pivot.dy)*sy,math.max(24.0,r.width*sx),math.max(24.0,r.height*sy));}
    }});
  }
  void endSelectionHandle(){if(selectionTransformHandle==null)return;selectionTransformHandle=null;selectionTransformStart=null;selectionTransformBounds=null;selectionTransformOriginal.clear();commitHistory();save();}
  void cancelSelectionHandle(){if(selectionTransformHandle==null)return;cancelHistory();selectionTransformHandle=null;selectionTransformStart=null;selectionTransformBounds=null;selectionTransformOriginal.clear();cameraState((){});}
  Widget selectionHandles(CreativeBoardData b){if(!['Select','Lasso'].contains(tool)||selected.isEmpty)return const SizedBox.shrink();final items=[for(final c in b.visible)if(selected.contains(c.id))c];if(items.isEmpty||items.any(isBoardLocked))return const SizedBox.shrink();final bounds=b.bounds(items);final allowRotate=items.every((c)=>c.kind=='Ink');
    final points=<String,Offset>{'tl':bounds.topLeft,'tr':bounds.topRight,'bl':bounds.bottomLeft,'br':bounds.bottomRight,'left':bounds.centerLeft,'right':bounds.centerRight,'top':bounds.topCenter,'bottom':bounds.bottomCenter,if(allowRotate)'rotate':bounds.topCenter-Offset(0,30/zoom)};
    return Stack(children:[for(final entry in points.entries)Builder(builder:(ctx){final pos=screen(entry.value),kind=entry.key;return Positioned(left:pos.dx-22,top:pos.dy-22,child:GestureDetector(behavior:HitTestBehavior.opaque,onPanStart:(d)=>startSelectionHandle(kind,d.globalPosition),onPanUpdate:(d)=>updateSelectionHandle(d.globalPosition),onPanEnd:(_)=>endSelectionHandle(),onPanCancel:cancelSelectionHandle,child:SizedBox.square(dimension:44,child:kind=='rotate'?RotationGripSurface(color:scheme.primary,zoom:1):Center(child:SizedBox.square(dimension:20,child:CustomPaint(painter:MinimalAttachmentGrip(kind,scheme.primary,20)))))));})]);}
  Widget connectGrips(CreativeBoardData b){if(tool!='Connect'||selected.length!=1)return const SizedBox.shrink();final c=b.card(selected.first);if(c==null)return const SizedBox.shrink();final r=b.visualRect(c);return Stack(children:[for(final side in ['top','right','bottom','left'])Builder(builder:(context){final point=screen(connectAnchor(r,side));return Positioned(left:point.dx-21,top:point.dy-21,child:GestureDetector(behavior:HitTestBehavior.opaque,onPanStart:(_)=>beginConnection(c,side),onPanUpdate:(d)=>moveConnection(d.globalPosition),onPanEnd:(_)=>finishConnection(),onPanCancel:finishConnection,child:SizedBox.square(dimension:42,child:Center(child:DecoratedBox(decoration:BoxDecoration(shape:BoxShape.circle,color:scheme.primary,border:Border.all(color:scheme.surface,width:2)),child:const SizedBox.square(dimension:13))))));})]);}
  Future<void> clearBoardDrawings()async{final b=board;if(b==null)return;final yes=await confirm('Clear board drawings?','Remove all freehand drawing strokes from this board? Cards and connections are kept.');if(yes!=true||!mounted||board!=b)return;mutate(()=>b.remove(b.cards.where((c)=>c.kind=='Ink').map((c)=>c.id).toSet()));}
  void sharedPenChanged(String name,int color,double logicalWidth,double opacity){if(stylePointer!=null)finishBoardStyle();setState((){selectedBoardPen=name;ink=Color(color).withValues(alpha:opacity);inkWidth=logicalWidth;tool=name==changeStyleTool?'Change Style':(name=='eraser'||name=='area')?'Erase':'Pen';});}
  void chooseTool(String name){if(stylePointer!=null)finishBoardStyle();if((name=='Lasso'&&tool=='Lasso')||(name=='Connect'&&tool=='Connect'))name='Select';setState((){if(name=='Pan'&&tool!='Pan')toolBeforeView=tool;tool=name;connectFrom=null;connectPointer=null;connectCandidate=null;penTrayVisible=name=='Pen';penTrayMinimized=false;showBoardToolsOnPhone=false;});}
  void toggleBoardView(){if(tool=='Pan'){chooseTool(toolBeforeView=='Pan'?'Select':toolBeforeView);}else{chooseTool('Pan');}}
  void miniPan(Offset p){SettledTiles.interaction();final b=board;if(b==null)return;final r=spatial(b).bounds.expandToInclude(Rect.fromPoints(world(Offset.zero),world(Offset(viewport.width,viewport.height)))).inflate(15);final scale=math.min(108/r.width,78/r.height);final w=r.topLeft+(p-const Offset(4,4))/scale;cameraState(()=>origin=Offset(viewport.width/2,viewport.height/2)-w*zoom);unawaited(loadImages());}
  final boardInfoKey=GlobalKey();
  String boardDate(dynamic value){final d=DateTime.tryParse('$value')?.toLocal();return d==null?'Unknown':'${d.year}-${d.month.toString().padLeft(2,'0')}-${d.day.toString().padLeft(2,'0')} ${d.hour.toString().padLeft(2,'0')}:${d.minute.toString().padLeft(2,'0')}';}
  Future<void> boardInfo(CreativeBoardData b)async{
    final anchor=boardInfoKey.currentContext;if(anchor==null)return;
    final record=widget.vault.records[b.id];
    var draft=b.name;
    await showLunaPopup<void>(context,lunaAnchor(anchor),(ctx,_)=>SingleChildScrollView(child:Padding(padding:const EdgeInsets.all(12),child:Column(mainAxisSize:MainAxisSize.min,children:[
      TextFormField(initialValue:draft,onChanged:(value)=>draft=value,decoration:const InputDecoration(hintText:'Untitled board',suffixIcon:Icon(Icons.edit_outlined),border:InputBorder.none)),
      const Divider(),ListTile(dense:true,title:const Text('Folder'),trailing:SizedBox(width:110,child:Text(b.parent==null?'Uncategorized':store.board(b.parent!)?.name??'Uncategorized',maxLines:1,overflow:TextOverflow.ellipsis,textAlign:TextAlign.end)),onTap:(){Navigator.pop(ctx);unawaited(boardMenu(b,'move'));}),
      ListTile(dense:true,title:const Text('Date created'),subtitle:Text(boardDate(record?['created']??record?['modified']))),
      ListTile(dense:true,title:const Text('Last modified'),subtitle:Text(boardDate(record?['modified']))),
    ]))));if(mounted&&draft.trim()!=b.name&&store.board(b.id)==b)mutate(()=>b.name=draft.trim());
  }
  Widget boardOptions(CreativeBoardData b)=>HeaderCircle(child:LunaMenuButton<String>(padding:EdgeInsets.zero,icon:const Icon(Icons.more_vert,size:20),controls:(ctx,update)=>lunaZoomControls(ctx,zoom:zoom,out:zoom>.08?(){zoomBy(.8);update((){});}:null,fit:(){fit();update((){});},inside:zoom<6?(){zoomBy(1.25);update((){});}:null,fitLabel:'Fit board'),onSelected:(v){switch(v){case 'fit':fit();break;case 'scrollMode':toggleBoardView();break;case 'fitSelection':fit(onlySelected:true);break;case 'zoomIn':zoomBy(1.25);break;case 'zoomOut':zoomBy(.8);break;case 'pressure':setState(()=>widget.vault.setPreference('stylusPressure',widget.vault.preferences['stylusPressure']==false));break;case 'fingerDrawing':setState(()=>widget.vault.setPreference('fingerDrawing',widget.vault.preferences['fingerDrawing']!=true));break;case 'nested':nestedBoards();break;case 'templates':templatePicker();break;case 'save':saveTemplate();break;case 'pdf':case 'png':case 'checklist':export(v);break;case 'shots':setState(()=>shotsView=!shotsView);break;case 'grid':setState(()=>grid=!grid);break;case 'snap':setState(()=>snap=!snap);break;case 'minimap':setState(()=>minimap=!minimap);break;case 'multi':setState(()=>multi=!multi);break;case 'rename':boardMenu(b,'rename');break;case 'move':boardMenu(b,'move');break;}},itemBuilder:(_)=>[PopupMenuItem(value:'scrollMode',child:Text(tool=='Pan'?'Exit Scroll / View':'Scroll / View')),const PopupMenuDivider(),PopupMenuItem(value:'fitSelection',enabled:selected.isNotEmpty,child:const Text('Zoom to selection')),CheckedPopupMenuItem(value:'pressure',checked:widget.vault.preferences['stylusPressure']!=false,child:const Text('Stylus pressure sensitivity')),CheckedPopupMenuItem(value:'fingerDrawing',checked:widget.vault.preferences['fingerDrawing']==true,child:const Text('Draw with finger')),const PopupMenuDivider(),const PopupMenuItem(value:'nested',child:Text('Nested boards')),const PopupMenuItem(value:'templates',child:Text('Insert template')),const PopupMenuItem(value:'save',child:Text('Save as template')),PopupMenuItem(value:'shots',child:Text(shotsView?'Canvas view':'Shot list')),CheckedPopupMenuItem(value:'grid',checked:grid,child:const Text('Show grid')),CheckedPopupMenuItem(value:'snap',checked:snap,child:const Text('Snap to grid & alignment')),CheckedPopupMenuItem(value:'minimap',checked:minimap,child:const Text('Minimap')),CheckedPopupMenuItem(value:'multi',checked:multi,child:const Text('Multi-select')),const PopupMenuItem(value:'pdf',child:Text('Export PDF')),const PopupMenuItem(value:'png',child:Text('Export PNG')),const PopupMenuItem(value:'checklist',child:Text('Printable shot checklist')),const PopupMenuItem(value:'rename',child:Text('Rename board')),const PopupMenuItem(value:'move',child:Text('Move to board folder'))]));
  // The board remains full-bleed behind every floating control. This matches
  // Notes: a soft fade behind the TOP header only; no opaque top/bottom bands.
  Widget workspace(CreativeBoardData b){
    final wide=LunaLayoutSpec.of(context).wide;
    final safe=MediaQuery.paddingOf(context);
    final showSelection=(tool=='Select'||tool=='Lasso')&&selected.isNotEmpty;
    final showConnect=tool=='Connect';
    final showPens=tool=='Pen'||tool=='Erase'||tool=='Change Style';
    final separate=widget.desktopLease!=null||LunaLayoutSpec.of(context).separateEditorHeader;
    final topTools=widget.desktopLease!=null&&!showPens&&tool!='Pan'&&!shotsView;
    Widget bottom(){
      if(tool=='Pan')return const SizedBox.shrink();
      if(showConnect&&!showBoardToolsOnPhone)return Pill(radius:22,child:Row(mainAxisSize:MainAxisSize.min,children:[
        _selectionAction('Connections',Icons.alt_route,()=>connections(b)),
        _selectionAction('Tools',Icons.arrow_back,()=>setState(()=>showBoardToolsOnPhone=true))]));
      if(showSelection&&!showBoardToolsOnPhone)return selectionBar(b);
      if(tool=='Lasso'&&selected.isEmpty&&!showBoardToolsOnPhone)return lassoShapeBar();
      return Pill(radius:24,child:toolbar(b));
    }
    return Stack(fit:StackFit.expand,children:[
      // Render the canvas to every edge, INCLUDING behind the system bars
      // and both control trays. Only overlays block input to their own hit areas.
      Positioned.fill(key:const ValueKey('board-content-viewport'),top:separate?safe.top+(topTools?112:56):0,child:shotsView?Padding(
        padding:EdgeInsets.only(top:separate?12:safe.top+76,bottom:safe.bottom+12),
        child:shotList(b)):canvas(b)),
      if(!shotsView&&tool!='Pan'&&copiedCards.isNotEmpty)Positioned(
        bottom:safe.bottom+(showPens?128:72),left:safe.left+8,right:safe.right+8,
        child:Center(child:NativeInkUiShield(child:floatingPasteControl()))),
      if(!shotsView&&showPens)Positioned(top:safe.top+64,bottom:safe.bottom+8,left:safe.left+8,right:safe.right+8,child:FloatingLunaPenTray(builder:(move)=>LunaPenTray(onMove:move,vault:widget.vault,compact:!wide,
        onChanged:sharedPenChanged,onClearDrawings:clearBoardDrawings,activeTool:showPens?selectedBoardPen:'',boardStyleSlot:true,utilityCount:5,utilityBuilder:(style,single)=>boardInkUtilities(b,style,single),
        onMinimize:()=>setState(()=>penTrayMinimized=true),onExpand:()=>setState(()=>penTrayMinimized=false),minimized:penTrayMinimized))),
      if(!shotsView&&tool!='Pan'&&!showPens)Positioned(bottom:widget.desktopLease!=null?null:safe.bottom+8,top:widget.desktopLease!=null?safe.top+55:null,left:safe.left+8,right:safe.right+8,
        child:Align(alignment:widget.desktopLease!=null?Alignment.topCenter:Alignment.bottomRight,child:NativeInkUiShield(child:bottom()))),
      if(busy)Positioned(top:safe.top+62,left:0,right:0,
        child:const IgnorePointer(child:LinearProgressIndicator())),
    ]);
  }
  void closeBoard(){if(widget.desktopLease?.readyToClose==false)return;finish();rememberBoardView();save();Navigator.pop(context);}
  void backBoard(){final parent=board?.parent;final b=parent==null?null:store.board(parent);if(b!=null&&!b.folder){finish();save();open(b);}else{closeBoard();}}
  @override Widget build(BuildContext context){
    final dark=Theme.of(context).brightness==Brightness.dark;
    final safe=MediaQuery.paddingOf(context);
    final separate=widget.desktopLease!=null||LunaLayoutSpec.of(context).separateEditorHeader;
    return Scaffold(
      backgroundColor:Theme.of(context).scaffoldBackgroundColor,
      body:AnnotatedRegion<SystemUiOverlayStyle>(
        value:(dark?SystemUiOverlayStyle.light:SystemUiOverlayStyle.dark).copyWith(
          statusBarColor:Colors.transparent,
          systemNavigationBarColor:Colors.transparent,
          systemNavigationBarContrastEnforced:false),
        child:Stack(fit:StackFit.expand,children:[
          Positioned.fill(child:!ready?Center(child:error==null
            ?const CircularProgressIndicator()
            :const Text('Workspace not loaded; existing files are untouched.'))
            :board==null?const Center(child:Text('Return to Creative boards to open a board.'))
            :workspace(board!)),
          // Identical top-edge treatment to the Notes editor. The canvas
          // shows through the fade; the bottom stays completely clear.
          if(!separate)Positioned(top:0,left:0,right:0,child:LunaGlassEdge(height:155)),
          Positioned(top:safe.top+6,left:safe.left+8,right:safe.right+8,
            child:NativeInkUiShield(child:Row(children:[
              if(widget.desktopLease!=null)...[headerAction(Icons.close,'Close document',closeBoard),if(board?.parent!=null&&store.board(board!.parent!)?.folder==false)headerAction(Icons.arrow_back_ios_new,'Parent board',backBoard),if(DesktopWorkspaceActions.of(context)!=null)DesktopWorkspaceActions.of(context)!.restorationControl()]else headerAction(Icons.arrow_back_ios_new,'Back',backBoard),
              Expanded(child:InkWell(key:boardInfoKey,onTap:board==null?null:()=>boardInfo(board!),borderRadius:BorderRadius.circular(12),child:Padding(padding:const EdgeInsets.symmetric(horizontal:8,vertical:10),child:Row(children:[Flexible(child:Text(board?.name.trim().isNotEmpty==true?board!.name:'Untitled board',maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:17,fontWeight:FontWeight.w600))),const Icon(Icons.arrow_drop_down,size:18)])))),
              if(tool!='Pan')... [boardHeaderHistory(),const SizedBox(width:3)],
              if(board!=null)boardOptions(board!),
              const SizedBox(width:3),
              headerAction(tool=='Pen'||tool=='Erase'?Icons.mouse_outlined:Icons.draw_outlined,tool=='Pen'||tool=='Erase'?'Selection mode':'Drawing mode',()=>chooseTool(tool=='Pen'||tool=='Erase'?'Select':'Pen'),filled:true),
            ]))),
          if(error!=null)Positioned(top:safe.top+66,left:8,right:8,
            child:MaterialBanner(content:Text(error!),actions:[
              TextButton(onPressed:ready?()=>setState(()=>error=null):()=>load(),
                child:Text(ready?'Dismiss':'Retry'))])),
        ]),
      ),
    );
  }

}

Offset creativeSideAnchor(Rect r,String side)=>switch(side){'top'=>r.topCenter,'right'=>r.centerRight,'bottom'=>r.bottomCenter,_=>r.centerLeft};
class _ConnectPreviewPainter extends CustomPainter{_ConnectPreviewPainter(this.start,this.end,this.color);final Offset start,end;final Color color;@override void paint(Canvas c,Size size){c.drawLine(start,end,Paint()..color=color..strokeWidth=2..style=PaintingStyle.stroke);c.drawCircle(end,5,Paint()..color=color.withValues(alpha:.4));}@override bool shouldRepaint(covariant _ConnectPreviewPainter old)=>old.start!=start||old.end!=end||old.color!=color;}
class _CreativePainter extends CustomPainter {
  _CreativePainter(this.board,this.scheme,this.origin,this.zoom,this.grid,this.selected,this.connectFrom,this.stroke,this.strokePressure,this.ink,this.inkWidth,this.lasso,this._imageCache,{this.lassoPath=const [],this.showConnectGrips=false,this.dpr=1,this.omitOrdinaryInk=false,this.index,this.overlayOnly=false});
  final CreativeBoardData board;final ColorScheme scheme;final Offset origin;final double zoom;final bool grid;final Set<String> selected;final String? connectFrom;final List<Offset> stroke;final List<double> strokePressure;final Color ink;final double inkWidth;final Rect? lasso;final List<Offset> lassoPath;final bool showConnectGrips,omitOrdinaryInk,overlayOnly;final double dpr;final BoardSpatialIndex? index;
  static final _textCache=<(String,double,int,double,bool,int),TextPainter>{};
  static void clearTextCache(){for(final p in _textCache.values){p.dispose();}_textCache.clear();}
  static void text(Canvas canvas,String value,Offset where,double width,Color color,{double size=13,bool bold=false,int lines=3}){
    if(width<=1||value.isEmpty)return;final key=(value,width,color.toARGB32(),size,bold,lines);var tp=_textCache.remove(key);tp??=TextPainter(text:TextSpan(text:value,style:TextStyle(color:color,fontSize:size,fontWeight:bold?FontWeight.w600:FontWeight.w400)),textDirection:TextDirection.ltr,maxLines:lines,ellipsis:'…')..layout(maxWidth:width);tp.paint(canvas,where);_textCache[key]=tp;while(_textCache.length>768){_textCache.remove(_textCache.keys.first)?.dispose();}
  }
  static void inkStroke(Canvas canvas,List<Offset> pts,Color color,double width,[List<double> pressures=const []]){if(pts.isEmpty)return;double factor(int i)=>i<pressures.length?pressureWidth(pressures[i]):1;if(pts.length==1){canvas.drawCircle(pts.first,width*factor(0)/2,Paint()..color=color);return;}if(pressures.isEmpty){canvas.drawPath(smoothInkPath(pts,.65),Paint()..color=color..strokeCap=StrokeCap.round..strokeJoin=StrokeJoin.round..style=PaintingStyle.stroke..strokeWidth=width);return;}_BoardLiveInkCache.segments(canvas,pts,pressures,color,width,1,pts.length);}
  // Cache local vector geometry, independent of pan and zoom. Moving a card
  // does not invalidate its picture; resizing or changing its samples does.
  static final _inkPictures= <String,(Object,ui.Picture,int)>{};
  static int _inkSamples=0;
  static final _highlightPaths=RetainedInkPathCache();
  static void clearInkPictures(){_highlightPaths.clear();for(final entry in _inkPictures.values){entry.$2.dispose();}_inkPictures.clear();_inkSamples=0;}
  static bool sharedBrush(String? tool)=>tool=='pen'||tool=='pencil'||tool=='fountain'||tool=='calligraphy';
  static Map<String,dynamic> brushData(String tool,Color color,double width,List<Offset> points,List<double> pressure,{bool pressureSensitive=true})=>{
    'tool':tool,'color':color.toARGB32(),'opacity':color.a,'width':width,'smooth':.65,'pressureWidth':pressureSensitive,
    'points':[for(var i=0;i<points.length;i++)[points[i].dx,points[i].dy,i<pressure.length?pressure[i]:1.0]],
  };
  static void paintRetainedInk(Canvas canvas,CreativeCard c,Rect r,{int tier=0,double dpr=1}){
    final effectiveTier=c.fields['tool']=='pencil'?0:tier;
    final key=(r.width,r.height,c.color,c.fields['width'],c.fields['pressure'],c.fields['tool'],c.fields['brushVersion'],c.fields['pressureWidth'],c.pointSignature,effectiveTier,dpr);
    var entry=_inkPictures.remove(c.id);if(entry!=null)_inkSamples-=entry.$3;
    if(entry==null||entry.$1!=key){
      entry?.$2.dispose();final recorder=ui.PictureRecorder();
      final width=double.tryParse(c.fields['width']??'')??3;
      final target=Canvas(recorder,Rect.fromLTWH(0,0,r.width,r.height).inflate(width*2+4));
      final pts=[for(final p in c.points)Offset(p.dx*r.width,p.dy*r.height)];
      final pressures=(c.fields['pressure']??'').split(',').map(double.tryParse).whereType<double>().toList(growable:false);
      final tool=c.fields['tool'];
      if(c.fields['brushVersion']=='2'&&sharedBrush(tool)){
        paintRetainedStroke(target,brushData(tool!,Color(c.color),width,pts,pressures,pressureSensitive:c.fields['pressureWidth']!='false'),false,1,tier:effectiveTier,dpr:dpr);
      }else if(tier!=0){
        final indices=RenderLod.samples(pts,pressures,width,tier,dpr);
        inkStroke(target,[for(final i in indices)pts[i]],Color(c.color),width,[if(pressures.isNotEmpty)for(final i in indices)i<pressures.length?pressures[i]:1.0]);
      }else{inkStroke(target,pts,Color(c.color),width,pressures);}
      entry=(key,recorder.endRecording(),pts.length);
    }
    canvas.save();canvas.translate(r.left,r.top);canvas.drawPicture(entry.$2);canvas.restore();
    if(entry.$3>120000){entry.$2.dispose();return;}
    _inkPictures[c.id]=entry;_inkSamples+=entry.$3;
    while(_inkPictures.length>2048||_inkSamples>120000){final removed=_inkPictures.remove(_inkPictures.keys.first)!;_inkSamples-=removed.$3;removed.$2.dispose();}
  }
  static void drawContent(Canvas canvas,CreativeBoardData b,List<CreativeCard> items,Map<String,ui.Image> images,Color foreground,Color accent,{Rect? viewport,double detailScale=1,double dpr=1,bool omitOrdinaryInk=false,bool backgroundOnly=false,bool cardsOnly=false,int? inkTier,List<CreativeCard>? endpointItems}){
    // Index the endpoints once per frame: resolving a link through a group
    // used to scan all cards repeatedly for every connection.
    final visibleById=<String,CreativeCard>{if(!cardsOnly&&b.edges.isNotEmpty)for(final c in (endpointItems??items))c.id:c};
    final allById=<String,CreativeCard>{if(!cardsOnly&&b.edges.isNotEmpty)for(final c in b.cards)c.id:c};
    CreativeCard? endpoint(String id){
      var card=allById[id];final visited=<String>{};
      while(card!=null&&!visibleById.containsKey(card.id)&&visited.add(card.id)){
        card=card.parent==null?null:allById[card.parent];
      }
      return card!=null&&visibleById.containsKey(card.id)?card:null;
    }
    final ids=visibleById.keys.toSet();
    final paddedViewport=viewport?.inflate(80);
    final tier=inkTier??(viewport==null?0:RenderLod.tier(detailScale));
    if(!cardsOnly){
    // All same-color/highlighter-width shapes are drawn as one translucent
    // path behind cards, their text, connections, and ordinary ink. One draw
    // per brush settings also prevents repeated passes from darkening.
    final highlights=<(int,int,double),Path>{};
    for(final c in items){
      if(c.kind!='Ink'||c.fields['tool']!='highlighter'||c.points.isEmpty)continue;
      final r=b.visualRect(c);if(paddedViewport!=null&&!paddedViewport.overlaps(r))continue;
      final color=Color(c.color);final strokeWidth=double.tryParse(c.fields['width']??'')??13.0;
      final key=(c.color&0x00ffffff,(color.a*1000).round().clamp(0,1000).toInt(),strokeWidth);
      final path=highlights.putIfAbsent(key,()=>Path());
      final retained=_highlightPaths.obtain((c.id,r,c.pointSignature,tier,dpr),c.points.length,(){
        final points=[for(final point in c.points)Offset(r.left+point.dx*r.width,r.top+point.dy*r.height)];
        if(points.length==1){final dot=points.first;return Path()..moveTo(dot.dx-.001,dot.dy)..lineTo(dot.dx+.001,dot.dy);}
        final indices=RenderLod.samples(points,const [],strokeWidth,tier,dpr);
        return smoothInkPath([for(final i in indices)points[i]],.65);
      });
      path.addPath(retained,Offset.zero);
    }
    for(final entry in highlights.entries){
      final (rgb,opacity,width)=entry.key;
      canvas.drawPath(entry.value,Paint()..color=Color(0xff000000|rgb).withValues(alpha:.35*opacity/1000)
        ..style=PaintingStyle.stroke..strokeWidth=width..strokeCap=StrokeCap.square
        ..strokeJoin=StrokeJoin.round..blendMode=(foreground.computeLuminance()>.5?BlendMode.screen:BlendMode.multiply));
    }
    for(final c in items.where((c)=>c.container)){final r=b.visualRect(c);if(viewport!=null&&!viewport.overlaps(r))continue;final box=RRect.fromRectAndRadius(r,const Radius.circular(10));canvas.drawRRect(box,Paint()..color=Color(c.resolvedColor(accent.toARGB32())).withValues(alpha:.35));canvas.drawRRect(box,Paint()..color=Color(c.resolvedColor(accent.toARGB32()))..style=PaintingStyle.stroke..strokeWidth=1.5);if(detailScale>=.36||r.width*detailScale>=68)text(canvas,'${c.collapsed?'+':'−'}  ${c.title}',r.topLeft+const Offset(10,10),r.width-20,foreground,bold:true,lines:1);}
    // Endpoints follow visible ancestors when a group is collapsed.
    for(final edge in b.edges){final a=endpoint(edge[0]),z=endpoint(edge[1]);if(a==null||z==null||a==z||!ids.contains(a.id)||!ids.contains(z.id))continue;final ar=b.visualRect(a),zr=b.visualRect(z),start=edge.length>2?creativeSideAnchor(ar,edge[2]):creativeAnchor(ar,zr.center),end=edge.length>3?creativeSideAnchor(zr,edge[3]):creativeAnchor(zr,ar.center);final d=end-start;if(d.distance<1||(viewport!=null&&!viewport.overlaps(Rect.fromPoints(start,end).inflate(15))))continue;final unit=d/d.distance,perp=Offset(-unit.dy,unit.dx);final paint=Paint()..color=accent.withValues(alpha:.75)..strokeWidth=2..style=PaintingStyle.stroke;canvas.drawLine(start,end,paint);final path=Path()..moveTo(end.dx,end.dy)..lineTo((end-unit*12+perp*5).dx,(end-unit*12+perp*5).dy)..moveTo(end.dx,end.dy)..lineTo((end-unit*12-perp*5).dx,(end-unit*12-perp*5).dy);canvas.drawPath(path,paint);}
    }
    if(backgroundOnly)return;
    for(final c in items.where((c)=>!c.container)){
      final r=b.visualRect(c);if(paddedViewport!=null&&!paddedViewport.overlaps(c.kind=='Ink'?r.inflate((double.tryParse(c.fields['width']??'')??3)*2):r))continue;if(c.kind=='Ink'){if(c.fields['tool']=='highlighter'||omitOrdinaryInk)continue;paintRetainedInk(canvas,c,r,tier:tier,dpr:dpr);continue;}
      if(viewport!=null&&(detailScale<.45||r.width*detailScale<32||r.height*detailScale<20)){
        final tint=Color(c.resolvedColor(accent.toARGB32()));
        final dark=foreground.computeLuminance()>.5;
        canvas.drawRRect(RRect.fromRectAndRadius(r,const Radius.circular(8)),
          Paint()..color=c.kind=='Swatch'?Color(c.color):Color.lerp(dark?const Color(0xff242429):Colors.white,tint,.22)!);
        if(r.width*detailScale>=68&&r.height*detailScale>=23){
          text(canvas,c.title,r.topLeft+const Offset(8,8),r.width-16,foreground,size:13,bold:true,lines:1);
        }
        continue;
      }
      if(c.kind=='Equipment'){equipment(canvas,c,foreground,accent);continue;}
      final isSwatch=c.kind=='Swatch';final tint=Color(c.resolvedColor(accent.toARGB32()));final dark=foreground.computeLuminance()>.5;final cardColor=isSwatch?Color(c.color):Color.lerp(dark?const Color(0xff242429):Colors.white,tint,.22)!;final fg=isSwatch?(cardColor.computeLuminance()>.45?Colors.black:Colors.white):foreground;
      final rr=RRect.fromRectAndRadius(r,const Radius.circular(8));canvas.drawRRect(rr.shift(const Offset(1,3)),Paint()..color=Colors.black.withValues(alpha:.09));canvas.drawRRect(rr,Paint()..color=cardColor);canvas.drawRRect(rr,Paint()..color=Color(c.resolvedColor(accent.toARGB32()))..style=PaintingStyle.stroke..strokeWidth=1);
      canvas.save();canvas.clipRRect(rr);text(canvas,c.kind.toUpperCase(),r.topLeft+const Offset(10,7),r.width-20,fg.withValues(alpha:.65),size:9,lines:1);
      text(canvas,c.title,r.topLeft+const Offset(10,21),r.width-20,fg,size:14,bold:true,lines:2);
      var y=r.top+58;
      if(c.kind=='Image'||c.kind=='Shot'||c.kind=='Reference'){
        final h=math.max(0.0,math.min(r.height-72,c.kind=='Shot'?r.height*.43:r.height-68));if(h>4){final dest=Rect.fromLTWH(r.left+8,y,r.width-16,h);final image=c.asset==null?null:images[c.asset];if(image!=null){final src=Rect.fromLTWH(0,0,image.width.toDouble(),image.height.toDouble());final ratio=math.min(dest.width/src.width,dest.height/src.height);final fitted=Rect.fromCenter(center:dest.center,width:src.width*ratio,height:src.height*ratio);canvas.drawRect(dest,Paint()..color=const Color(0xffe5e7eb));canvas.drawImageRect(image,src,fitted,Paint()..filterQuality=detailScale<.7?FilterQuality.low:FilterQuality.medium);}else{canvas.drawRRect(RRect.fromRectAndRadius(dest,const Radius.circular(4)),Paint()..color=const Color(0xffe1dce9));text(canvas,c.asset==null?'No reference image':'Image preview unavailable',dest.topLeft+const Offset(6,6),dest.width-12,const Color(0xff6b627a),size:11,lines:2);}y+=h+6;}
      }
      if(c.kind=='Shot'){final fields=[if(c.done)'Captured' else 'Planned',for(final key in ['Shot size','Lens','Movement','FPS','Duration (s)'])if(c.fields[key]?.isNotEmpty==true)c.fields[key]!];text(canvas,fields.join(' · '),Offset(r.left+10,y),r.width-20,fg,size:11,lines:2);y+=30;}
      if(c.kind=='Board'){text(canvas,'Open nested board →',Offset(r.left+10,y),r.width-20,accent,bold:true,lines:1);y+=20;}
      if(c.kind=='Checklist'){final checked=(c.fields['checked']??'').split(',').toSet();final tasks=c.body.split('\n');for(final (i,t) in tasks.indexed){if(y+15>r.bottom)break;text(canvas,'${checked.contains('$i')?'☑':'☐'} $t',Offset(r.left+10,y),r.width-20,fg,size:12,lines:1);y+=17;}}
      else if(isSwatch){text(canvas,'#${c.color.toRadixString(16).padLeft(8,'0').substring(2).toUpperCase()}',Offset(r.left+10,y),r.width-20,fg,size:12,lines:1);}
      else if(y<r.bottom-6){text(canvas,c.body,Offset(r.left+10,y),r.width-20,fg,size:12,lines:math.max(1,((r.bottom-y-4)/15).floor()));}
      canvas.restore();
    }
  }
  static void equipment(Canvas canvas,CreativeCard c,Color foreground,Color accent){final r=c.rect;final name=c.title.toLowerCase();final isCamera=name.contains('camera'),isSubject=name.contains('subject'),isReflector=name.contains('reflector');final light=!isCamera&&!isSubject&&!isReflector;
    canvas.save();canvas.translate(r.center.dx,r.center.dy);canvas.rotate(c.angle*math.pi/180);final w=math.min(r.width,54.0),h=math.min(r.height,42.0);
    if(light||isCamera){final beam=Path()..moveTo(0,-h/2)..lineTo(-w*.85,-h*1.5)..lineTo(w*.85,-h*1.5)..close();canvas.drawPath(beam,Paint()..color=(isCamera?Colors.blue:Colors.amber).withValues(alpha:.18));}
    if(isSubject){canvas.drawOval(Rect.fromCenter(center:const Offset(0,5),width:w,height:h*.75),Paint()..color=Color(c.resolvedColor(accent.toARGB32())));canvas.drawCircle(const Offset(0,-7),h*.25,Paint()..color=const Color(0xffb9a0a8));}
    else if(isReflector){canvas.drawOval(Rect.fromCenter(center:Offset.zero,width:w,height:h*.4),Paint()..color=Colors.grey.shade400);}
    else{canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center:Offset.zero,width:w,height:h*.62),const Radius.circular(4)),Paint()..color=isCamera?const Color(0xff505867):const Color(0xffe4bb62));canvas.drawRect(Rect.fromCenter(center:Offset(0,-h*.38),width:w*.55,height:h*.25),Paint()..color=isCamera?const Color(0xff343943):const Color(0xfff6d69b));}
    canvas.restore();text(canvas,c.title,Offset(r.left+4,r.bottom-22),r.width-8,foreground,size:11,bold:true,lines:1);
  }
  @override void paint(Canvas canvas,Size size){if(!overlayOnly)canvas.drawColor(scheme.surface,BlendMode.src);final view=Rect.fromPoints(-origin/zoom,(Offset(size.width,size.height)-origin)/zoom);if(grid){
      // Batch the visible dot grid into one draw call; avoid thousands of
      // drawCircle calls for every pan/zoom frame on large screens.
      var step=24.0;
      final minPx=math.max(19.0,math.sqrt((size.width*size.height)/2600.0));
      while(step*zoom<minPx)step*=2;
      final dots=<Offset>[];
      for(var x=(view.left/step).floor()*step;x<=view.right;x+=step){
        for(var y=(view.top/step).floor()*step;y<=view.bottom;y+=step){
          dots.add(Offset(x*zoom+origin.dx,y*zoom+origin.dy));
        }
      }
      canvas.drawPoints(ui.PointMode.points,dots,Paint()
        ..color=scheme.outlineVariant.withValues(alpha:.8)
        ..strokeWidth=1.7..strokeCap=StrokeCap.round);
    }
    final visibleCards=index?.query(view.inflate(80))??board.visible.toList(growable:false);
    canvas.save();canvas.translate(origin.dx,origin.dy);canvas.scale(zoom);
    // Draw connections for the whole board so an offscreen endpoint does not
    // truncate a visible line. Canvas clipping bounds raster work.
    if(!overlayOnly)drawContent(canvas,board,visibleCards,_imageCache,scheme.onSurface,scheme.primary,viewport:view,detailScale:zoom,dpr:dpr,omitOrdinaryInk:omitOrdinaryInk,backgroundOnly:omitOrdinaryInk,endpointItems:index?.ordered);
    if(omitOrdinaryInk&&!overlayOnly){canvas.restore();return;}
    inkStroke(canvas,stroke,ink,inkWidth,strokePressure);
    final paint=Paint()..color=scheme.primary..strokeWidth=1.5/zoom..style=PaintingStyle.stroke;
    for(final c in visibleCards.where((c)=>selected.contains(c.id)||c.id==connectFrom)){final r=board.visualRect(c);canvas.drawRRect(RRect.fromRectAndRadius(r.inflate(2/zoom),Radius.circular(4/zoom)),paint);}
    if(lasso!=null){if(lassoPath.length>=3){final p=Path()..addPolygon(lassoPath,false);canvas.drawPath(p,Paint()..color=scheme.primary.withValues(alpha:.09)..style=PaintingStyle.fill);canvas.drawPath(p,paint);}else{canvas.drawRect(lasso!,Paint()..color=scheme.primary.withValues(alpha:.10));canvas.drawRect(lasso!,paint);}}canvas.restore();
  }
  final Map<String,ui.Image> _imageCache;
  @override bool shouldRepaint(covariant _CreativePainter oldDelegate)=>true;
}
/// Ordered content tiles: ordinary ink, images, cards, and text use the same
/// cache on mixed boards. Highlighters, containers and connectors remain in
/// the original background pass, preserving their blending and z-order.
class _BoardInkTiles extends StatefulWidget{
  const _BoardInkTiles({super.key,required this.board,required this.index,required this.assetDigest,required this.origin,required this.zoom,required this.viewport,required this.dpr,required this.scheme,required this.images,required this.isBusy});
  final CreativeBoardData board;final BoardSpatialIndex index;final Future<String?> Function(String) assetDigest;final Offset origin;final double zoom,dpr;final Size viewport;
  final ColorScheme scheme;final Map<String,ui.Image> images;final bool Function() isBusy;
  @override State<_BoardInkTiles> createState()=>_BoardInkTilesState();
}
class _BoardInkTilesState extends State<_BoardInkTiles>{
  final _zoomLatch=TileZoomLatch();
  Object _previewScene=Object();BoardSpatialIndex? _previewIndex;int _previewCount=-1;
  ColorScheme? _previewScheme;double? _previewDpr;
  Map<String,ui.Image> _previewImages={};
  Map<String,(Rect,Object)> _previewCards={};
  BoardSpatialIndex? _binIndex;int _binCount=-1;
  (double,int,int,int,int)? _binGrid;
  Map<(int,int),List<CreativeCard>> _bins={};
  final _worldBins=RenderBinCache<CreativeCard>();
  Expando<List<(Object,ui.Image?)>> _binMetadata=Expando();
  Timer? _zoomTimer;double? _lastZoom;
  @override void dispose(){_zoomTimer?.cancel();super.dispose();}
  @override Widget build(BuildContext context){
    final board=widget.board,index=widget.index,assetDigest=widget.assetDigest,origin=widget.origin,zoom=widget.zoom,viewport=widget.viewport,dpr=widget.dpr,scheme=widget.scheme,images=widget.images,isBusy=widget.isBusy;
    if(viewport.isEmpty)return const SizedBox.expand();
    if(_lastZoom!=zoom){_lastZoom=zoom;_zoomTimer?.cancel();
    void settle(){if(!mounted)return;if(SettledTiles.interacting||isBusy()){_zoomTimer=Timer(const Duration(milliseconds:200),settle);return;}final before=_zoomLatch.update(zoom,settle:false);final after=_zoomLatch.update(zoom,settle:true);if(before!=after)setState((){});}
    _zoomTimer=Timer(const Duration(milliseconds:200),settle);}
    final cacheZoom=_zoomLatch.navigate(zoom,hold:SettledTiles.interacting||isBusy());
    final imageChanged=images.length!=_previewImages.length||images.entries.any((e)=>!identical(_previewImages[e.key],e.value));
    final styleChanged=_previewScheme!=scheme||_previewDpr!=dpr||imageChanged;
    if(styleChanged){_previewScene=Object();_previewCards.clear();}
    if(!styleChanged&&identical(_previewIndex,index)&&_previewCount>=0&&_previewCount<index.ordered.length){
      for(final c in index.ordered.skip(_previewCount)){
        if(c.container||(c.kind=='Ink'&&c.fields['tool']=='highlighter'))continue;
        final region=BoardSpatialIndex.paintBounds(board,c).inflate(32);
        _previewCards[c.id]=(region,c.renderIdentity);
        if(c.kind=='Ink'){SettledTiles.appendPreviewRegion(_previewScene,region,(canvas)=>_CreativePainter.paintRetainedInk(canvas,c,board.visualRect(c),tier:0,dpr:dpr));}
        else{SettledTiles.invalidatePreviewRegion(_previewScene,region);}
      }
      _previewCount=index.ordered.length;
    }else if(styleChanged||!identical(_previewIndex,index)||_previewCount!=index.ordered.length){
      final next=<String,(Rect,Object)>{};
      for(final c in index.ordered){if(c.container||(c.kind=='Ink'&&c.fields['tool']=='highlighter'))continue;
        final region=BoardSpatialIndex.paintBounds(board,c).inflate(32);
        final digest=c.renderIdentity;next[c.id]=(region,digest);
        final prior=_previewCards[c.id];
        if(styleChanged)continue;
        if(prior!=null){if(prior!=(region,digest)){SettledTiles.invalidatePreviewRegion(_previewScene,prior.$1);SettledTiles.invalidatePreviewRegion(_previewScene,region);}}
        else if(identical(_previewIndex,index)&&c.kind=='Ink'){
          SettledTiles.appendPreviewRegion(_previewScene,region,(canvas)=>_CreativePainter.paintRetainedInk(canvas,c,board.visualRect(c),tier:0,dpr:dpr));
        }else{SettledTiles.invalidatePreviewRegion(_previewScene,region);}
      }
      for(final e in _previewCards.entries){if(!next.containsKey(e.key))SettledTiles.invalidatePreviewRegion(_previewScene,e.value.$1);}
      // A change to z-order invalidates overlapping regions even if the cards
      // themselves have identical contents.
      if(!styleChanged&&!identical(_previewIndex,index)){
        final oldOrder=_previewCards.keys.where(next.containsKey).toList(),newOrder=next.keys.where(_previewCards.containsKey).toList();
        if(oldOrder.length==newOrder.length){for(var i=0;i<oldOrder.length;i++){if(oldOrder[i]!=newOrder[i]){SettledTiles.invalidatePreviewRegion(_previewScene,_previewCards[oldOrder[i]]!.$1);SettledTiles.invalidatePreviewRegion(_previewScene,next[newOrder[i]]!.$1);}}}
      }
      _previewCards=next;_previewIndex=index;_previewCount=index.ordered.length;_previewScheme=scheme;_previewDpr=dpr;
      _previewImages=Map<String,ui.Image>.of(images);
    }
    // Keep the world tile size stable at overview zoom, but bound the number
    // of visible tiles even on a very wide/infinite board.
    var tile=SettledTiles.settledSpan(cacheZoom*dpr);
    final view=Rect.fromPoints(-origin/zoom,(Offset(viewport.width,viewport.height)-origin)/zoom);
    while((viewport.width/zoom/tile+2)*(viewport.height/zoom/tile+2)>256){tile*=2;}
    final warm=view.inflate(tile);
    final left=(warm.left/tile).floor(),right=(warm.right/tile).floor(),top=(warm.top/tile).floor(),bottom=(warm.bottom/tile).floor();
    final grid=(tile,left,right,top,bottom);
    if(!identical(_binIndex,index)||_binCount!=index.ordered.length||_binGrid!=grid||imageChanged){
      SettledTiles.gridRebuilds++;
      final bins=<(int,int),List<CreativeCard>>{};
      if(!identical(_binIndex,index)||imageChanged){_worldBins.clear();_binMetadata=Expando();}
      else if(_binCount<index.ordered.length){for(final card in index.ordered.skip(math.max(0,_binCount))){_worldBins.invalidate(BoardSpatialIndex.paintBounds(board,card).inflate(32));}}

      // World-cell membership survives camera movement and revisiting LODs.
      for(var y=top;y<=bottom;y++)for(var x=left;x<=right;x++){
        final world=Rect.fromLTWH(x*tile,y*tile,tile,tile);
        final members=_worldBins.obtain(world,()=>[for(final card in index.query(world.inflate(32)))if(!card.container&&!(card.kind=='Ink'&&card.fields['tool']=='highlighter')&&BoardSpatialIndex.paintBounds(board,card).inflate(32).overlaps(world))card]);
        if(members.isEmpty)continue;
        bins[(x,y)]=members;
      }
      _binIndex=index;_binCount=index.ordered.length;_binGrid=grid;_bins=bins;
    }else{SettledTiles.gridReuses++;}
    final bins=_bins;
    List<(Object,ui.Image?)> metadata(List<CreativeCard> members)=>_binMetadata[members]??=
        [for(final card in members)(card.renderIdentity,images[card.asset])];
    SettledTiles.recordScene('Creative Board',index.strokeCount,index.pointCount,bins.length);
    final detailScale=math.pow(2.0,(math.log(cacheZoom)/math.ln2*2).round()/2).toDouble();
    return RepaintBoundary(child:Stack(clipBehavior:Clip.hardEdge,children:[for(final entry in bins.entries)
      Positioned(key:ValueKey((tile,entry.key)),left:origin.dx+entry.key.$1*tile*zoom,top:origin.dy+entry.key.$2*tile*zoom,
        width:tile*zoom,height:tile*zoom,child:FittedBox(fit:BoxFit.fill,child:SizedBox(width:tile,height:tile,
          child:SettledTile(size:Size.square(tile),physicalScale:cacheZoom*dpr,isBusy:isBusy,prefetch:true,previewScene:_previewScene,worldViewport:view,gridReplaced:()=>_binGrid?.$1!=tile,
            worldRect:Rect.fromLTWH(entry.key.$1*tile,entry.key.$2*tile,tile,tile),painter:_BoardTilePainter(board,entry.value,
            metadata(entry.value),Rect.fromLTWH(entry.key.$1*tile,entry.key.$2*tile,tile,tile),RenderLod.tier(cacheZoom),dpr,detailScale,scheme,images,assetDigest)))))]));
  }
}
class _BoardTilePainter extends AppendableTilePainter{
  _BoardTilePainter(this.board,this.cards,this.signature,this.world,this.tier,this.dpr,this.detailScale,this.scheme,this.images,this.assetDigest)
      : revision=board.renderRevision.value;
  final int revision;
  final Future<String?> Function(String) assetDigest;
  @override bool get cacheSnapshotValid => revision==board.renderRevision.value;
  @override Object get identityMembership => signature;
  @override Object get identityStyle => (world,tier,dpr,detailScale,scheme.onSurface,scheme.primary);
  @override Future<String?> prepareIdentity(bool Function() current) async {
    final stable=<String>[];
    for(var i=0;i<cards.length;i++){
      if(i>0&&i%32==0)await Future<void>.delayed(Duration.zero);
      if(!current())return null;
      final card=cards[i],asset=card.asset,image=signature[i].$2;
      if(asset!=null&&image==null)return null;
      final content=BoardSpatialIndex.preparedDigest(card)??await BoardSpatialIndex.prepareDigest(card);
      if(!current())return null;
      if(asset==null){stable.add(content);continue;}
      final digest=await assetDigest(asset);
      if(digest==null||!current())return null;
      stable.add('$content:$digest:${image!.width}:${image.height}');
    }
    final payload=[cards.any((c)=>c.kind=='Ink'&&c.fields['tool']=='pencil')?'board-hard-pencil46':'board-brush39',world.left,world.top,world.width,world.height,tier,dpr,detailScale,scheme.onSurface.toARGB32(),scheme.primary.toARGB32(),stable];
    return stable.length>32?await compute(tileDigest,payload):tileDigest(payload);
  }
  final CreativeBoardData board;final List<CreativeCard> cards;final List<(Object,ui.Image?)> signature;final Rect world;final int tier;final double dpr,detailScale;
  final ColorScheme scheme;final Map<String,ui.Image> images;
  @override void paint(Canvas canvas,Size size)=>paintRegion(canvas,size,Offset.zero&size);
  @override void paintRegion(Canvas canvas,Size size,Rect region){canvas.save();canvas.clipRect(region,doAntiAlias:false);canvas.translate(-world.left,-world.top);
    _CreativePainter.drawContent(canvas,board,cards,images,scheme.onSurface,scheme.primary,viewport:region.shift(world.topLeft),detailScale:detailScale,dpr:dpr,cardsOnly:true,inkTier:tier);canvas.restore();}
  bool _sameStyle(_BoardTilePainter old)=>identical(board,old.board)&&world==old.world&&tier==old.tier&&dpr==old.dpr&&detailScale==old.detailScale&&scheme==old.scheme;
  @override bool canReusePreview(covariant _BoardTilePainter old){
    if(world!=old.world||scheme!=old.scheme||signature.length!=old.signature.length)return false;
    if(identical(signature,old.signature))return true;
    for(var i=0;i<signature.length;i++){if(signature[i]!=old.signature[i])return false;}
    return true;
  }
  @override bool shouldRepaint(covariant _BoardTilePainter old){if(!_sameStyle(old)||signature.length!=old.signature.length)return true;if(identical(signature,old.signature))return false;for(var i=0;i<signature.length;i++){if(signature[i]!=old.signature[i])return true;}return false;}
  @override CustomPainter? appendedSince(covariant _BoardTilePainter previous){
    if(!_sameStyle(previous)||signature.length<=previous.signature.length)return null;
    for(var i=0;i<previous.signature.length;i++){if(signature[i]!=previous.signature[i])return null;}
    final tail=cards.sublist(previous.signature.length);
    if(tail.any((c)=>c.kind!='Ink'))return null;
    return _BoardTilePainter(board,tail,signature.sublist(previous.signature.length),world,tier,dpr,detailScale,scheme,images,assetDigest);
  }
}
/// Incremental wet-ink preview for long dense sketches on midrange tablets.
/// The underlying points list is unchanged, so saved/undone strokes retain
/// every sample. Retain flat vector chunks to avoid nested picture chains.
class _BoardLiveInkCache {
  final chunks=<ui.Picture>[];int next=1;
  final shared=LiveInkCache();Map<String,dynamic>? sharedStroke;
  void clear(){for(final part in chunks){part.dispose();}chunks.clear();next=1;shared.clear();sharedStroke=null;}
  static void segments(Canvas canvas,List<Offset> points,List<double> pressures,Color color,double width,int from,int until){
    final paint=Paint()..color=color..style=PaintingStyle.stroke
      ..strokeCap=StrokeCap.round..strokeJoin=StrokeJoin.round;
    double factor(int i)=>i<pressures.length?pressureWidth(pressures[i]):1;
    for(var i=from;i<until;i++){
      final prev=points[i-1],next=points[i];
      final start=i==1?prev:Offset.lerp(prev,points[i-2],.325)!;
      final end=Offset.lerp(prev,next,.675)!;
      paint.strokeWidth=width*(factor(i-1)+factor(i))/2;
      canvas.drawPath(Path()..moveTo(start.dx,start.dy)
        ..quadraticBezierTo(prev.dx,prev.dy,end.dx,end.dy),paint);
      if(i==points.length-1)canvas.drawLine(end,next,paint);
    }
  }
  void paint(Canvas canvas,List<Offset> points,List<double> pressures,Color color,double width,{String tool='pen',int tier=0,double dpr=1,bool pressureSensitive=true}){
    if(points.isEmpty){if(chunks.isNotEmpty||sharedStroke!=null)clear();return;}
    if(_CreativePainter.sharedBrush(tool)){
      sharedStroke??=_CreativePainter.brushData(tool,color,width,const [],const [],pressureSensitive:pressureSensitive);
      var saved=sharedStroke!['points'] as List;
      if(saved.length>points.length){clear();sharedStroke=_CreativePainter.brushData(tool,color,width,const [],const [],pressureSensitive:pressureSensitive);saved=sharedStroke!['points'] as List;}
      for(var i=saved.length;i<points.length;i++){saved.add([points[i].dx,points[i].dy,i<pressures.length?pressures[i]:1.0]);}
      shared.paint(canvas,const Size(1,1),sharedStroke!,false,tier:tier,dpr:dpr);return;
    }
    final highlight=tool=='highlighter';
    if(tier!=0&&!highlight){final indices=RenderLod.samples(points,pressures,width,tier,dpr);_CreativePainter.inkStroke(canvas,[for(final i in indices)points[i]],color,width,[if(pressures.isNotEmpty)for(final i in indices)i<pressures.length?pressures[i]:1.0]);return;}
    if(next>points.length)clear();
    if(points.length==1){if(highlight){canvas.drawLine(points.first,points.first+const Offset(.01,0),Paint()..color=color.withValues(alpha:color.a*.35)..strokeWidth=width..strokeCap=StrokeCap.square);}else{canvas.drawCircle(points.first,width*(pressures.isEmpty?1.0:pressureWidth(pressures.first))/2,Paint()..color=color);}return;}
    if(highlight){
      // Draw a single translucent path even when the user draws back over
      // the same place. Do not paint each segment with separate alpha.
      final selected=RenderLod.samples(points,const [],width,tier,dpr);
      final path=smoothInkPath([for(final i in selected)points[i]],.65);
      canvas.drawPath(path,Paint()..color=color.withValues(alpha:color.a*.35)
        ..style=PaintingStyle.stroke..strokeWidth=width
        ..strokeCap=StrokeCap.square..strokeJoin=StrokeJoin.round);
      return;
    }
    const size=12;
    while(next+size<=points.length-1){
      final recorder=ui.PictureRecorder();
      segments(Canvas(recorder),points,pressures,color,width,next,next+size);
      chunks.add(recorder.endRecording());next+=size;
    }
    for(final part in chunks){canvas.drawPicture(part);}
    segments(canvas,points,pressures,color,width,next,points.length);
  }
}
class _BoardActiveInk extends CustomPainter{
  _BoardActiveInk(this.origin,this.zoom,this.points,this.pressure,this.color,this.width,this.tool,this.cache,Listenable repaint,{this.dpr=1,this.pressureSensitive=true}):super(repaint:repaint);
  final bool pressureSensitive;
  final Offset origin;final double zoom,width;final List<Offset> points;final List<double> pressure;final Color color;final String tool;final double dpr;
  final _BoardLiveInkCache cache;
  @override void paint(Canvas canvas,Size size){canvas.save();canvas.translate(origin.dx,origin.dy);canvas.scale(zoom);cache.paint(canvas,points,pressure,color,width,tool:tool,tier:RenderLod.tier(zoom),dpr:dpr,pressureSensitive:pressureSensitive);canvas.restore();}
  @override bool shouldRepaint(covariant _BoardActiveInk oldDelegate)=>true;
}
class _MiniPainter extends CustomPainter{
  _MiniPainter(this.board,this.origin,this.zoom,this.viewport,this.scheme,this.index);
  final BoardSpatialIndex index;
  static final _outlines=Expando<(int,Path)>();
  final CreativeBoardData board;final Offset origin;final double zoom;final Size viewport;final ColorScheme scheme;
  @override void paint(Canvas canvas,Size size){canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero&size,const Radius.circular(8)),Paint()..color=scheme.surface);final view=Rect.fromPoints(-origin/zoom,(Offset(viewport.width,viewport.height)-origin)/zoom);final bounds=index.bounds.expandToInclude(view).inflate(15);final k=math.min((size.width-8)/bounds.width,(size.height-8)/bounds.height);canvas.save();canvas.translate(4,4);canvas.scale(k);canvas.translate(-bounds.left,-bounds.top);final cardPaint=Paint()..color=scheme.primary.withValues(alpha:.28);var cached=_outlines[index];if(cached==null||cached.$1!=index.ordered.length){cached=(index.ordered.length,_miniOutline(index));_outlines[index]=cached;}canvas.drawPath(cached.$2,cardPaint);canvas.drawRect(view,Paint()..color=scheme.primary..strokeWidth=1.4/k..style=PaintingStyle.stroke);canvas.restore();}
  static Path _miniOutline(BoardSpatialIndex index){final path=Path();for(final c in index.ordered){path.addRect(index.board.visualRect(c));}return path;}
  @override bool shouldRepaint(covariant _MiniPainter oldDelegate)=>true;
}
