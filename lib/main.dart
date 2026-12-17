import 'updates.dart';
import 'dart:async';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show LicenseRegistry, LicenseEntryWithLineBreaks, compute, defaultTargetPlatform;
import 'package:flutter/scheduler.dart';
import 'board.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'model.dart';
import 'windows_platform.dart';
import 'responsive_layout.dart';
import 'desktop_workspace.dart';
import 'library_visibility.dart';
import 'frame_diagnostics.dart';
import 'smooth_wheel.dart';
import 'stationery_cover.dart';
import 'native_pdf.dart';
import 'sync.dart';
import 'editor.dart';
import 'easy_writing_pad.dart';
import 'settled_tiles.dart';
import 'luna_document_formats.dart';
import 'cloud_login.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> main() async {
  if(Platform.isWindows){LunaWheelBinding();HardwareKeyboard.instance.addHandler(cancelWheelOnKey);}else{WidgetsFlutterBinding.ensureInitialized();}
  WindowsPlatform.install();
  if(Platform.isWindows)await LunaWheelInput.refresh();
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('lib/LICENSE-SABER.txt');
    yield LicenseEntryWithLineBreaks(const ['Saber (Creative Board code)'], text);
  });
  final dir=await WindowsPlatform.vaultDirectory();
  final vault=Vault(File('${dir.path}/luna-vault.json'));
  try {await vault.loadAsync();} catch(e){runApp(MaterialApp(home:Scaffold(body:Center(child:Padding(padding:const EdgeInsets.all(24),child:Text('Could not open the local library. No files were overwritten.\n$e'))))));return;}
  final sync=SyncEngine(vault); await sync.load(); runApp(NotesApp(vault:vault,sync:sync));
  final token=Platform.environment['NOTES_HEALTH'];
  if(Platform.isWindows&&token!=null&&RegExp(r'^[0-9a-f]{32}$').hasMatch(token)){
    WidgetsBinding.instance.addPostFrameCallback((_){
      try{File('${File(Platform.resolvedExecutable).parent.path}/.health-$token').createSync(exclusive:true);}
      on FileSystemException{/* The installer will retain the previous registration. */}
    });
  }
}
Duration lunaMotionDuration(BuildContext context)=> (MediaQuery.of(context).disableAnimations|| (Theme.of(context).extension<GlassSettings>()?.reduceMotion??false))?Duration.zero:const Duration(milliseconds:300);
class NotesApp extends StatefulWidget {
  const NotesApp({super.key,required this.vault,required this.sync});final Vault vault;final SyncEngine sync;
  @override State<NotesApp> createState()=>_NotesAppState();
}
class _NotesAppState extends State<NotesApp> with WidgetsBindingObserver {
  final wheelRouteObserver=LunaWheelRouteObserver();
  Object? titleBarSignature;late Object signature;late ThemeData light,dark;late ThemeMode mode;
  Vault get vault=>widget.vault;
  Object get appearanceSignature=>(vault.accent,vault.blur,vault.opacity,vault.dark,vault.preferences['theme'],vault.preferences['reduceTransparency'],vault.preferences['reduceMotion'],vault.preferences['amoledBlack'],vault.preferences['glassMode']);
  void updateTheme(){signature=appearanceSignature;light=themeFor(vault,false);dark=themeFor(vault,true);mode=switch(vault.preferences['theme']){'system'=>ThemeMode.system,'dark'=>ThemeMode.dark,'light'=>ThemeMode.light,_=>vault.dark?ThemeMode.dark:ThemeMode.system};}
  void refreshTheme(){if(mounted&&signature!=appearanceSignature)setState(updateTheme);}
  @override void initState(){super.initState();updateTheme();vault.addListener(refreshTheme);WidgetsBinding.instance.addObserver(this);final cache=PaintingBinding.instance.imageCache;cache.maximumSizeBytes=80*1024*1024;cache.maximumSize=120;}
  @override void didUpdateWidget(covariant NotesApp old){super.didUpdateWidget(old);if(old.vault!=vault){old.vault.removeListener(refreshTheme);vault.addListener(refreshTheme);updateTheme();}}
  @override void didChangeAppLifecycleState(AppLifecycleState state){if(Platform.isWindows){if(state==AppLifecycleState.resumed){unawaited(LunaWheelInput.refresh());}else{LunaWheelMotion.cancelAll();}}}
  @override void didHaveMemoryPressure(){PaintingBinding.instance.imageCache.clear();InkPainter.clearCache();vault.clearHydrationCache();}
  @override void dispose(){WidgetsBinding.instance.removeObserver(this);vault.removeListener(refreshTheme);super.dispose();}
  @override Widget build(BuildContext context)=>MaterialApp(title:'Notes',debugShowCheckedModeBanner:false,scrollBehavior:const LunaWheelBehavior(),navigatorObservers:Platform.isWindows?[wheelRouteObserver]:const [],themeMode:mode,theme:light,darkTheme:dark,builder:(context,child){if(Platform.isWindows){final theme=Theme.of(context);final dark=theme.brightness==Brightness.dark;final color=lunaWorkspaceBackground(context);final sig=(dark,color);if(titleBarSignature!=sig){titleBarSignature=sig;WidgetsBinding.instance.addPostFrameCallback((_){if(mounted)unawaited(WindowsPlatform.updateTitleBar(dark,color.toARGB32()));});}}return child??const SizedBox.shrink();},localizationsDelegates:const [GlobalMaterialLocalizations.delegate,GlobalCupertinoLocalizations.delegate,GlobalWidgetsLocalizations.delegate,FlutterQuillLocalizations.delegate],home:Library(vault:vault,sync:widget.sync,desktopWorkspaceEnabled:Platform.isWindows));
}
ThemeData themeFor(Vault v,bool dark){final amoled=dark&&v.preferences['amoledBlack']==true;final bg=amoled?Colors.black:(dark?const Color(0xff161618):Colors.white);final surface=amoled?Colors.black:(dark?const Color(0xff242427):const Color(0xfffafafc));final a=Color(v.accent);final fg=dark?const Color(0xffeeeeef):const Color(0xff202124);final muted=dark?const Color(0xffb9b9bf):const Color(0xff57585e);final accentText=dark?a:Color.lerp(a,Colors.black,a.computeLuminance() > .25 ? .42 : 0.0)!;final scheme=ColorScheme.fromSeed(seedColor:a,brightness:dark?Brightness.dark:Brightness.light).copyWith(primary:a,onPrimary:Colors.white,surface:bg,onSurface:fg,onSurfaceVariant:muted,surfaceTint:Colors.transparent,surfaceContainerLow:surface,surfaceContainer:surface,surfaceContainerHigh:surface,surfaceContainerHighest:surface,surfaceContainerLowest:bg);return ThemeData(useMaterial3:true,colorScheme:scheme,textButtonTheme:TextButtonThemeData(style:TextButton.styleFrom(foregroundColor:accentText)),scaffoldBackgroundColor:bg,listTileTheme:ListTileThemeData(shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12))),appBarTheme:AppBarTheme(backgroundColor:bg,surfaceTintColor:Colors.transparent,elevation:0,scrolledUnderElevation:0),iconTheme:IconThemeData(size:22,color:fg),iconButtonTheme:IconButtonThemeData(style:ButtonStyle(foregroundColor:WidgetStateProperty.resolveWith<Color?>((states)=>states.contains(WidgetState.disabled)?muted.withValues(alpha:.45):fg))),popupMenuTheme:PopupMenuThemeData(color:surface,iconColor:fg,textStyle:TextStyle(color:fg),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(18))),textTheme:(dark?ThemeData.dark():ThemeData.light()).textTheme.apply(bodyColor:fg,displayColor:fg),cardTheme:CardThemeData(color:surface,surfaceTintColor:Colors.transparent,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(18))),dialogTheme:DialogThemeData(backgroundColor:surface,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(26))),extensions:[GlassSettings(v.preferences['reduceTransparency']==true?0:v.blur,v.preferences['reduceTransparency']==true?1:v.opacity,reduceMotion:v.preferences['reduceMotion']==true,liquid:v.preferences['glassMode']=='glass')]);}
const accents=[defaultAccentColor,0xff4389ef,0xff9270da,0xff45a77b,0xffdc777e,0xffd47743,0xffcf4545,0xff289caa,0xff555760,0xff9b785d];
class Library extends StatefulWidget {
  const Library({super.key,required this.vault,required this.sync,this.desktopWorkspaceEnabled=false,this.desktopPrepare});final Vault vault;final SyncEngine sync;final bool desktopWorkspaceEnabled;final Future<Json> Function(Json)? desktopPrepare;
  @override State<Library> createState()=>_LibraryState();
}
class _LibraryState extends State<Library> with WidgetsBindingObserver {
  Vault get v=>widget.vault;SyncEngine get s=>widget.sync;String filter='home';String search='';bool searching=false;bool list=false;Timer? timer; DateTime lastTick=DateTime.now(); final syncAnchor=GlobalKey(); bool sidebar=true;bool mobileSidebar=false; final Set<String> selection={};
  void toggleSelection(String id)=>setState((){if(!selection.add(id))selection.remove(id);});
  Future<void> batch(String action) async {final ids=selection.toList();if(action=='move'&&ids.any((id)=>v.records[id]?['kind']=='board')&&ids.any((id)=>v.records[id]?['kind']=='note')){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Select notes or boards separately to move them.')));return;}if(action=='move'&&ids.every((id)=>v.records[id]?['kind']=='board')){await moveBoards(ids);return;}if(action=='move'){final target=await showDialog<String>(context:context,builder:(c)=>LunaSimpleDialog(title:const Text('Move selected notes'),children:[SimpleDialogOption(onPressed:()=>Navigator.pop(c,''),child:const Text('Uncategorized')),...folders.map((f)=>SimpleDialogOption(onPressed:()=>Navigator.pop(c,f['id']),child:Text(f['title'] as String)))]));if(target==null)return;for(final id in ids){final r=v.records[id];if(r!=null&&r['deleted']!=true&&r['trash']!=true)v.save({...r,'folder':target});}}else if(action=='restore'){for(final id in ids){if(v.records[id]?['trash']==true)v.trash(id,false);}}else{if(!await confirm(filter=='trash'?'Delete permanently?':'Delete selected?','${ids.length} selected items.'))return;for(final id in ids){final r=v.records[id];if(r==null||r['deleted']==true)continue;if(r['trash']==true){v.erase(id);}else{v.trash(id,true);}}}if(mounted)setState(selection.clear);s.sync();}
  Widget selectionBar(List<Json> items)=>Pill(child:Row(children:[IconButton(onPressed:()=>setState(selection.clear),icon:const Icon(Icons.close)),Expanded(child:Text('${selection.length} selected')),TextButton(onPressed:()=>setState((){final ids=items.map((r)=>r['id'] as String).toSet();if(selection.containsAll(ids)){selection.clear();}else{selection.addAll(ids);}}),child:const Text('Select all')),if(filter=='trash')IconButton(onPressed:()=>batch('restore'),icon:const Icon(Icons.restore),tooltip:'Restore')else IconButton(onPressed:()=>batch('move'),icon:const Icon(Icons.folder_open),tooltip:'Move to folder'),IconButton(onPressed:()=>batch('delete'),icon:const Icon(Icons.delete_outline),tooltip:'Delete')]));
  StreamSubscription<List<String>>? dropSubscription;
  bool handlingDrop=false;
  Future<void> handleLibraryDrop(List<String> paths)async{
    if(!mounted||ModalRoute.of(context)?.isCurrent!=true||opening||handlingDrop||paths.isEmpty)return;
    if(widget.desktopWorkspaceEnabled&&v.activeId!=null&&notesDropKind(paths.first)!=NotesDropKind.pdf&&notesDropKind(paths.first)!=NotesDropKind.note)return;
    handlingDrop=true;
    try{
      final path=paths.first;
      if(notesDropKind(path)==NotesDropKind.pdf){await importPdfFromLibrary(droppedPath:path);}
      else if(notesDropKind(path)==NotesDropKind.note){
        if(widget.desktopWorkspaceEnabled&&!await closeDesktop())return;
        final file=File(path);if(await file.length()>128*1024*1024)throw const FormatException('Package exceeds 128 MiB');
        final record=await compute(LunaNativePackage.decodeRecovery,await file.readAsBytes());
        if(!mounted)return;
        if(mediaSlots(record).any((slot)=>slot.key[slot.value] is Map)){
          final config=s.config;if(config==null||config.account!=v.account)throw const FormatException('Connect the original Nextcloud account to recover attachments');
          final dav=Dav(config,vault:v);try{await dav.hydrate(record);}finally{dav.close();}
        }
        if(!mounted)return;
        final yes=await showDialog<bool>(context:context,builder:(c)=>LunaAlertDialog(title:Text('Import ${titleOf(record)}'),content:const Text('Import this document as a new editable copy?'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Import'))]));
        if(yes==true&&mounted){LunaNativePackage.importRecordAsCopy(v,record);refresh();}
      }else{ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Drop a PDF or .luna document in the library. Drop photos and audio into an open note or board.')));}
      if(paths.length>1&&mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('The library imports one dropped document at a time.')));
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Import failed: $e')));}finally{handlingDrop=false;}
  }
  final keyScaffold=GlobalKey<ScaffoldState>();final searchController=TextEditingController();final libraryTitleProgress=ValueNotifier<double>(0);
  @override void initState(){super.initState();
    if(Platform.isWindows||Platform.isAndroid){
      updates.safe=()=>safeUpdate;updates.offer=offerUpdate;unawaited(updates.recover());
      updateTimer=Timer(const Duration(seconds:8),(){pollUpdates();updateTimer=Timer.periodic(const Duration(minutes:1),(_)=>pollUpdates());});
    }
    if(widget.desktopWorkspaceEnabled){final prefs=v.preferences['desktopLayout'];final layout=prefs is Map?prefs:const {};desktopNavWidth=desktopPreferenceWidth(layout['navWidth'],212,180,300);desktopListWidth=desktopPreferenceWidth(layout['listWidth'],280,220,440);desktopNavVisible=true;desktopListVisible=true;desktopGallery=layout['gallery']==true;HardwareKeyboard.instance.addHandler(desktopWorkspaceKey);}if(Platform.isWindows){dropSubscription=WindowsPlatform.drops.listen((paths)=>unawaited(handleLibraryDrop(paths)));}WidgetsBinding.instance.addObserver(this);v.addListener(refresh);s.addListener(refresh);timer=Timer.periodic(const Duration(seconds:5),(_){if(WidgetsBinding.instance.lifecycleState!=AppLifecycleState.resumed||!v.autoSync||updates.installing||s.busy||v.inkInProgress)return;final active=v.activeId;if(active!=null&&v.afterEdit&&DateTime.now().difference(v.lastEdit).inSeconds>=3){if(v.records[active]?['kind']=='note'&&v.dirty(active)){s.sync(onlyId:active);}else if(v.records[active]?['kind']=='board'&&v.records.values.any((r)=>['board','boardTemplate','boardPreset'].contains(r['kind'])&&v.dirty(r['id'] as String)&&!s.conflicts.containsKey(r['id']))){s.sync();}}else if(active==null&&DateTime.now().difference(lastTick).inSeconds>=v.interval){lastTick=DateTime.now();s.sync();}});WidgetsBinding.instance.addPostFrameCallback((_){if(v.autoSync)s.sync();});}
  Timer? updateTimer;
  bool presenting=false;
  late final updates=Updates.of(v);
  bool get safeUpdate=>mounted&&updates.activeOperations==0&&WidgetsBinding.instance.lifecycleState==AppLifecycleState.resumed&&!searching&&!opening&&!handlingDrop&&!desktopTransition&&v.activeId==null&&!v.inkInProgress&&!s.busy;
  void pollUpdates(){
    if(!mounted||WidgetsBinding.instance.lifecycleState!=AppLifecycleState.resumed)return;
    unawaited(updates.check());
    if(!updates.busy&&updates.auto&&updates.due)offerUpdate();
  }
  void offerUpdate(){
    if(!safeUpdate||presenting||ModalRoute.of(context)?.isCurrent!=true||searchController.text.isNotEmpty||FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>()!=null)return;
    presenting=true;
    unawaited(presentUpdate(context,updates).whenComplete((){presenting=false;if(updates.due)updates.later(false);}));
  }
  bool refreshQueued=false,opening=false;
  void refresh(){if(!mounted||(!widget.desktopWorkspaceEnabled&&v.activeId!=null)||refreshQueued)return;refreshQueued=true;WidgetsBinding.instance.addPostFrameCallback((_){refreshQueued=false;if(mounted&&(widget.desktopWorkspaceEnabled||v.activeId==null))setState((){});});SchedulerBinding.instance.ensureVisualUpdate();}
  @override void didChangeAppLifecycleState(AppLifecycleState state){if(state==AppLifecycleState.resumed){if((Platform.isWindows||Platform.isAndroid)&&v.preferences["updates.pending"]!=null){unawaited(updates.recover());}else{pollUpdates();}if(v.activeId==null&&v.autoSync&&!updates.installing)s.sync();}else if(state==AppLifecycleState.paused||state==AppLifecycleState.hidden){lastTick=DateTime.now();}}
  @override void dispose(){WidgetsBinding.instance.removeObserver(this);updateTimer?.cancel();timer?.cancel();dropSubscription?.cancel();v.removeListener(refresh);s.removeListener(refresh);searchController.dispose();libraryTitleProgress.dispose();desktopFocus.dispose();if(widget.desktopWorkspaceEnabled)HardwareKeyboard.instance.removeHandler(desktopWorkspaceKey);super.dispose();}
  Iterable<Json> get notes=>v.records.values.where((r)=>['note','board'].contains(r['kind'])&&r['deleted']!=true);
  Iterable<Json> get folders=>v.records.values.where((r)=>r['kind']=='folder'&&r['deleted']!=true);
  bool uncategorized(Json r)=>r['folder']==''||v.records[r['folder']]==null||v.records[r['folder']]?['deleted']==true;
  final _searchTexts=Expando<String>('library search');final _previews=Expando<String>('library preview');final _desktopExcerpts=Expando<String>('desktop excerpts');
  String indexedText(Json r)=>_searchTexts[r]??= ('${r['title']} ${textOf(r)}').toLowerCase();
  String previewOf(Json r)=>_previews[r]??=textOf(r).trim();
  bool matches(Json r){if(filter=='trash')return r['trash']==true;if(r['trash']==true)return false;if(filter=='boards'||filter.startsWith('board:'))return r['kind']=='board'&&(filter=='boards'?libraryRootDocument(r,v.records):r['parentBoard']==filter.substring(6))&&(search.isEmpty||titleOf(r).toLowerCase().contains(search.toLowerCase()));if(filter=='home')return libraryRootDocument(r,v.records)&&(search.isEmpty||indexedText(r).contains(search.toLowerCase()));if(r['kind']=='board')return false;if(filter=='uncat'&&!uncategorized(r))return false;if(validId(filter)&&r['folder']!=filter)return false;return search.isEmpty||indexedText(r).contains(search.toLowerCase());}
  String get heading=>switch(filter){'home'=>'Home','all'=>'Notes','boards'=>'Creative boards','trash'=>'Recently deleted','uncat'=>'Uncategorized',_=>v.records[filter.startsWith('board:')?filter.substring(6):filter]?['title'] as String? ?? 'Folder'};
  void select(String id){if(filter!=id)libraryTitleProgress.value=0;setState((){if(filter!=id){filter=id;selection.clear();search='';searchController.clear();searching=false;}mobileSidebar=false;if(widget.desktopWorkspaceEnabled){desktopListVisible=true;desktopBrowse=true;}});if(widget.desktopWorkspaceEnabled)desktopPersist();}
  Future<void> open(Json r,{bool discardNewEmpty=false}) async {if(widget.desktopWorkspaceEnabled){await openDesktop(r);return;}if(opening)return;if(r['trash']==true){noteMenu(r);return;}if(r['kind']=='board'&&r['boardFolder']==true){select('board:${r['id']}');return;}
    Json? next=r;while(next!=null&&mounted){final current=next;final id=current['id'] as String;v.activeId=id;v.markOpened(id);try{Json? prepared;if(current['kind']=='note'){setState(()=>opening=true);try{prepared=await compute(prepareNoteOpeningForPage,{'record':current,'index':v.lastPages[id]??(current['lastPage'] as int? ?? 0)});}finally{if(mounted)setState(()=>opening=false);}if(!mounted)return;}final route=MaterialPageRoute<Json>(builder:(_)=>current['kind']=='board'?BoardEditor(vault:v,record:current):NoteEditor(vault:v,record:current,prepared:prepared));next=await Navigator.push<Json>(context,route);await route.completed;}finally{v.activeId=null;if(mounted){final saved=v.records[id];if(saved!=null)finishLocalDraft(id);refresh();if(v.records.containsKey(id)&&v.syncEligible(id)&&v.autoSync&&v.afterEdit)Future<void>.delayed(Duration.zero,()=>s.sync(onlyId:current['kind']=='note'?id:null));}}}}
  Future<void> importPdfFromLibrary({String? droppedPath})=>updates.protect(()=>_importPdf(droppedPath));
  Future<void> _importPdf(String? droppedPath)async{
    if(widget.desktopWorkspaceEnabled&&!await closeDesktop())return;
    String? savedId;
    try{
      final folder=folders.any((r)=>r['id']==filter)?filter:'';
      final imported=await PdfImporter.pick(context,paperWidth:defaultDocumentPaperWidth,droppedPath:droppedPath,commit:(pdf)async{
        final r=newNote(folder:folder,handwritten:true)..['title']=pdf.name..['pages']=pdf.pages..['pdfSources']={pdf.id:pdf.data};
        await persistPdfRecord(v,r);savedId=r['id'] as String;
      });
      if(imported==null||!mounted||savedId==null)return;
    }catch(e){if(mounted)await showPdfImportError(context,e);return;}
    if(mounted&&savedId!=null){refresh();try{await open(v.records[savedId]!);}catch(e){if(mounted)await showPdfImportError(context,const PdfImportFailure('open','PDF_SAVED_OPEN','The PDF was saved, but the editor could not open it. Reopen the note from the library.'));}}
  }
  Future<void> create() async {
    if(opening||desktopTransition)return;
    if(widget.desktopWorkspaceEnabled&&!await closeDesktop())return;
    if(!mounted)return;
    final folder=validId(filter)?filter:'';
    final board=filter=='boards'||filter.startsWith('board:');
    final list=board?false:await showDialog<bool>(context:context,builder:(c)=>LunaAlertDialog(
      title:const Text('New document'),content:Column(mainAxisSize:MainAxisSize.min,children:[
        ListTile(leading:const Icon(Icons.description_outlined),title:const Text('Note'),onTap:()=>Navigator.pop(c,false)),
        ListTile(leading:const Icon(Icons.checklist),title:const Text('List'),subtitle:const Text('Long paper'),onTap:()=>Navigator.pop(c,true)),
      ])));
    if(!mounted||list==null)return;
    final r=board?newBoard():list?newChecklist(folder):newNote(folder:folder,handwritten:false);
    if(filter.startsWith('board:'))r['parentBoard']=filter.substring(6);
    v.beginDraft(r,listStarter:list);
    await open(v.records[r['id']]!);
  }
  void finishLocalDraft(String id){
    if(s.conflicts.containsKey(id)||s.errors.containsKey(id))return;
    try{v.finalizeDraft(id);}catch(e){if(mounted)ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content:Text('Draft retained: $e')));}
  }
  Future<String?> ask(String title,{String initial=''}) async {String result=initial;return showDialog<String>(context:context,builder:(c)=>LunaAlertDialog(title:Text(title),content:TextFormField(initialValue:initial,autofocus:true,onChanged:(v)=>result=v,onFieldSubmitted:(v)=>Navigator.pop(c,v)),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,result),child:const Text('Save'))]));}
  Future<bool> confirm(String title,String description) async => await showDialog<bool>(context:context,builder:(c)=>LunaAlertDialog(title:Text(title),content:Text(description),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Confirm'))]))??false;
  Future<void> createBoardFolder() async {if(widget.desktopWorkspaceEnabled&&!await closeDesktop())return;final name=await ask('New board folder');if(name==null||name.trim().isEmpty)return;final r=newBoard()..['title']=name.trim()..['boardFolder']=true;if(filter.startsWith('board:'))r['parentBoard']=filter.substring(6);v.save(r);s.sync();}
  Future<void> newFolder() async {final name=await ask('New folder');if(name!=null&&name.trim().isNotEmpty)v.save(newFolderRecord(name.trim()));}
  Json newFolderRecord(String title)=>newFolderFactory(title);
  Future<String?> libraryActionMenu(Offset? at,WidgetBuilder content)=>at==null?showLunaSheet<String>(context:context,builder:content):showLunaPopup<String>(context,Rect.fromLTWH(at.dx,at.dy,1,1),(c,_)=>content(c),width:250,focusMenu:true);
  Future<void> folderMenu(Json f,{Offset? at}) async {final action=await libraryActionMenu(at,(c)=>SafeArea(child:Column(mainAxisSize:MainAxisSize.min,children:[ListTile(title:const Text('Rename folder'),leading:const Icon(Icons.edit_outlined),onTap:()=>Navigator.pop(c,'rename')),ListTile(title:const Text('Delete folder'),leading:const Icon(Icons.delete_outline),onTap:()=>Navigator.pop(c,'delete'))])));if(!mounted||action==null)return;if(widget.desktopWorkspaceEnabled&&desktopSelected!=null&&!await closeDesktop())return;if(action=='rename'){final n=await ask('Rename folder',initial:f['title'] as String);if(n!=null&&n.trim().isNotEmpty){final current=v.records[f['id']];if(current!=null&&current['deleted']!=true)v.save({...current,'title':n.trim()});}}if(action=='delete'&&await confirm('Delete folder?','Notes are retained and will appear in Uncategorized.')){v.erase(f['id'] as String);if(filter==f['id'])setState(()=>filter='all');}s.sync();}
  bool canMoveBoard(String id,String target){final seen=<String>{id};String? next=target;while(next!=null&&next.isNotEmpty){if(!seen.add(next))return false;next=v.records[next]?['parentBoard'] as String?;}return true;}
  Future<void> moveBoards(List<String> ids) async {final choices=notes.where((r)=>r['kind']=='board'&&r['boardFolder']==true&&r['trash']!=true&&ids.every((id)=>canMoveBoard(id,r['id'] as String))).toList();final target=await showDialog<String>(context:context,builder:(c)=>LunaSimpleDialog(title:const Text('Move to board folder'),children:[SimpleDialogOption(onPressed:()=>Navigator.pop(c,''),child:const Text('Creative boards root')),for(final r in choices)SimpleDialogOption(onPressed:()=>Navigator.pop(c,r['id'] as String),child:Text(titleOf(r)))]));if(target==null||!mounted)return;for(final id in ids){final r=v.records[id];if(r!=null&&r['trash']!=true&&r['deleted']!=true)v.moveBoard(id,target.isEmpty?null:target);}setState(selection.clear);s.sync();}
  Future<void> trashBoardTree(String id) async {final ids=<String>{id};bool changed=true;while(changed){changed=false;for(final r in notes){if(r['kind']=='board'&&ids.contains(r['parentBoard'])&&ids.add(r['id'] as String))changed=true;}}if(!await confirm('Move board and nested contents to Recently deleted?','${ids.length} board or folder records will be moved to Recently deleted and synchronized.'))return;for(final item in ids){if(v.records[item]?['trash']!=true)v.trash(item,true);}s.sync();}
  Future<void> noteMenu(Json r,{Offset? at}) async {r=v.records[r['id']]??r;final id=r['id'] as String;final trash=r['trash']==true;final action=await libraryActionMenu(at,(c)=>SafeArea(child:Column(mainAxisSize:MainAxisSize.min,children:[if(at!=null&&!trash)ListTile(leading:const Icon(Icons.open_in_new),title:const Text('Open'),onTap:()=>Navigator.pop(c,'open')),ListTile(title:Text(titleOf(r)),subtitle:Text(trash?'Recently deleted':'Note actions')),if(trash)ListTile(leading:const Icon(Icons.restore),title:const Text('Restore'),onTap:()=>Navigator.pop(c,'restore')),if(!trash)ListTile(leading:const Icon(Icons.folder_open),title:const Text('Move to folder'),onTap:()=>Navigator.pop(c,'move')),if(!trash)ListTile(leading:const Icon(Icons.edit_outlined),title:const Text('Rename'),onTap:()=>Navigator.pop(c,'rename')),if(!trash&&r['kind']=='board'&&notes.any((x)=>x['parentBoard']==id&&x['trash']!=true))ListTile(leading:const Icon(Icons.delete_sweep_outlined),title:const Text('Delete with nested contents'),onTap:()=>Navigator.pop(c,'deleteTree')),if(!trash)ListTile(leading:const Icon(Icons.push_pin_outlined),title:Text(v.preferences['pin-$id']==true?'Unpin':'Pin'),onTap:()=>Navigator.pop(c,'pin')),if(!trash)ListTile(leading:const Icon(Icons.copy_outlined),title:const Text('Duplicate'),onTap:()=>Navigator.pop(c,'duplicate')),if(!trash)ListTile(leading:const Icon(Icons.palette_outlined),title:const Text('Change cover'),onTap:()=>Navigator.pop(c,'cover')),ListTile(leading:const Icon(Icons.delete_outline),title:Text(trash?'Delete permanently':'Move to Recently deleted'),onTap:()=>Navigator.pop(c,'delete'))])));if(!mounted||action==null)return;if(action=='open'){await open(r);return;}if(widget.desktopWorkspaceEnabled&&desktopSelected!=null&&!await closeDesktop())return;if(action=='deleteTree'){await trashBoardTree(id);return;}if(action=='rename'){final name=await ask('Rename',initial:titleOf(r));final current=v.records[id];if(name!=null&&name.trim().isNotEmpty&&current!=null)v.save({...current,'title':name.trim()});}if(action=='move'&&r['kind']=='board'){await moveBoards([id]);return;}if(action=='pin')v.setPreference('pin-$id',v.preferences['pin-$id']!=true);if(action=='duplicate'){v.duplicateRecord(id);}if(action=='restore')v.trash(id,false);if(action=='delete'){if(trash){if(await confirm('Permanently delete?','This deletion will also sync to your other devices.'))v.erase(id);}else{v.trash(id,true);}}if(action=='move'){final target=await showDialog<String>(context:context,builder:(c)=>LunaSimpleDialog(title:const Text('Move to folder'),children:[SimpleDialogOption(onPressed:()=>Navigator.pop(c,''),child:const Text('Uncategorized')),...folders.map((f)=>SimpleDialogOption(onPressed:()=>Navigator.pop(c,f['id']),child:Text(f['title'] as String)))]));if(target!=null){final current=v.records[id];if(current!=null&&current['deleted']!=true)v.save({...current,'folder':target});}}if(action=='cover'){final chosen=await showStationerySettings(context,record:r,accent:v.accent,palette:coverColors);if(chosen!=null&&mounted){final current=v.records[id];if(current!=null&&current['deleted']!=true)v.save(stationerySettingsRecord(current,style:chosen.style,color:chosen.color,custom:chosen.custom));}}s.sync();}
  Future<void> cloudSettings() async {await Navigator.push(context,MaterialPageRoute(builder:(_)=>CloudSettings(sync:s)));s.sync();}
  Future<void> review(Conflict c) async {
    if(widget.desktopWorkspaceEnabled&&!await closeDesktop())return;
    if(c.corruptRemoteTag!=null){
      if(c.local==null){
        await showDialog<void>(context:context,builder:(ctx)=>LunaAlertDialog(title:const Text('Cloud document needs recovery'),content:Text('No valid local copy exists. Recover ${c.id}.json from Nextcloud Versions or a backup, then use Settings → Import Luna document and choose Restore original. The damaged cloud file will not be overwritten automatically.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Close'))]));
        return;
      }
      final repair=await confirm('Repair unreadable cloud copy?', 'Nextcloud returned invalid or incomplete data for ${titleOf(c.local!)} twice. The valid copy on this device can replace the damaged cloud copy. Any cloud-only edits may be lost. Other notes will not be changed.');
      if(repair&&mounted){await s.resolve(c,keepLocal:true);if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s.status)));}
      return;
    }
    final answer=await showDialog<bool>(context:context,builder:(ctx)=>LunaAlertDialog(title:const Text('Choose which version to keep'),content:SizedBox(width:500,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[const Text('Both copies changed since the last sync. Neither will be overwritten until you choose.'),const SizedBox(height:16),versionCard('On this device',c.local),const SizedBox(height:10),versionCard('On Nextcloud',c.remote?.data),const SizedBox(height:12),const Text('Keep local replaces the cloud copy. Keep cloud replaces the copy on this device.')]))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Later')),OutlinedButton(onPressed:c.local==null?null:()=>Navigator.pop(ctx,true),child:const Text('Keep local')),FilledButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Keep cloud'))]));if(answer==null||!mounted)return;if(await confirm(answer?'Replace cloud version?':'Replace local version?',answer?'Your local version will be uploaded to Nextcloud, replacing its current copy.':'The Nextcloud version will replace the copy on this device.')){await s.resolve(c,keepLocal:answer);if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s.status)));}}
  Widget versionCard(String name,Json? r)=>Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(border:Border.all(color:Colors.grey.shade400),borderRadius:BorderRadius.circular(12)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(name,style:const TextStyle(fontWeight:FontWeight.bold)),if(r==null||r['deleted']==true)const Text('Deleted / missing')else ...[Text(titleOf(r)),Text('Modified: ${DateTime.tryParse(r['modified'] as String)?.toLocal().toString().split('.').first ?? r['modified']}'),if(r['kind']=='note')... [Text('Pages: ${(r['pages'] as List).length} • ${r['trash']==true?'In trash':'Active'}'),Text('Ink strokes: ${(r['pages'] as List).fold<int>(0,(n,p)=>n+(p['ink'] as List).length)}'),Text('Folder: ${v.records[r['folder']]?['title'] ?? 'Uncategorized'}'),Row(children:[const Text('Cover: '),Container(width:22,height:16,color:stationeryColor(r,v.accent))]),Text(textOf(r).trim(),maxLines:5,overflow:TextOverflow.ellipsis)]] ]));
  Widget drawerItem(IconData icon,String label,String id,int count)=>ListTile(selected:filter==id,selectedTileColor:Color(v.accent).withValues(alpha:.10),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(18)),leading:Icon(icon),title:Text(label),trailing:Text('$count',style:const TextStyle(color:Colors.grey)),onTap:()=>select(id));
  Widget navigation(bool wide)=>Material(type:MaterialType.transparency,child:SafeArea(child:ListView(padding:const EdgeInsets.all(12),children:[Align(alignment:Alignment.centerLeft,child:headerAction(Icons.menu_open,'Close menu',()=>wide?setState(()=>sidebar=false):setState(()=>mobileSidebar=false))),drawerItem(Icons.home_outlined,'Home','home',notes.where((r)=>libraryRootDocument(r,v.records)).length),drawerItem(Icons.description_outlined,'Notes','all',notes.where((r)=>r['kind']=='note'&&r['trash']!=true).length),drawerItem(Icons.dashboard_outlined,'Creative boards','boards',notes.where((r)=>r['kind']=='board'&&r['trash']!=true&&libraryRootDocument(r,v.records)).length),drawerItem(Icons.delete_outline,'Recently deleted','trash',notes.where((r)=>r['trash']==true).length),const Divider(),const Padding(padding:EdgeInsets.symmetric(horizontal:12,vertical:6),child:Text('Folders')),drawerItem(Icons.folder_outlined,'Uncategorized','uncat',notes.where((r)=>r['kind']=='note'&&r['trash']!=true&&uncategorized(r)).length),for(final f in folders)ListTile(leading:const Icon(Icons.folder_outlined),title:Text(f['title'] as String),selected:filter==f['id'],trailing:IconButton(onPressed:()=>folderMenu(f),icon:const Icon(Icons.more_horiz)),onTap:()=>select(f['id'] as String)),ListTile(title:Text('New folder',style:TextStyle(color:Color(v.accent))),onTap:newFolder),const Divider(),ListTile(leading:const Icon(Icons.settings_outlined),title:const Text('Settings'),onTap:appearance)])));
  Widget tabletNavigation(bool rail){
    final entries=< (IconData,String,String,int)>[(Icons.home_outlined,'Home','home',notes.where((r)=>libraryRootDocument(r,v.records)).length),(Icons.description_outlined,'Notes','all',notes.where((r)=>r['kind']=='note'&&r['trash']!=true).length),(Icons.dashboard_outlined,'Creative boards','boards',notes.where((r)=>r['kind']=='board'&&r['trash']!=true&&libraryRootDocument(r,v.records)).length),(Icons.delete_outline,'Recently deleted','trash',notes.where((r)=>r['trash']==true).length),(Icons.folder_outlined,'Uncategorized','uncat',notes.where((r)=>r['kind']=='note'&&r['trash']!=true&&uncategorized(r)).length)];
    Widget action(IconData icon,String label,VoidCallback callback,{Key? key,Widget? glyph})=>rail?IconButton(key:key,tooltip:label,onPressed:callback,icon:glyph??Icon(icon,size:21),padding:EdgeInsets.zero):ListTile(key:key,dense:true,leading:glyph??Icon(icon,size:21),title:Text(label,maxLines:1,overflow:TextOverflow.ellipsis),onTap:callback);
    Widget entry((IconData,String,String,int) e)=>rail?desktopNavRow(e.$1,e.$2,e.$3,e.$4,rail:true):ListTile(
      dense:true,contentPadding:const EdgeInsets.symmetric(horizontal:8),horizontalTitleGap:8,minLeadingWidth:20,
      selected:filter==e.$3,selectedTileColor:Color(v.accent).withValues(alpha:.10),
      shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(18)),leading:Icon(e.$1,size:21),
      title:Tooltip(message:e.$2,child:Text(e.$2,maxLines:1,softWrap:false,overflow:TextOverflow.ellipsis)),
      trailing:Text('${e.$4}',style:const TextStyle(color:Colors.grey,fontSize:12)),onTap:()=>select(e.$3));
    return LunaFloatingPane(inset:EdgeInsets.fromLTRB(rail?4:8,8,rail?4:4,8),child:Column(children:[Padding(padding:EdgeInsets.symmetric(horizontal:rail?0:10,vertical:4),child:rail?IconButton(tooltip:'Expand Library',onPressed:()=>setState(()=>sidebar=true),icon:const Icon(Icons.keyboard_double_arrow_right,size:21),padding:EdgeInsets.zero):LunaPaneTitle(title:'Library',touch:true,tooltip:'Collapse Library',onCollapse:()=>setState(()=>sidebar=false))),Expanded(child:ListView(key:const PageStorageKey('tablet-library-scroll'),padding:EdgeInsets.symmetric(horizontal:rail?0:4),children:[for(final e in entries.take(4))entry(e),const Divider(),if(!rail)const Padding(padding:EdgeInsets.all(10),child:Text('Folders')),entry(entries.last),for(final f in folders)if(rail)desktopNavRow(Icons.folder_outlined,titleOf(f),f['id'] as String,0,rail:true,menu:()=>folderMenu(f))else ListTile(dense:true,contentPadding:const EdgeInsets.symmetric(horizontal:8),horizontalTitleGap:8,minLeadingWidth:20,leading:const Icon(Icons.folder_outlined,size:21),title:Tooltip(message:titleOf(f),child:Text(titleOf(f),maxLines:1,softWrap:false,overflow:TextOverflow.ellipsis)),selected:filter==f['id'],selectedTileColor:Color(v.accent).withValues(alpha:.18),trailing:IconButton(tooltip:'Folder actions',onPressed:()=>folderMenu(f),icon:const Icon(Icons.more_horiz)),onTap:()=>select(f['id'] as String)),action(Icons.create_new_folder_outlined,'New folder',newFolder)])),const Divider(height:1),action(Icons.cloud_outlined,'Synchronization',syncPopup,key:syncAnchor,glyph:s.busy?const SizedBox.square(dimension:20,child:CircularProgressIndicator(strokeWidth:2)):Badge(isLabelVisible:s.conflicts.isNotEmpty,label:Text('${s.conflicts.length}'),child:const Icon(Icons.cloud_outlined,size:20))),action(Icons.settings_outlined,'Settings',appearance),const SizedBox(height:4)]));
  }
  Future<void> appearance() async {
    if(widget.desktopWorkspaceEnabled){
      if(v.inkInProgress||desktopRoute!=null&&desktopLease?.readyToClose!=true){desktopBusyMessage();return;}
      try{desktopLease?.flush?.call();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Could not save document: $e')));return;}
      final duration=GlassSettings.of(context).reduceMotion||MediaQuery.of(context).disableAnimations?Duration.zero:const Duration(milliseconds:220);
      await Navigator.push(context,PageRouteBuilder<void>(transitionDuration:duration,reverseTransitionDuration:duration,pageBuilder:(_,__,___)=>Preferences(vault:v,sync:s,onCloud:cloudSettings,desktop:true),transitionsBuilder:(_,a,__,child)=>FadeTransition(opacity:a,child:child)));
      if(mounted&&desktopSelected!=null)desktopFocus.requestFocus();
    }else{await Navigator.push(context,MaterialPageRoute(builder:(_)=>Preferences(vault:v,sync:s,onCloud:cloudSettings)));}
  }
  Future<void> syncPopup() async {
    int page=0;bool expanded=true;final anchor=syncAnchor.currentContext;if(anchor==null)return;
    await showLunaPopup<void>(context,lunaAnchor(anchor),(ctx,_)=>SingleChildScrollView(child:Padding(padding:const EdgeInsets.all(12),child:ListenableBuilder(listenable:s,builder:(context,_)=>StatefulBuilder(builder:(context,update){final conflicts=s.conflicts.values.toList();final count=(conflicts.length+2)~/3;page=page.clamp(0,count>0?count-1:0).toInt();return Column(mainAxisSize:MainAxisSize.min,children:[Row(children:[const Expanded(child:Text('Synchronization',style:TextStyle(fontSize:18,fontWeight:FontWeight.w600))),headerTool(Icons.close,'Close',()=>Navigator.pop(ctx))]),Text(s.status),Text('${v.records.keys.where((id)=>v.syncEligible(id)&&!v.dirty(id)).length} synced · ${v.records.keys.where(v.dirty).length} pending'),ListTile(dense:true,contentPadding:EdgeInsets.zero,title:Text('${conflicts.length} conflicts'),trailing:Icon(expanded?Icons.expand_less:Icons.expand_more),onTap:()=>update(()=>expanded=!expanded)),if(expanded)...[for(final c in conflicts.skip(page*3).take(3))ListTile(dense:true,title:Text(c.local==null&&c.remote==null?'Recovery needed · ${c.id.substring(0,8)}':titleOf(c.local??c.remote!.data)),trailing:const Icon(Icons.chevron_right),onTap:s.busy?null:(){Navigator.pop(ctx);review(c);}),if(count>1)Row(mainAxisAlignment:MainAxisAlignment.center,children:[tool(Icons.chevron_left,'Previous',page>0?()=>update(()=>page--):null),Text('${page+1} / $count'),tool(Icons.chevron_right,'Next',page+1<count?()=>update(()=>page++):null)])],for(final e in s.errors.entries.take(3))ListTile(dense:true,title:Text(v.records[e.key]==null?'Remote file · ${e.key}':titleOf(v.records[e.key]!)),subtitle:Text(e.value)),if(widget.desktopWorkspaceEnabled)TextButton.icon(onPressed:s.busy?null:(){Navigator.pop(ctx);if(s.config==null){unawaited(cloudSettings());}else{unawaited(s.sync(manual:true));}},icon:const Icon(Icons.sync),label:const Text('Sync now')),TextButton(onPressed:(){Navigator.pop(ctx);cloudSettings();},child:const Text('Cloud settings'))]);})))),width:370,above:widget.desktopWorkspaceEnabled||LunaLayoutSpec.of(context).wideLibrary);
  }

  Future<void> sortMenu()async{final value=await showDialog<String>(context:context,builder:(c)=>LunaSimpleDialog(title:const Text('Sort by'),children:[for(final item in [('opened','Last opened'),('name','Name'),('created','Date created'),('modified','Date modified')])SimpleDialogOption(onPressed:()=>Navigator.pop(c,item.$1),child:Text(item.$2))]));if(value!=null&&mounted)v.setPreference('sort',value);}
  Widget headerTool(IconData icon,String label,VoidCallback action)=>IconButton(tooltip:label,onPressed:action,iconSize:20,padding:EdgeInsets.zero,constraints:const BoxConstraints.tightFor(width:36,height:36),visualDensity:VisualDensity.compact,icon:Icon(icon));
  Object? libraryQueryKey;List<Json> libraryQueryResult=[];
  List<Json> visibleItems(){final key=(v.libraryEpoch,filter,search);if(libraryQueryKey==key)return libraryQueryResult;libraryQueryKey=key;libraryQueryResult=notes.where(matches).toList()..sort((a,b){final pinA=v.preferences['pin-${a['id']}']==true,pinB=v.preferences['pin-${b['id']}']==true;if(pinA!=pinB)return pinA?-1:1;if(filter=='home'){final count=v.openCount(b).compareTo(v.openCount(a));if(count!=0)return count;return v.openedOrder(b).compareTo(v.openedOrder(a));}return switch(v.preferences['sort']){'name'=>titleOf(a).toLowerCase().compareTo(titleOf(b).toLowerCase()),'created'=>'${b['created']??b['modified']}'.compareTo('${a['created']??a['modified']}'),'modified'=>'${b['modified']}'.compareTo('${a['modified']}'),_=>widget.desktopWorkspaceEnabled&&v.preferences['sort']==null?'${b['modified']}'.compareTo('${a['modified']}'):v.openedOrder(b).compareTo(v.openedOrder(a))};});return libraryQueryResult;}
  Widget libraryHeader(List<Json> items,bool wide)=>Stack(children:[if(!wide)const Positioned.fill(child:LunaGlassEdge(height:150)),Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[Padding(padding:const EdgeInsets.fromLTRB(14,7,14,4),child:Row(children:[if((!wide&&!mobileSidebar)||filter.startsWith('board:'))headerAction(filter.startsWith('board:')?Icons.arrow_back_ios_new:Icons.menu_open,filter.startsWith('board:')?'Creative boards':'Folders',()=>filter.startsWith('board:')?select(v.records[filter.substring(6)]?['parentBoard'] is String&&v.records[v.records[filter.substring(6)]!['parentBoard']]?['boardFolder']==true?'board:${v.records[filter.substring(6)]!['parentBoard']}':'boards'):wide?setState(()=>sidebar=!sidebar):setState(()=>mobileSidebar=!mobileSidebar)),Expanded(child:ValueListenableBuilder<double>(valueListenable:libraryTitleProgress,builder:(_,progress,__)=>ExcludeSemantics(excluding:progress<.5,child:Opacity(opacity:progress,child:Text(heading,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:20,fontWeight:FontWeight.w600)))))),if(!wide)HeaderCircle(child:GestureDetector(key:syncAnchor,onLongPress:syncPopup,onTap:()=>s.config==null?cloudSettings():s.sync(manual:true),behavior:HitTestBehavior.opaque,child:Semantics(button:true,label:'Synchronize; hold for details',child:SizedBox.expand(child:Center(child:s.busy?const SizedBox(width:22,height:22,child:CircularProgressIndicator(strokeWidth:2)):Badge(isLabelVisible:s.conflicts.isNotEmpty,label:Text('${s.conflicts.length}'),child:const Icon(Icons.cloud_outlined,size:20))))))),const SizedBox(width:8),if(wide)Expanded(child:Align(alignment:Alignment.centerRight,child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:280),child:collectionSearch(rightAligned:true))))else headerAction(Icons.search,'Search',()=>setState((){searching=!searching;if(!searching){search='';searchController.clear();}})),const SizedBox(width:8),HeaderCircle(child:LunaMenuButton<String>(key:wide?const ValueKey('tablet-library-overflow'):null,padding:EdgeInsets.zero,constraints:const BoxConstraints(minWidth:160),icon:const Icon(Icons.more_vert,size:20),onSelected:(a){if(a=='pdf')importPdfFromLibrary();if(a=='settings')appearance();if(a=='view')setState(()=>list=!list);if(a=='empty')emptyTrash();if(a=='sort')sortMenu();if(a=='boardFolder')createBoardFolder();},itemBuilder:(_)=>[if((Platform.isAndroid||Platform.isWindows)&&filter!='trash'&&filter!='boards'&&!filter.startsWith('board:'))const PopupMenuItem(value:'pdf',child:Text('Import PDF')),if(!wide)const PopupMenuItem(value:'settings',child:Text('Settings')),PopupMenuItem(value:'view',child:Text(list?'Grid view':'List view')),if(filter!='home')const PopupMenuItem(value:'sort',child:Text('Sort notes')),if(filter=='boards'||filter.startsWith('board:'))const PopupMenuItem(value:'boardFolder',child:Text('New board folder')),if(filter=='trash')const PopupMenuItem(value:'empty',child:Text('Empty recently deleted'))]))])),if(selection.isNotEmpty)Padding(padding:const EdgeInsets.symmetric(horizontal:12),child:selectionBar(items)),if(!wide&&searching)Padding(padding:const EdgeInsets.symmetric(horizontal:18),child:TextField(controller:searchController,autofocus:true,onChanged:(x)=>setState((){search=x;selection.clear();}),decoration:const InputDecoration(hintText:'Search title or text',prefixIcon:Icon(Icons.search)))),if(s.config!=null)Padding(padding:const EdgeInsets.symmetric(horizontal:20,vertical:5),child:Text(s.status,style:Theme.of(context).textTheme.bodySmall)),const SizedBox(height:12)])]);
  @override Widget build(BuildContext context)=>widget.desktopWorkspaceEnabled?desktopWorkspace():LayoutBuilder(builder:(context,constraints){
    // Use the allocated viewport, including live window and split-screen resizing.
    final layout=LunaLayoutSpec.resolve(constraints.biggest,defaultTargetPlatform);
    final items=visibleItems();final wide=layout.wideLibrary;final sidebarWidth=(layout.size.width*.26).clamp(200.0,300.0).toDouble();final duration=lunaMotionDuration(context);// A breakpoint changes the layout, not the open/closed state of a panel.
    // Never let an old wide panel reserve animated width in a compact viewport.
    // The keyed content keeps its scroll and editor-independent state mounted.
    final content=Row(children:[if(wide)TweenAnimationBuilder<double>(key:const ValueKey('library-sidebar'),tween:Tween<double>(end:sidebar?sidebarWidth:58),duration:duration,curve:Curves.easeInOutCubic,builder:(context,w,_)=>SizedBox(width:w,child:ClipRect(child:OverflowBox(alignment:Alignment.centerLeft,minWidth:w<140?58:sidebarWidth,maxWidth:w<140?58:sidebarWidth,child:tabletNavigation(w<140))))),Expanded(key:const ValueKey('library-content'),child:Column(children:[if(wide)libraryHeader(items,true),Expanded(child:Stack(children:[Positioned.fill(child:libraryScroll(items,wide?null:libraryHeader(items,false),layout,columns:wide?lunaGalleryColumns(layout.size.width-sidebarWidth-layout.libraryInset*2,layout.coverExtent,layout.libraryGap):null)),if(opening)const Positioned(top:0,left:0,right:0,child:LinearProgressIndicator(minHeight:2)),if(filter!='trash'&&selection.isEmpty)Positioned(bottom:wide?28:14,left:wide?null:0,right:wide?28:0,child:Align(alignment:wide?Alignment.centerRight:Alignment.center,child:LunaCreateButton(color:Color(v.accent),tooltip:wide?'New document':'Create note or board',onPressed:create)))]))]))]);
    final shift=(layout.size.width*.79).clamp(0.0,340.0).toDouble();return Scaffold(key:keyScaffold,backgroundColor:wide?lunaWorkspaceBackground(context):null,body:SafeArea(child:PopScope(canPop:filter=='home'&&(wide||!mobileSidebar)&&selection.isEmpty&&!searching,onPopInvokedWithResult:(didPop,_){if(!didPop&&!wide&&mobileSidebar)setState(()=>mobileSidebar=false);else if(!didPop&&selection.isNotEmpty)setState(selection.clear);else if(!didPop&&searching){setState((){searching=false;search='';searchController.clear();});}else if(!didPop&&filter!='home')select('home');},child:ClipRect(child:Stack(children:[
      AnimatedPositioned(duration:duration,curve:Curves.easeInOutCubic,left:!wide&&mobileSidebar?shift:0,right:!wide&&mobileSidebar?-shift:0,top:0,bottom:0,child:Material(color:wide?lunaWorkspaceBackground(context):Theme.of(context).scaffoldBackgroundColor,elevation:0,child:Stack(children:[if(wide)const Positioned(top:0,left:0,right:0,height:150,child:LunaGlassEdge(height:150)),Positioned.fill(child:content),Positioned.fill(child:IgnorePointer(ignoring:wide||!mobileSidebar,child:GestureDetector(behavior:HitTestBehavior.opaque,onTap:()=>setState(()=>mobileSidebar=false),onHorizontalDragEnd:(d){if((d.primaryVelocity??0)<0)setState(()=>mobileSidebar=false);},child:AnimatedContainer(duration:duration,color:Colors.black.withValues(alpha: !wide&&mobileSidebar ? 0.14 : 0.0)))))]))),
      if(!wide)AnimatedPositioned(duration:duration,curve:Curves.easeInOutCubic,left:mobileSidebar?0:-shift,right:null,width:shift,top:0,bottom:0,child:IgnorePointer(ignoring:wide||!mobileSidebar,child:DecoratedBox(decoration:BoxDecoration(color:Theme.of(context).scaffoldBackgroundColor,boxShadow:!wide&&mobileSidebar?const [BoxShadow(color:Color(0x22000000),blurRadius:10,offset:Offset(4,0))]:const []),child:ExcludeFocus(excluding:wide||!mobileSidebar,child:ExcludeSemantics(excluding:wide||!mobileSidebar,child:navigation(false)))))),
    ])))));});
  final desktopNavigator=GlobalKey<NavigatorState>();
  final desktopFocus=FocusScopeNode(debugLabel:'Desktop live editor');
  PageRoute<void>? desktopRoute;
  DesktopEditorLease? desktopLease;
  Completer<void>? desktopClosed;
  bool desktopTransition=false,desktopNavVisible=true,desktopListVisible=true,desktopGallery=false,desktopFocusMode=false,desktopBrowse=false,desktopResizing=false;
  double desktopNavWidth=212,desktopListWidth=280;
  double? desktopLastWidth;
  String? desktopSelected;
  bool get desktopEditorFocused=>desktopFocus.hasFocus&&ModalRoute.of(context)?.isCurrent==true&&!(!desktopFocusMode&&desktopBrowse&&(desktopLastWidth??0)<764);
  void desktopBusyMessage(){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Finish the current edit or dialog before switching documents.')));}
  Future<bool> closeDesktop() async {
    LunaWheelMotion.cancelAll();
    if(desktopTransition||opening){desktopBusyMessage();return false;}
    final route=desktopRoute;
    if(route==null)return true;
    if(v.inkInProgress||!route.isCurrent||desktopLease?.readyToClose!=true||ModalRoute.of(context)?.isCurrent!=true){desktopBusyMessage();return false;}
    final closed=desktopClosed;
    desktopTransition=true;
    try{desktopLease?.flush?.call();route.navigator!.pop();if(closed!=null)await closed.future;return true;}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Could not finish saving: $e')));return false;}
    finally{desktopTransition=false;}
  }
  Future<void> openDesktop(Json record) async {
    LunaWheelMotion.cancelAll();
    final id=record['id'] as String;
    if(record['trash']==true){await noteMenu(record);return;}
    if(record['kind']=='board'&&record['boardFolder']==true){select('board:$id');return;}
    if(desktopSelected==id){setState(()=>desktopBrowse=false);desktopFocus.requestFocus();return;}
    if(!await closeDesktop()||!mounted||desktopTransition)return;
    desktopTransition=true;
    setState(()=>opening=true);
    try{
      final current=v.records[id];
      if(current==null||current['deleted']==true||current['trash']==true)return;
      v.activeId=id;v.markOpened(id);
      Json? prepared;
      if(current['kind']=='note'){final args=<String,dynamic>{'record':current,'index':v.lastPages[id]??(current['lastPage'] as int? ?? 0)};prepared=await (widget.desktopPrepare?.call(args)??compute(prepareNoteOpeningForPage,args));}
      if(!mounted){v.activeId=null;return;}
      final lease=DesktopEditorLease(()=>mounted&&desktopEditorFocused);desktopLease=lease;
      final editor=current['kind']=='board'?BoardEditor(key:ValueKey(id),vault:v,record:current,desktopLease:lease):NoteEditor(key:ValueKey(id),vault:v,record:current,prepared:prepared,desktopLease:lease);
      final route=PageRouteBuilder<void>(settings:RouteSettings(name:'desktop-document/$id'),transitionDuration:GlassSettings.of(context).reduceMotion||MediaQuery.of(context).disableAnimations?Duration.zero:const Duration(milliseconds:140),reverseTransitionDuration:GlassSettings.of(context).reduceMotion||MediaQuery.of(context).disableAnimations?Duration.zero:const Duration(milliseconds:110),pageBuilder:(_,__,___)=>editor,transitionsBuilder:(_,animation,__,child)=>FadeTransition(opacity:animation,child:child));
      final closed=Completer<void>();desktopRoute=route;desktopClosed=closed;
      setState((){desktopSelected=id;desktopBrowse=false;});
      final future=desktopNavigator.currentState!.push<void>(route);
      unawaited(future.then((_)async{await route.completed;await WidgetsBinding.instance.endOfFrame;if(v.activeId==id)v.activeId=null;finishLocalDraft(id);desktopRoute=null;desktopClosed=null;desktopLease=null;if(mounted)setState((){desktopSelected=null;desktopFocusMode=false;desktopNavVisible=true;desktopListVisible=true;desktopBrowse=true;});closed.complete();if(v.records.containsKey(id)&&v.syncEligible(id)&&v.autoSync&&v.afterEdit)unawaited(s.sync(onlyId:current['kind']=='note'?id:null));}));
      WidgetsBinding.instance.addPostFrameCallback((_){if(mounted&&desktopSelected==id)desktopFocus.requestFocus();});
    }catch(e){v.activeId=null;desktopRoute=null;desktopLease=null;desktopClosed=null;desktopSelected=null;if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Could not open document: $e')));}
    finally{desktopTransition=false;if(mounted)setState(()=>opening=false);}
  }
  void toggleDesktopFocus(){if(desktopSelected==null||v.inkInProgress||desktopLease?.readyToClose==false)return;setState(()=>desktopFocusMode=!desktopFocusMode);desktopFocus.requestFocus();}
  void exitDesktopFocus(){if(desktopFocusMode)toggleDesktopFocus();}
  void restoreDesktopList(){setState((){desktopListVisible=true;desktopBrowse=true;});desktopPersist();}
  void hideDesktopList(){if(desktopSelected==null||v.inkInProgress||desktopLease?.readyToClose==false)return;setState((){desktopListVisible=false;desktopBrowse=false;});desktopPersist();desktopFocus.requestFocus();}
  bool desktopWorkspaceKey(KeyEvent e){if(!mounted||desktopSelected==null||ModalRoute.of(context)?.isCurrent!=true||desktopRoute?.isCurrent!=true||e is! KeyDownEvent)return false;final k=HardwareKeyboard.instance;if(k.isControlPressed&&k.isShiftPressed&&e.logicalKey==LogicalKeyboardKey.keyF){toggleDesktopFocus();return true;}return false;}
  void desktopPersist(){v.setPreference('desktopLayout',{'navWidth':desktopNavWidth,'listWidth':desktopListWidth,'navVisible':desktopNavVisible,'listVisible':desktopListVisible,'gallery':desktopGallery});}
  Widget desktopDivider(bool navigation)=>MouseRegion(cursor:SystemMouseCursors.resizeColumn,child:GestureDetector(behavior:HitTestBehavior.opaque,onHorizontalDragStart:(_)=>setState(()=>desktopResizing=true),onHorizontalDragUpdate:(d)=>setState((){if(navigation){final maxWidth=((desktopLastWidth??1360)-712).clamp(180.0,300.0).toDouble();desktopNavWidth=(desktopNavWidth+d.delta.dx).clamp(180.0,maxWidth).toDouble();}else{final w=desktopLastWidth??1360;final nav=DesktopPanePlan.resolve(w,navWidth:desktopNavWidth,listWidth:desktopListWidth,showNav:desktopNavVisible,showList:true,focus:false,hasEditor:desktopSelected!=null,browse:false);final maxWidth=(w-480-nav.nav-(nav.nav>0?12:6)).clamp(220.0,440.0).toDouble();desktopListWidth=(nav.listCapacity+d.delta.dx).clamp(220.0,maxWidth).toDouble();}}),onHorizontalDragEnd:(_){setState(()=>desktopResizing=false);desktopPersist();},onHorizontalDragCancel:(){setState(()=>desktopResizing=false);desktopPersist();},child:SizedBox(key:ValueKey(navigation?'library-resize-target':'documents-resize-target'),width:6,child:const SizedBox.expand())));
  Future<void> desktopMoveNote(String id,String folder) async {
    if(!await closeDesktop()||!mounted)return;
    final r=v.records[id];if(r==null||r['kind']!='note'||r['trash']==true||r['deleted']==true)return;
    v.save({...r,'folder':folder});if(v.autoSync)unawaited(s.sync(onlyId:id));
  }
  Widget desktopNavRow(IconData icon,String name,String id,int count,{required bool rail,String? dropFolder,VoidCallback? menu,void Function(Offset)? pointerMenu}){
    final selected=filter==id;final scheme=Theme.of(context).colorScheme;
    Widget tile=Padding(padding:EdgeInsets.symmetric(vertical:1,horizontal:rail?4:8),child:Material(type:MaterialType.transparency,child:Tooltip(message:name,child:InkWell(borderRadius:BorderRadius.circular(12),onTap:()=>select(id),onSecondaryTap:menu!=null&&pointerMenu==null?menu:null,onSecondaryTapUp:pointerMenu==null?null:(d)=>pointerMenu(d.globalPosition),child:AnimatedContainer(key:ValueKey(('desktop-nav-row',id,rail)),duration:lunaMotionDuration(context),padding:EdgeInsets.symmetric(horizontal:rail?0:9,vertical:10),decoration:BoxDecoration(color:selected&&!rail?scheme.primary.withValues(alpha:.22):Colors.transparent,borderRadius:BorderRadius.circular(12)),child:Row(mainAxisAlignment:rail?MainAxisAlignment.center:MainAxisAlignment.start,children:[Icon(icon,size:20,color:selected?scheme.primary:scheme.onSurfaceVariant),if(!rail)...[const SizedBox(width:8),Expanded(child:Text(name,maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:13,fontWeight:selected?FontWeight.w600:FontWeight.w400))),Text('$count',style:TextStyle(fontSize:11,color:scheme.onSurfaceVariant))]]))))));
    if(dropFolder!=null){final child=tile;tile=DragTarget<String>(onWillAcceptWithDetails:(d)=>v.records[d.data]?['kind']=='note',onAcceptWithDetails:(d)=>unawaited(desktopMoveNote(d.data,dropFolder)),builder:(_,accepted,__)=>DecoratedBox(decoration:BoxDecoration(color:accepted.isEmpty?Colors.transparent:scheme.primary.withValues(alpha:.13)),child:child));}return tile;
  }
  Widget desktopNavigation(bool rail,bool canExpand){
    Widget action(IconData icon,String label,VoidCallback? callback,{Key? key,Widget? glyph})=>Padding(padding:EdgeInsets.symmetric(horizontal:rail?4:8,vertical:1),child:Material(type:MaterialType.transparency,child:Tooltip(message:label,child:InkWell(key:key,borderRadius:BorderRadius.circular(8),onTap:callback,child:Padding(padding:EdgeInsets.symmetric(horizontal:rail?0:10,vertical:10),child:Row(mainAxisAlignment:rail?MainAxisAlignment.center:MainAxisAlignment.start,children:[glyph??Icon(icon,size:20),if(!rail)...[const SizedBox(width:8),Expanded(child:Text(label,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:13)))]]))))));
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Padding(padding:EdgeInsets.fromLTRB(rail?0:8,6,rail?0:4,4),child:rail?IconButton(tooltip:'Expand Library',onPressed:canExpand?(){setState(()=>desktopNavVisible=true);desktopPersist();}:null,padding:EdgeInsets.zero,constraints:const BoxConstraints.tightFor(width:38,height:38),icon:const Icon(Icons.keyboard_double_arrow_right,size:20)):LunaPaneTitle(title:'Library',tooltip:'Collapse Library',onCollapse:(){setState(()=>desktopNavVisible=false);desktopPersist();})),
      Expanded(child:ListView(key:const PageStorageKey('desktop-library-scroll'),padding:const EdgeInsets.only(bottom:8),children:[
        desktopNavRow(Icons.home_outlined,'Home','home',notes.where((r)=>libraryRootDocument(r,v.records)).length,rail:rail),desktopNavRow(Icons.description_outlined,'Notes','all',notes.where((r)=>r['kind']=='note'&&r['trash']!=true).length,rail:rail),desktopNavRow(Icons.dashboard_outlined,'Creative Boards','boards',notes.where((r)=>r['kind']=='board'&&libraryRootDocument(r,v.records)).length,rail:rail),desktopNavRow(Icons.delete_outline,'Recently Deleted','trash',notes.where((r)=>r['trash']==true).length,rail:rail),const Divider(indent:8,endIndent:8),
        if(rail)action(Icons.create_new_folder_outlined,'New folder',newFolder)else Padding(padding:const EdgeInsets.fromLTRB(16,2,8,2),child:Row(children:[const Expanded(child:Text('Folders',style:TextStyle(fontSize:12,fontWeight:FontWeight.w600))),headerTool(Icons.create_new_folder_outlined,'New folder',newFolder)])),
        desktopNavRow(Icons.folder_outlined,'Uncategorized','uncat',notes.where((r)=>r['kind']=='note'&&r['trash']!=true&&uncategorized(r)).length,rail:rail,dropFolder:''),for(final folder in folders)desktopNavRow(Icons.folder_outlined,titleOf(folder),folder['id'] as String,notes.where((r)=>r['kind']=='note'&&r['folder']==folder['id']&&libraryRootDocument(r,v.records)).length,rail:rail,dropFolder:folder['id'] as String,menu:()=>folderMenu(folder),pointerMenu:(at)=>unawaited(folderMenu(folder,at:at)))])),
      const Divider(height:1),action(Icons.cloud_outlined,'Synchronization',syncPopup,key:syncAnchor,glyph:s.busy?const SizedBox.square(dimension:20,child:CircularProgressIndicator(strokeWidth:2)):Badge(isLabelVisible:s.conflicts.isNotEmpty,label:Text('${s.conflicts.length}'),child:const Icon(Icons.cloud_outlined,size:20))),action(Icons.fullscreen,'Editor focus',desktopSelected==null?null:toggleDesktopFocus),action(Icons.settings_outlined,'Settings',appearance),const SizedBox(height:5),
    ]);
  }
  Widget desktopCard(Json r,{bool gallery=false}){
    final id=r['id'] as String;final selected=desktopSelected==id;final scheme=Theme.of(context).colorScheme;
    final date=DateTime.tryParse('${r['modified']}')?.toLocal();final stamp=date==null?'':MaterialLocalizations.of(context).formatShortDate(date);
    final preview=_desktopExcerpts[r]??=desktopExcerpt(r);final cloud=s.conflicts.containsKey(id)||s.errors.containsKey(id)?Icons.warning_amber_rounded:v.dirty(id)?Icons.cloud_off_outlined:Icons.cloud_done_outlined;
    final cover=StationeryCover(title:titleOf(r),color:stationeryColor(r,v.accent),style:coverStyleOf(r),board:r['kind']=='board',folder:r['boardFolder']==true);
    final content=gallery?Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[Expanded(child:Padding(padding:const EdgeInsets.all(5),child:cover)),Text(titleOf(r),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:13,fontWeight:FontWeight.w600)),Row(children:[Expanded(child:Text(stamp,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:11))),Icon(cloud,size:15,color:scheme.onSurfaceVariant)])]):Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,mainAxisAlignment:MainAxisAlignment.center,children:[Row(children:[if(v.preferences['pin-$id']==true)const Padding(padding:EdgeInsets.only(right:5),child:Icon(Icons.push_pin,size:12)),Expanded(child:Text(titleOf(r),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:14,fontWeight:FontWeight.w600))),Icon(cloud,size:15,color:scheme.onSurfaceVariant)]),const SizedBox(height:4),Text(stamp,maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:11,color:scheme.onSurfaceVariant)),Text(preview.isEmpty?(r['kind']=='board'?'Creative Board':'No additional text'):preview,maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:12,color:scheme.onSurfaceVariant))])),const SizedBox(width:6),SizedBox(width:48,height:58,child:cover)]);
    Widget tile=Material(key:ValueKey('desktop-card-$id'),type:MaterialType.transparency,child:InkWell(borderRadius:BorderRadius.circular(12),onTap:()=>open(r),onSecondaryTapUp:(d)=>noteMenu(r,at:d.globalPosition),child:AnimatedContainer(duration:GlassSettings.of(context).reduceMotion||MediaQuery.of(context).disableAnimations?Duration.zero:const Duration(milliseconds:120),padding:const EdgeInsets.all(10),decoration:BoxDecoration(color:selected?scheme.primary.withValues(alpha:.20):Colors.transparent,borderRadius:BorderRadius.circular(12),border:Border.all(color:selected?scheme.primary.withValues(alpha:.20):Colors.transparent)),child:content)));
    if(r['kind']=='note'&&r['trash']!=true)tile=LongPressDraggable<String>(data:id,feedback:Material(elevation:4,borderRadius:BorderRadius.circular(8),child:Padding(padding:const EdgeInsets.all(12),child:Text(titleOf(r)))),child:tile);
    return tile;
  }
  Widget collectionSearch({bool rightAligned=false})=>LayoutBuilder(builder:(context,c){
    final duration=lunaMotionDuration(context);final expanded=searching||search.isNotEmpty;
    final contents=expanded?OverflowBox(alignment:rightAligned?Alignment.centerRight:Alignment.centerLeft,minWidth:c.maxWidth,maxWidth:c.maxWidth,child:Row(children:[const SizedBox(width:9),const Icon(Icons.search,size:19),Expanded(child:TextField(controller:searchController,autofocus:searching,onChanged:(x)=>setState((){search=x;selection.clear();}),style:const TextStyle(fontSize:13),decoration:const InputDecoration(isDense:true,hintText:'Search notes',border:InputBorder.none,contentPadding:EdgeInsets.symmetric(horizontal:6,vertical:9)))),IconButton(tooltip:'Close search',onPressed:()=>setState((){searching=false;search='';searchController.clear();}),icon:const Icon(Icons.close,size:17),padding:EdgeInsets.zero,constraints:const BoxConstraints.tightFor(width:30,height:36))])):IconButton(tooltip:'Search',onPressed:()=>setState(()=>searching=true),padding:EdgeInsets.zero,icon:const Icon(Icons.search,size:20));
    return Align(alignment:rightAligned?Alignment.centerRight:Alignment.centerLeft,child:AnimatedContainer(duration:duration,curve:Curves.easeInOutCubic,width:expanded?c.maxWidth:c.maxWidth.clamp(0.0,40.0).toDouble(),height:40,clipBehavior:rightAligned?Clip.none:Clip.hardEdge,
      decoration:BoxDecoration(color:rightAligned?Colors.transparent:Theme.of(context).colorScheme.surfaceContainerHighest,borderRadius:BorderRadius.circular(22),border:rightAligned?null:Border.all(color:Theme.of(context).colorScheme.outlineVariant.withValues(alpha:.45))),
      child:rightAligned?Pill(radius:22,padding:EdgeInsets.zero,child:Material(type:MaterialType.transparency,child:contents)):contents));
  });
  Widget desktopDocuments(List<Json> items,bool canHide,int columns){final scheme=Theme.of(context).colorScheme;return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[Padding(padding:const EdgeInsets.fromLTRB(10,9,8,3),child:Row(children:[if(filter.startsWith('board:'))headerTool(Icons.arrow_back,'Parent board folder',()=>select(v.records[filter.substring(6)]?['parentBoard'] is String&&v.records[v.records[filter.substring(6)]!['parentBoard']]?['boardFolder']==true?'board:${v.records[filter.substring(6)]!['parentBoard']}':'boards')),Expanded(child:LunaPaneTitle(title:heading,tooltip:'Collapse document list',onCollapse:canHide?hideDesktopList:null)),LunaMenuButton<String>(tooltip:'Library actions',onSelected:(a){if(a=='sort')sortMenu();if(a=='pdf')importPdfFromLibrary();if(a=='boardFolder')createBoardFolder();if(a=='empty')emptyTrash();if(a=='view'){setState(()=>desktopGallery=!desktopGallery);desktopPersist();}},itemBuilder:(_)=>[PopupMenuItem(value:'view',child:Text(desktopGallery?'List view':'Gallery view')),const PopupMenuItem(value:'sort',child:Text('Sort documents')),if(filter!='trash'&&filter!='boards'&&!filter.startsWith('board:'))const PopupMenuItem(value:'pdf',child:Text('Import PDF')),if(filter=='boards'||filter.startsWith('board:'))const PopupMenuItem(value:'boardFolder',child:Text('New board folder')),if(filter=='trash')const PopupMenuItem(value:'empty',child:Text('Empty recently deleted'))])])),Padding(padding:const EdgeInsets.fromLTRB(10,4,10,10),child:Row(children:[if(filter!='trash')LunaCreateButton(color:Color(v.accent),size:40,tooltip:'New document',onPressed:create),if(filter!='trash')const SizedBox(width:8),Expanded(child:collectionSearch()),if(opening)const SizedBox.square(dimension:16,child:CircularProgressIndicator(strokeWidth:2))])),Padding(padding:const EdgeInsets.fromLTRB(13,0,12,8),child:Text('${items.length} documents',style:TextStyle(fontSize:11,color:scheme.onSurfaceVariant))),const Divider(height:1),Expanded(child:AnimatedSwitcher(duration:lunaMotionDuration(context),switchInCurve:Curves.easeOutCubic,switchOutCurve:Curves.easeInCubic,layoutBuilder:(current,previous)=>Stack(fit:StackFit.expand,children:[for(final child in previous)IgnorePointer(child:ExcludeFocus(child:ExcludeSemantics(child:child))),if(current!=null)current]),child:KeyedSubtree(key:ValueKey(desktopGallery),child:items.isEmpty?const Center(child:Text('No documents')):CustomScrollView(key:PageStorageKey(('desktop',filter,desktopGallery)),slivers:[for(final group in desktopDocumentGroups(items,v.preferences,filter))... [if(group.$1.isNotEmpty)SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.fromLTRB(12,12,12,5),child:Text(group.$1,style:TextStyle(fontSize:12,fontWeight:FontWeight.w600,color:scheme.onSurfaceVariant)))),SliverPadding(padding:const EdgeInsets.symmetric(horizontal:8,vertical:3),sliver:desktopGallery?SliverGrid(delegate:SliverChildBuilderDelegate((_,i)=>desktopCard(group.$2[i],gallery:true),childCount:group.$2.length),gridDelegate:SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:columns,childAspectRatio:.74,crossAxisSpacing:6,mainAxisSpacing:6)):SliverList(delegate:SliverChildBuilderDelegate((_,i)=>Padding(padding:const EdgeInsets.only(bottom:3),child:ConstrainedBox(constraints:const BoxConstraints(minHeight:78),child:desktopCard(group.$2[i]))),childCount:group.$2.length)))]]))))]);}
  Widget desktopWorkspace()=>LayoutBuilder(builder:(context,limits){
    final width=limits.maxWidth;
    final changed=desktopLastWidth!=width;desktopLastWidth=width;
    final plan=DesktopPanePlan.resolve(width,navWidth:desktopNavWidth,listWidth:desktopListWidth,showNav:desktopNavVisible,showList:desktopListVisible,focus:desktopFocusMode,hasEditor:desktopSelected!=null,browse:desktopBrowse);
    final scheme=Theme.of(context).colorScheme;
    final immediate=changed||desktopResizing||GlassSettings.of(context).reduceMotion||MediaQuery.of(context).disableAnimations;
    final editorHost=DesktopWorkspaceActions(focusMode:desktopFocusMode,listHidden:plan.list==0,exitFocus:exitDesktopFocus,restoreList:restoreDesktopList,child:FocusScope(node:desktopFocus,child:LayoutBuilder(builder:(context,bounds){
      final media=MediaQuery.of(context).copyWith(size:bounds.biggest,padding:EdgeInsets.zero,viewPadding:EdgeInsets.zero);
      return MediaQuery(data:media,child:RepaintBoundary(child:Navigator(key:desktopNavigator,onGenerateRoute:(_)=>MaterialPageRoute<void>(builder:(_)=>Center(child:Column(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.description_outlined,size:45,color:scheme.onSurfaceVariant),const SizedBox(height:12),const Text('Select a document to start editing',textAlign:TextAlign.center)]))))));
    })));
    final items=visibleItems();
    final expandedPlan=DesktopPanePlan.resolve(width,navWidth:desktopNavWidth,listWidth:desktopListWidth,showNav:true,showList:true,focus:false,hasEditor:true,browse:true);
    final columns=lunaGalleryColumns(expandedPlan.listCapacity-40,160,6);
    final documents=RepaintBoundary(child:desktopDocuments(items,desktopSelected!=null,columns));
    final canExpand=width>=(desktopSelected!=null?480:0)+desktopNavWidth+220+12;
    final expandedNav=RepaintBoundary(child:desktopNavigation(false,canExpand));
    final railNav=RepaintBoundary(child:desktopNavigation(true,canExpand));
    final navTarget=plan.nav>0?plan.nav+6:0.0;
    final listTarget=plan.compact?(plan.browserOverlay?plan.listCapacity-6:0.0):(plan.list>0?plan.list+6:0.0);
    // One tween supplies both pane widths and the editor inset. The editor
    // Navigator is a stable child, not part of the animation builder.
    return Scaffold(backgroundColor:lunaWorkspaceBackground(context),body:SafeArea(child:TweenAnimationBuilder<Size?>(tween:SizeTween(end:Size(navTarget,listTarget.clamp(0.0,width).toDouble())),duration:immediate?Duration.zero:const Duration(milliseconds:300),curve:Curves.easeInOutCubic,child:editorHost,builder:(context,extent,editor){
      final paneExtent=extent!;
      final nav=paneExtent.width.clamp(0.0,width).toDouble();
      final list=paneExtent.height.clamp(0.0,(width-nav).clamp(0.0,width)).toDouble();
      final rail=nav<150;
      final navBodyWidth=rail?52.0:desktopNavWidth;
      final listBodyWidth=plan.compact?(width-navTarget).clamp(0.0,width).toDouble():plan.listCapacity;
      return Stack(children:[
        Positioned(key:const ValueKey('desktop-live-editor'),top:0,bottom:0,left:nav+(plan.compact?0:list),right:0,child:ClipRect(child:IgnorePointer(ignoring:plan.browserOverlay,child:ExcludeFocus(excluding:plan.browserOverlay,child:ExcludeSemantics(excluding:plan.browserOverlay,child:editor!))))),
        Positioned(key:const ValueKey('desktop-documents'),left:nav,top:0,bottom:0,width:list,child:ClipRect(child:IgnorePointer(ignoring:listTarget==0,child:ExcludeFocus(excluding:listTarget==0,child:ExcludeSemantics(excluding:listTarget==0,child:LunaFloatingPane(inset:EdgeInsets.fromLTRB(4,8,6,8),child:ClipRect(child:OverflowBox(alignment:Alignment.centerLeft,minWidth:(listBodyWidth-16).clamp(0.0,width).toDouble(),maxWidth:(listBodyWidth-16).clamp(0.0,width).toDouble(),child:documents)))))))),
        Positioned(key:const ValueKey('desktop-folders'),left:0,top:0,bottom:0,width:nav,child:ClipRect(child:IgnorePointer(ignoring:navTarget==0,child:ExcludeFocus(excluding:navTarget==0,child:ExcludeSemantics(excluding:navTarget==0,child:LunaFloatingPane(inset:EdgeInsets.fromLTRB(rail?3:8,8,rail?3:6,8),child:ClipRect(child:OverflowBox(alignment:Alignment.centerLeft,minWidth:navBodyWidth-(rail?12:20),maxWidth:navBodyWidth-(rail?12:20),child:rail?railNav:expandedNav)))))))),
        if(navTarget>58&&nav>=58)Positioned(left:nav-6,top:0,bottom:0,width:6,child:desktopDivider(true)),
        if(!plan.compact&&listTarget>0&&list>=6)Positioned(left:nav+list-6,top:0,bottom:0,width:6,child:desktopDivider(false)),
      ]);
    })));
  });
  List<Json>? _sectionItems;String? _sectionFilter;List<(String,List<Json>)> _sections=const [];
  List<(String,List<Json>)> sectionsFor(List<Json> items){if(!identical(_sectionItems,items)||_sectionFilter!=filter){_sectionItems=items;_sectionFilter=filter;_sections=librarySections(items,v,home:filter=='home',trash:filter=='trash');}return _sections;}
  Widget librarySection(List<Json> items,LunaLayoutSpec layout,{int? columns}){return SliverPadding(padding:EdgeInsets.fromLTRB(layout.libraryInset,8,layout.libraryInset,16),sliver:list?SliverList(delegate:SliverChildBuilderDelegate((_,i)=>card(items[i],compact:true),childCount:items.length)):SliverGrid(delegate:SliverChildBuilderDelegate((_,i)=>card(items[i]),childCount:items.length),gridDelegate:columns==null?SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent:layout.coverExtent,crossAxisSpacing:layout.libraryGap,mainAxisSpacing:layout.libraryGap,childAspectRatio:.79):SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:columns,crossAxisSpacing:layout.libraryGap,mainAxisSpacing:layout.libraryGap,childAspectRatio:.79)));}
  Widget sectionHeading(String title)=>SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.fromLTRB(19,12,19,3),child:Text(title,style:const TextStyle(fontSize:17,fontWeight:FontWeight.w600))));
  Widget libraryScroll(List<Json> items,Widget? header,LunaLayoutSpec layout,{int? columns})=>NotificationListener<ScrollNotification>(onNotification:(n){if(n.depth==0){final progress=(n.metrics.pixels/64).clamp(0.0,1.0).toDouble();if(libraryTitleProgress.value!=progress)libraryTitleProgress.value=progress;}return false;},child:CustomScrollView(key:ValueKey(('library',filter,list)),slivers:[
    if(header!=null)PinnedHeaderSliver(child:header),
    SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.fromLTRB(19,4,19,8),child:ValueListenableBuilder<double>(valueListenable:libraryTitleProgress,builder:(_,progress,__)=>Opacity(opacity:1-progress,child:Text(heading,style:const TextStyle(fontSize:34,fontWeight:FontWeight.w600,letterSpacing:-1)))))),
    if(items.isEmpty&&filter!='home')const SliverFillRemaining(hasScrollBody:false,child:Center(child:Column(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.article_outlined,size:56,color:Colors.grey),SizedBox(height:8),Text('No items',style:TextStyle(color:Colors.grey))])))else ...[
      for(final section in sectionsFor(items))...[
        if(section.$1.isNotEmpty)sectionHeading(section.$1),
        if(section.$2.isNotEmpty)librarySection(section.$2,layout,columns:columns)else const SliverToBoxAdapter(child:Padding(padding:EdgeInsets.symmetric(horizontal:19,vertical:8),child:Text('No items yet',style:TextStyle(color:Colors.grey)))),
      ],
      SliverToBoxAdapter(child:SizedBox(height:layout.wideLibrary?116:72)),
    ],
  ]));
  Future<void> emptyTrash() async {if(widget.desktopWorkspaceEnabled&&!await closeDesktop())return;if(await confirm('Empty Recently deleted?','All notes in the trash will be permanently deleted and the deletion will sync.')){for(final r in notes.where((r)=>r['trash']==true).toList())v.erase(r['id'] as String);s.sync();}}
  Widget ifCoverStatus(String id)=>selection.isNotEmpty||v.preferences['pin-$id']==true?CircleAvatar(radius:12,backgroundColor:Theme.of(context).colorScheme.surface,child:Icon(selection.isNotEmpty?(selection.contains(id)?Icons.check_circle:Icons.radio_button_unchecked):Icons.push_pin,size:17)):const SizedBox.shrink();
  Widget card(Json r,{bool compact=false}){final id=r['id'] as String;final cloud=s.conflicts.containsKey(id)||s.errors.containsKey(id)?Icons.warning_amber_rounded:v.dirty(id)?Icons.cloud_off_outlined:Icons.cloud_done;final cover=stationeryColor(r,v.accent);final preview=compact?previewOf(r):'';final board=r['kind']=='board';Widget status()=>IconButton(tooltip:s.errors[id]??(s.conflicts.containsKey(id)?'Resolve conflict':v.dirty(id)?'Local / unsynced':'Synced'),icon:Icon(cloud,color:Colors.grey,size:17),onPressed:()=>s.conflicts.containsKey(id)?review(s.conflicts[id]!):syncPopup());return Material(type:MaterialType.transparency,child:InkWell(borderRadius:BorderRadius.circular(10),onTap:()=>selection.isEmpty?open(r):toggleSelection(id),onLongPress:()=>toggleSelection(id),onSecondaryTapUp:(d)=>noteMenu(r,at:Platform.isWindows?d.globalPosition:null),child:compact?ListTile(leading:selection.isNotEmpty?Checkbox(value:selection.contains(id),onChanged:(_)=>toggleSelection(id)):SizedBox(width:42,height:48,child:StationeryCover(title:titleOf(r),color:cover,style:coverStyleOf(r),board:board,folder:r['boardFolder']==true)),title:Text(titleOf(r)),subtitle:Text(preview,maxLines:1,overflow:TextOverflow.ellipsis),trailing:Row(mainAxisSize:MainAxisSize.min,children:[status(),IconButton(tooltip:'Note actions',icon:const Icon(Icons.more_vert,size:18),onPressed:()=>noteMenu(r))])):Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[Expanded(child:Stack(fit:StackFit.expand,children:[Padding(padding:const EdgeInsets.all(5),child:StationeryCover(title:titleOf(r),color:cover,style:coverStyleOf(r),board:board,folder:r['boardFolder']==true)),Positioned(top:5,right:5,child:ifCoverStatus(id))])),Padding(padding:const EdgeInsets.symmetric(horizontal:2),child:Row(children:[Expanded(child:Text(titleOf(r),maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:12))),SizedBox(width:34,child:status()),SizedBox(width:30,child:IconButton(tooltip:'Note actions',padding:EdgeInsets.zero,icon:const Icon(Icons.more_vert,size:18),onPressed:()=>noteMenu(r)))]))])));}

}
/// Home groups never duplicate pinned notes/boards in the frequent section.
List<(String,List<Json>)> homeLibrarySections(List<Json> items,Vault vault)=>librarySections(items,vault,home:true);
/// The caller supplies the already type/folder/search-filtered items. Trash never groups pins.
List<(String,List<Json>)> librarySections(List<Json> items,Vault vault,{required bool home,bool trash=false}){
  if(trash)return [('',items)];
  final pinned=<Json>[],frequent=<Json>[];
  for(final item in items){if(home&&!libraryRootDocument(item,vault.records))continue;(vault.preferences['pin-${item['id']}']==true?pinned:frequent).add(item);}
  int order(Json a,Json b){final count=vault.openCount(b).compareTo(vault.openCount(a));if(count!=0)return count;final recent=vault.openedOrder(b).compareTo(vault.openedOrder(a));return recent!=0?recent:(a['id'] as String).compareTo(b['id'] as String);}
  if(home){pinned.sort(order);frequent.sort(order);}
  return [if(pinned.isNotEmpty)('Pinned',pinned),if(home||frequent.isNotEmpty)(home?'Most Frequently Opened':pinned.isNotEmpty?'All others':'',frequent)];
}
// Avoid the UI method's name shadowing the record factory.
Json newFolderFactory(String title)=>newFolder(title);
const coverColors=[defaultAccentColor,0xff194393,0xffcb899c,0xff647fa8,0xff7aa28a,0xff6f7787,0xff247b86,0xff35554d,0xffb75e3c,0xffb39a6a,0xff7562a4,0xffdc9a61,0xff4c7563];
class CloudSettings extends StatefulWidget{const CloudSettings({super.key,required this.sync});final SyncEngine sync;@override State<CloudSettings> createState()=>_CloudSettingsState();}
class _CloudSettingsState extends State<CloudSettings>{
  late final TextEditingController server,user,password;
  bool saving=false,manual=false; String error='',message=''; BrowserLogin? login; Uri? browserUrl; CloudConfig? pendingAccount;
  @override void initState(){super.initState();final c=widget.sync.config;server=TextEditingController(text:c?.server??'');user=TextEditingController(text:c?.user??'');password=TextEditingController();unawaited(recoverPending());}
  Future<void> recoverPending() async {try{final c=await widget.sync.readPendingLogin();if(c!=null&&mounted&&!saving){setState((){pendingAccount=c;server.text=c.server;});}}catch(_){}}
  @override void dispose(){login?.cancel();server.dispose();user.dispose();password.dispose();super.dispose();}
  Future<void> connect() async {
    setState((){saving=true;error='';message=manual?'Checking account…':'Starting browser sign-in…';});
    final flow=manual||pendingAccount!=null?null:BrowserLogin(); login=flow;String stage=flow==null?'Verify account':'Browser authorization';
    try{
      final c=pendingAccount??(flow==null?CloudConfig(server.text,user.text,password.text):await flow.run(server.text,onBrowser:(uri){if(mounted)setState((){browserUrl=uri;message='Authorize Notes in your browser, then return here.';});},onStatus:(status){if(mounted)setState(()=>message=status);}));
      if(flow!=null){pendingAccount=c;try{await widget.sync.savePendingLogin(c);}catch(_){/* Retain credentials in memory for this session. */}}
      if(!mounted)return;
      setState((){message='Verifying account and sync folder…';browserUrl=null;});
      stage='Verify account / WebDAV';
      for(var attempt=0;;attempt++){try{await widget.sync.connect(c);break;}catch(e){if(!temporaryLoginError(e)||attempt>=3||!mounted)rethrow;setState(()=>message='Connection interrupted; retrying verification…');await Future<void>.delayed(Duration(seconds:2*(attempt+1)));if(!mounted)return;}}
      pendingAccount=null;try{await widget.sync.clearPendingLogin();}catch(_){}if(mounted)Navigator.pop(context);
    }catch(e){if(mounted)setState(()=>error='$stage: ${loginError(e)}');}
    finally{flow?.cancel();login=null;if(mounted)setState((){saving=false;message='';browserUrl=null;});}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Nextcloud sync')),body:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:520),child:ListView(padding:const EdgeInsets.all(20),children:[
    Icon(Icons.cloud_outlined,size:36,color:Theme.of(context).colorScheme.primary),const SizedBox(height:10),const Text('Local first. Cloud second.',textAlign:TextAlign.center,style:TextStyle(fontWeight:FontWeight.bold,fontSize:23)),const SizedBox(height:12),
    const Text('Connect to your own Nextcloud server. Notes always save locally first. Cloud files stay in LunaNotes-v1.'),const SizedBox(height:20),
    TextField(controller:server,enabled:!saving&&pendingAccount==null,keyboardType:TextInputType.url,autocorrect:false,decoration:const InputDecoration(labelText:'Server URL',hintText:'https://cloud.example.com/nextcloud',border:OutlineInputBorder())),
    if(manual)...[const SizedBox(height:12),TextField(controller:user,enabled:!saving,autocorrect:false,decoration:const InputDecoration(labelText:'Login name',border:OutlineInputBorder())),const SizedBox(height:12),TextField(controller:password,enabled:!saving,obscureText:true,enableSuggestions:false,decoration:const InputDecoration(labelText:'App password',border:OutlineInputBorder()))],
    const SizedBox(height:18),if(error.isNotEmpty)Text(error,style:TextStyle(color:Theme.of(context).colorScheme.error)),if(message.isNotEmpty)Text(message),if(saving)const LinearProgressIndicator(),
    FilledButton(onPressed:saving?null:connect,child:Text(pendingAccount!=null?'Retry account verification':manual?'Connect with app password':'Sign in with Nextcloud')),
    if(browserUrl!=null)TextButton(onPressed:()async{await openLoginBrowser(browserUrl!);},child:const Text('Open browser again')),
    if(saving&&login!=null&&browserUrl!=null)TextButton(onPressed:()=>login?.cancel(),child:const Text('Cancel sign-in')),
    if(pendingAccount!=null&&!saving)TextButton(onPressed:()async{try{await widget.sync.clearPendingLogin();}catch(e){if(mounted)setState(()=>error='Could not clear pending login. Retry.');return;}if(mounted)setState((){pendingAccount=null;error='';});},child:const Text('Start a new sign-in')),
    TextButton(onPressed:saving||pendingAccount!=null?null:()=>setState((){manual=!manual;error='';}),child:Text(manual?'Use browser sign-in instead':'Use app password instead')),
    if(widget.sync.config!=null)OutlinedButton(onPressed:saving?null:()async{await widget.sync.disconnect();if(context.mounted)Navigator.pop(context);},child:const Text('Disconnect (keep local notes)')),
    const SizedBox(height:16),const Text('HTTPS protects the connection. Note files are not end-to-end encrypted. This is a separate file format, not compatible with Saber or HONOR Notes.') ]))));
}

class Preferences extends StatefulWidget{const Preferences({super.key,required this.vault,required this.sync,required this.onCloud,this.desktop=false});final Vault vault;final SyncEngine sync;final Future<void> Function() onCloud;final bool desktop;@override State<Preferences> createState()=>_PreferencesState();}
class _PreferencesState extends State<Preferences>{Vault get v=>widget.vault;
  Future<void> backup(bool restore)=>Updates.of(v).protect(()=>_backup(restore));
  Future<void> _backup(bool restore)async{try{if(!restore){await saveNotesFile(fileName:'Notes-backup.json',bytes:Uint8List.fromList(utf8.encode(v.exportBackup())));}else{final picked=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['json']);final path=picked?.files.single.path;if(path==null||!mounted)return;final count=v.importBackup(await File(path).readAsString());if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Imported $count records as new copies')));}}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Backup failed: $e')));}}
  Future<void> importLuna()=>Updates.of(v).protect(_importLuna);
  Future<void> _importLuna() async {
    try {
      // Android has no registered MIME type for .luna. Filtering by that
      // extension fails before the system picker opens. The package decoder
      // validates the contents instead of trusting the filename or MIME type.
      final picked = await FilePicker.platform.pickFiles(type: FileType.any);
      if (picked == null || !mounted) return;
      final selected = picked.files.single;
      final path = selected.path;
      final bytes = selected.bytes ?? (path == null ? null : await File(path).readAsBytes());
      if (!mounted) return;
      if (bytes == null || bytes.isEmpty) {
        throw const FormatException('The selected file could not be read or is empty. Save a local copy and try again.');
      }
      final record=await compute(LunaNativePackage.decodeRecovery,bytes);
      if(!mounted)return;
      final id=record['id'] as String;
      final needsMedia=mediaSlots(record).any((slot)=>slot.key[slot.value] is Map);
      if(needsMedia){
        final config=widget.sync.config;
        if(config==null||config.account!=v.account)throw const FormatException('Connect the original Nextcloud account to recover attachments');
        final dav=Dav(config,vault:v);
        try{await dav.hydrate(record);}finally{dav.close();}
      }
      if(!mounted)return;
      final restore=await showDialog<bool>(context:context,builder:(ctx)=>LunaAlertDialog(title:Text('Import ${titleOf(record)}'),content:const Text('Import a separate copy, or restore the original identity for Nextcloud recovery. Restoring does not automatically replace a damaged cloud file; review the recovery conflict after syncing.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Import copy')),FilledButton(onPressed:v.records.containsKey(id)||v.unreadableRecords.containsKey(id)?null:()=>Navigator.pop(ctx,true),child:const Text('Restore original'))]));
      if(restore==null||!mounted)return;
      if(restore){LunaNativePackage.restoreOriginal(v,record);}else{LunaNativePackage.importRecordAsCopy(v,record);}
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(restore?'Original restored locally. Sync and review any cloud conflict.':'Imported as a new editable copy')));
      if(restore)unawaited(widget.sync.sync(manual:true,onlyId:id));
    } on FormatException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not import Luna document: ${e.message}')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not import .luna: $e')));
    }
  }
  Future<void> logs()async{final data=[widget.sync.status,...widget.sync.history,...widget.sync.errors.entries.map((e)=>'${e.key}: ${e.value}')].join('\n');await saveNotesFile(fileName:'Notes-sync-log.txt',bytes:Uint8List.fromList(utf8.encode(data)));}
  int settingsCategory=0;
  @override Widget build(BuildContext context){
    final appearance=<Widget>[const Text('APPEARANCE'),ListTile(dense:true,title:const Text('Appearance'),trailing:LunaChoiceMenu<String>(value:v.preferences['theme'] as String? ?? (v.dark?'dark':'system'),items:const [DropdownMenuItem(value:'system',child:Text('System')),DropdownMenuItem(value:'light',child:Text('Light')),DropdownMenuItem(value:'dark',child:Text('Dark'))],onChanged:(x){if(x!=null)setState(()=>v.setPreference('theme',x));})),LunaSettingSwitch(desktop:widget.desktop||Platform.isWindows,dense:true,title:const Text('AMOLED black'),subtitle:const Text('Use true black app backgrounds in dark mode; keep the editor workspace soft black and preserve paper colors.'),value:v.preferences['amoledBlack']==true,onChanged:(x)=>setState(()=>v.setPreference('amoledBlack',x))),LunaSettingSwitch(desktop:widget.desktop||Platform.isWindows,dense:true,title:const Text('Reduce transparency'),value:v.preferences['reduceTransparency']==true,onChanged:(x)=>setState(()=>v.setPreference('reduceTransparency',x))),LunaSettingSwitch(desktop:widget.desktop||Platform.isWindows,dense:true,title:const Text('Reduce motion'),value:v.preferences['reduceMotion']==true,onChanged:(x)=>setState(()=>v.setPreference('reduceMotion',x))),const ListTile(dense:true,title:Text('Accent color')),Wrap(spacing:10,runSpacing:10,children:[for(int i=0;i<accents.length;i++)Tooltip(message:i==0?'Yellow':'Accent color',child:InkWell(onTap:()async{setState(()=>v.updateAppearance(color:accents[i]));try{if(!widget.desktop)await const MethodChannel('luna/icon').invokeMethod<void>('setIcon',i);}catch(_){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Launcher icon could not be changed.')));}},child:CircleAvatar(backgroundColor:Color(accents[i]),child:v.accent==accents[i]?Icon(Icons.check,color:Color(accents[i]).computeLuminance()>.45?Colors.black:Colors.white):null)))]),ListTile(dense:true,title:const Text('Surface material'),subtitle:SegmentedButton<String>(segments:const [ButtonSegment(value:'frosted',label:Text('Frosted')),ButtonSegment(value:'glass',label:Text('Glass'))],selected:{v.preferences['glassMode']=='glass'?'glass':'frosted'},onSelectionChanged:(x)=>setState(()=>v.setPreference('glassMode',x.first)))),
          SizedBox(height:100,child:Stack(alignment:Alignment.center,children:[Positioned.fill(child:DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(colors:[Color(v.accent),Theme.of(context).colorScheme.surface,Theme.of(context).colorScheme.primary])))),Pill(settings:GlassSettings(v.preferences['reduceTransparency']==true?0:v.blur,v.preferences['reduceTransparency']==true?1:v.opacity,liquid:v.preferences['glassMode']=='glass'),padding:const EdgeInsets.symmetric(horizontal:22,vertical:12),child:const Row(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.edit_outlined),SizedBox(width:12),Text('Live preview'),SizedBox(width:12),Icon(Icons.more_horiz)]))])),
          ListTile(dense:true,title:Text('Blur · ${lunaBlurPercent(v.blur).round()}%'),subtitle:Slider(value:lunaBlurPercent(v.blur),min:0,max:100,onChanged:v.preferences['reduceTransparency']==true?null:(x)=>setState(()=>v.previewAppearance(sigma:lunaBlurRadius(x))),onChangeEnd:(x)=>v.updateAppearance(sigma:lunaBlurRadius(x)))),
          ListTile(dense:true,title:Text('Transparency · ${lunaTransparencyPercent(v.opacity,v.preferences['glassMode']=='glass').round()}%'),subtitle:Slider(value:lunaTransparencyPercent(v.opacity,v.preferences['glassMode']=='glass'),min:0,max:100,onChanged:v.preferences['reduceTransparency']==true?null:(x)=>setState(()=>v.previewAppearance(alpha:lunaOpacity(x,v.preferences['glassMode']=='glass'))),onChangeEnd:(x)=>v.updateAppearance(alpha:lunaOpacity(x,v.preferences['glassMode']=='glass'))))];
    final synchronization=<Widget>[LunaSettingSwitch(desktop:widget.desktop||Platform.isWindows,dense:true,title:const Text('Wi-Fi only'),value:v.preferences['wifiOnly']==true,onChanged:(x)=>setState(()=>v.setPreference('wifiOnly',x))),ListTile(dense:true,title:const Text('Nextcloud account'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>CloudSettings(sync:widget.sync)))),LunaSettingSwitch(desktop:widget.desktop||Platform.isWindows,dense:true,title:const Text('Automatic sync'),value:v.autoSync,onChanged:(x)=>setState(()=>v.updateSync(automatic:x))),LunaSettingSwitch(desktop:widget.desktop||Platform.isWindows,dense:true,title:const Text('Sync after editing'),value:v.afterEdit,onChanged:(x)=>setState(()=>v.updateSync(editing:x))),ListTile(dense:true,title:const Text('Foreground interval'),trailing:LunaChoiceMenu<int>(value:v.interval,items:[30,60,300,900].map((x)=>DropdownMenuItem(value:x,child:Text('$x sec'))).toList(),onChanged:(x){if(x!=null)setState(()=>v.updateSync(seconds:x));})),ListTile(dense:true,title:const Text('Sync now'),onTap:()=>widget.sync.sync(manual:true)),ListTile(dense:true,title:const Text('Sync history'),onTap:()=>showDialog<void>(context:context,builder:(c)=>LunaAlertDialog(title:const Text('Sync history'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[for(final event in widget.sync.history)Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Text(formatSyncEvent(event)))]))))),ListTile(dense:true,title:const Text('Export diagnostics'),onTap:logs)];
    final performance=<Widget>[ListTile(dense:true,title:const Text('Performance diagnostics'),subtitle:const Text('Measure frame timing while diagnostics is enabled'),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>PerformanceDiagnostics(vault:v))))];
    final storage=<Widget>[ListTile(dense:true,title:const Text('Export backup'),onTap:()=>backup(false)),ListTile(dense:true,title:const Text('Import backup as copies'),onTap:()=>backup(true)),ListTile(dense:true,title:const Text('Import Luna document (.luna / .json)'),onTap:importLuna),ListTile(dense:true,title:const Text('Local storage'),subtitle:Text('${(v.storageBytes/1048576).toStringAsFixed(1)} MB${widget.desktop&&v.activeId!=null?' · Close the active document to clean unused files.':''}'),trailing:TextButton(onPressed:widget.sync.busy||widget.desktop&&v.activeId!=null?null:(){final n=v.cleanupLocalBlobs();final pages=v.cleanupLocalPages();setState((){});ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Removed $n unused local attachments and $pages obsolete page files')));},child:const Text('Clean'))),ListTile(dense:true,title:const Text('Diagnostics'),subtitle:Text(v.unreadableRecords.isEmpty?widget.sync.status:'${v.unreadableRecords.length} unreadable records; sync paused'),onTap:()=>showDialog<void>(context:context,builder:(c)=>LunaAlertDialog(title:const Text('Sync diagnostics'),content:SingleChildScrollView(child:Text([...widget.sync.errors.entries,...v.unreadableRecords.entries].map((e)=>'${e.key}: ${e.value}').join('\n'))))))];
    final input=<Widget>[const Text('INPUT'),LunaSettingSwitch(desktop:widget.desktop||Platform.isWindows,dense:true,title:const Text('Stylus pressure sensitivity'),value:v.preferences['stylusPressure']!=false,onChanged:(x)=>setState(()=>v.setPreference('stylusPressure',x))),LunaSettingSwitch(desktop:widget.desktop||Platform.isWindows,dense:true,title:const Text('Draw with finger'),value:v.preferences['fingerDrawing']==true,onChanged:(x)=>setState(()=>v.setPreference('fingerDrawing',x))),LunaSettingSwitch(desktop:widget.desktop||Platform.isWindows,dense:true,title:const Text('Native Android ink'),subtitle:const Text('Applies to Android devices'),value:v.preferences['nativeInk']!=false,onChanged:(x)=>setState(()=>v.setPreference('nativeInk',x)))];
    final groups=<List<Widget>>[appearance,[const Text('SYNCHRONIZATION'),...synchronization],[const Text('STORAGE'),...storage],performance,input,[const AboutSection(),if(Platform.isAndroid||Platform.isWindows)...[const Text("UPDATES"),UpdatePanel(Updates.of(v))]]];
    const names=['Appearance','Synchronization','Storage & Backups','Performance','Input','About'];
    const icons=[Icons.palette_outlined,Icons.cloud_outlined,Icons.storage_outlined,Icons.speed_outlined,Icons.draw_outlined,Icons.info_outline];
    final body=LayoutBuilder(builder:(context,c){if(!widget.desktop&&(c.maxWidth<760||(!Platform.isWindows&&LunaLayoutSpec.of(context).kind!=LunaLayout.tablet)))return LunaHeaderFade(child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:650),child:ListView(padding:const EdgeInsets.all(14),children:[...appearance,const Divider(),const Text('SYNCHRONIZATION'),...synchronization,const Divider(),const Text('STORAGE'),...performance,...storage,if(Platform.isWindows)...[const Divider(),...input],const Divider(),...groups.last]))));
      final rail=widget.desktop&&c.maxWidth<620;return Row(children:[SizedBox(width:rail?60:widget.desktop?196:224,child:LunaFloatingPane(inset:EdgeInsets.fromLTRB(rail?3:8,8,rail?3:4,8),child:ListView(padding:EdgeInsets.all(rail?0:7),children:[for(var i=0;i<names.length;i++)if(rail)IconButton(tooltip:names[i],isSelected:settingsCategory==i,onPressed:()=>setState(()=>settingsCategory=i),icon:Icon(icons[i],size:20),selectedIcon:Icon(icons[i],size:20,color:Theme.of(context).colorScheme.primary))else ListTile(dense:true,leading:Icon(icons[i],size:20),title:Text(names[i],style:const TextStyle(fontSize:13)),selected:settingsCategory==i,selectedTileColor:Theme.of(context).colorScheme.primary.withValues(alpha:.15),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12)),onTap:()=>setState(()=>settingsCategory=i))]))),Expanded(child:AnimatedSwitcher(duration:GlassSettings.of(context).reduceMotion||MediaQuery.of(context).disableAnimations?Duration.zero:const Duration(milliseconds:160),layoutBuilder:(current,previous)=>Stack(fit:StackFit.expand,children:[for(final child in previous)IgnorePointer(child:ExcludeFocus(child:ExcludeSemantics(child:child))),if(current!=null)current]),child:Align(key:ValueKey(settingsCategory),alignment:Alignment.topCenter,child:ConstrainedBox(constraints:BoxConstraints(maxWidth:widget.desktop?650:820),child:ListView(key:PageStorageKey(('settings',settingsCategory)),padding:EdgeInsets.all(rail?12:26),children:[Text(names[settingsCategory],style:const TextStyle(fontSize:24,fontWeight:FontWeight.w600)),const SizedBox(height:22),...(widget.desktop&&(settingsCategory==0||settingsCategory==1||settingsCategory==2||settingsCategory==4)?groups[settingsCategory].skip(1):groups[settingsCategory])]))))) ]);
    });
    return Scaffold(backgroundColor:widget.desktop?lunaWorkspaceBackground(context):null,appBar:AppBar(leading:IconButton(tooltip:'Back',icon:const Icon(Icons.arrow_back),onPressed:()=>Navigator.of(context).maybePop()),title:const Text('Settings'),backgroundColor:lunaHeaderColor(context),scrolledUnderElevation:0),body:body);
  }
}

/// About information uses the same theme and compact tiles as Settings.
class AboutSection extends StatelessWidget {
  const AboutSection({super.key});
  static const version = '1.1.0';
  static const buildNumber = '66';
  static const repository = 'https://github.com/jared-dot/Luma-Notes';

  Future<void> _openLink(BuildContext context, String address) async {
    try {
      if (await launchUrl(Uri.parse(address), mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Keep Settings usable even when no browser is available.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the link.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text('ABOUT'),
      const ListTile(
        dense: true,
        leading: Icon(Icons.description_outlined),
        title: Text('Notes'),
        subtitle: Text('Version $version (build $buildNumber)'),
      ),
      const ListTile(
        dense: true,
        leading: Icon(Icons.person_outline),
        title: Text('Created by'),
        subtitle: Text('Jared Alasa-as'),
      ),
      ListTile(
        dense: true,
        leading: const Icon(Icons.code),
        title: const Text('GitHub'),
        subtitle: const Text('jared-dot/Luma-Notes'),
        trailing: const Icon(Icons.open_in_new, size: 18),
        onTap: () => _openLink(context, repository),
      ),
      ListTile(
        dense: true,
        leading: const Icon(Icons.article_outlined),
        title: const Text('Open-source licenses'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => showLicensePage(context: context, applicationName: 'Notes', applicationVersion: '$version (build $buildNumber)'),
      ),
    ],
  );
}

String formatSyncEvent(String event){final split=event.indexOf(' ');if(split<0)return event;final date=DateTime.tryParse(event.substring(0,split))?.toLocal();if(date==null)return event;String two(int x)=>x.toString().padLeft(2,'0');return '${date.year}-${two(date.month)}-${two(date.day)}  ${two(date.hour)}:${two(date.minute)}:${two(date.second)}\n${event.substring(split+1)}';}

class PerformanceDiagnostics extends StatefulWidget{const PerformanceDiagnostics({super.key,required this.vault});final Vault vault;@override State<PerformanceDiagnostics> createState()=>_PerformanceDiagnosticsState();}
class _PerformanceDiagnosticsState extends State<PerformanceDiagnostics>{
  static final samples=<double>[],uiSamples=<double>[],rasterSamples=<double>[];
  static final cadence=FrameworkCadence();
  static bool recording=false,callbackInstalled=false,cadenceInstalled=false,refreshChanged=false;
  static final frameWindow=FrameCaptureWindow();static Timer? drain;
  static final captureClock=Stopwatch();static int session=0,markerGeneration=0;
  static bool captureStarted=false,draining=false;
  static String get captureStatus=>recording?'Recording':draining?'Finishing late timing batches':captureStarted?'Stopped':'Not started';
  Timer? statusTimer;
  @override void dispose(){statusTimer?.cancel();super.dispose();}
  static int timingBatches=0,timingsReceived=0,timingsAccepted=0;
  static String interaction='General',refreshSource='unavailable';static double? refreshHz;
  static Map graphics={};String nativeMetrics='Native stylus counts not yet read';
  @override void initState(){super.initState();statusTimer=Timer.periodic(const Duration(seconds:1),(_){if(mounted&&ModalRoute.of(context)?.isCurrent==true&&(recording||draining))setState((){});});WidgetsBinding.instance.addPostFrameCallback((_){if(mounted)unawaited(readInkMetrics());});}
  Future<void> readInkMetrics()async{if(Platform.isWindows){Map? data;try{data=await const MethodChannel('luna/graphics').invokeMapMethod<String,dynamic>('read');}catch(_){}if(mounted)setState((){nativeMetrics=WindowsPlatform.penReport;graphics=data??{};final hz=data?['refreshHz'];if(hz is num&&hz.isFinite&&hz>1){if(cadence.callbacks>0&&refreshHz!=null&&refreshHz!=hz)refreshChanged=true;refreshHz=hz.toDouble();refreshSource='Windows current monitor mode (nominal)';}});return;}try{final m=await const MethodChannel('luna/ink-diagnostics').invokeMethod<Map>('read');if(mounted)setState(()=>nativeMetrics='Android stylus events: ${m?['nativeEvents']}\nAndroid historical samples: ${m?['historicalSamples']}\nNative committed strokes: ${m?['jetpackStrokes']}\nNative confirmed samples: ${m?['jetpackSamples']}\nPredicted preview events: ${m?['predictedEvents']}\nNative front-buffer draws: ${m?['frontBufferFrames']}\nNative preview tiles active / peak: ${m?['activePreviewTiles']} / ${m?['peakPreviewTiles']}\nCustom preview fallbacks: ${m?['previewFallbacks']}\nNative ink error: ${m?['inkError']}');}catch(_){}}
  static void record(List<ui.FrameTiming> frames){
    SettledTiles.recordZoomFrames(frames);timingBatches++;timingsReceived+=frames.length;
    for(final f in frames){if(!frameWindow.accepts(f))continue;timingsAccepted++;samples.add(f.totalSpan.inMicroseconds/1000);uiSamples.add(f.buildDuration.inMicroseconds/1000);rasterSamples.add(f.rasterDuration.inMicroseconds/1000);}
    for(final list in [samples,uiSamples,rasterSamples]){if(list.length>600)list.removeRange(0,list.length-600);}
  }
  static void observeFrameworkFrame(Duration _){if(recording)cadence.add(SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds);}
  void resetFrames(){markerGeneration++;samples.clear();uiSamples.clear();rasterSamples.clear();cadence.reset();timingBatches=0;timingsReceived=0;timingsAccepted=0;frameWindow.reset();if(recording){final marker=markerGeneration;SchedulerBinding.instance.addPostFrameCallback((_){if(recording&&markerGeneration==marker)frameWindow.begin(SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds);});SchedulerBinding.instance.ensureVisualUpdate();}}
  void toggle(){
    if(draining)return;setState((){recording=!recording;drain?.cancel();final binding=SchedulerBinding.instance;
      if(recording){
        session++;captureStarted=true;captureClock..reset()..start();LunaWheelMotion.resetMetrics();InkPainter.resetMissMetrics();
        final rate=View.of(context).display.refreshRate;refreshChanged=false;graphics={};
        refreshHz=!Platform.isWindows&&rate.isFinite&&rate>1?rate:null;
        refreshSource=refreshHz==null?'unavailable':'Flutter display API (reported)';
        if(!cadenceInstalled){binding.addPersistentFrameCallback(observeFrameworkFrame);cadenceInstalled=true;}
        if(!callbackInstalled){binding.addTimingsCallback(record);callbackInstalled=true;}
        SettledTiles.setZoomMetrics(true);resetFrames();
      }else{
        captureClock.stop();draining=true;final marker=++markerGeneration;binding.addPostFrameCallback((_){if(!recording&&markerGeneration==marker)frameWindow.end(binding.currentSystemFrameTimeStamp.inMicroseconds);});binding.ensureVisualUpdate();
        // Release engines can deliver timings in batches. Allow a bounded
        // drain after stop without forcing any additional rendering.
        drain=Timer(const Duration(seconds:4),(){if(recording)return;binding.removeTimingsCallback(record);callbackInstalled=false;draining=false;SettledTiles.setZoomMetrics(false);if(mounted)setState((){});});
      }
    });unawaited(readInkMetrics());
  }
  String stage(String name,List<double> values){if(values.isEmpty)return '$name: unavailable';final sorted=List<double>.of(values)..sort();final mean=sorted.reduce((a,b)=>a+b)/sorted.length;return '$name: mean ${mean.toStringAsFixed(2)} ms · p95 ${sorted[((sorted.length-1)*.95).round()].toStringAsFixed(2)} ms';}
  String report(){
    final copy=List<double>.of(samples)..sort();final hz=refreshHz;final budget=hz==null||refreshChanged?null:1000/hz;
    final median=cadence.medianMs;
    return [
      'Notes ${AboutSection.version} (build ${AboutSection.buildNumber})','Interaction: $interaction','Capture: $captureStatus · session $session · ${(captureClock.elapsedMilliseconds/1000).toStringAsFixed(1)} seconds','Engine timing callback registered: $callbackInstalled · framework observer installed: $cadenceInstalled',if(!captureStarted)'Hardware-only report: start recording before measuring a workload.',if(captureStarted&&cadence.callbacks==0)'No framework frames observed. Start recording, leave this screen and interact, then return and stop.',if(draining)'Timing batches are still arriving; wait for Stopped before export.',
      if(Platform.isWindows)...['Configured backend: Flutter 3.38.5 Windows default (Skia/ANGLE; runtime backend not independently verified)','Flutter DXGI adapter: ${graphics['adapter']??'unavailable'}','Software adapter flag: ${graphics['softwareAdapter']??'unavailable'}','Adapter dedicated memory MiB: ${graphics['dedicatedMiB']??'unavailable'}','Monitor: ${graphics['monitor']??'unavailable'} · DPI: ${graphics['dpi']??'unavailable'}','Process private memory MiB: ${graphics['privateMiB']??'unavailable'}'],
      'Display refresh: ${hz?.toStringAsFixed(1)??'unavailable'} Hz ($refreshSource)${refreshChanged?' · changed during capture':''}',
      'Presented FPS / GPU utilization / input-to-photon latency: unavailable (requires presentation tracing)',
      'Framework frame callbacks: ${cadence.callbacks}',
      'Framework active-frame median interval: ${median?.toStringAsFixed(2)??'unavailable'} ms (not presented FPS; gaps >250 ms excluded)',
      'Frame samples (retained): ${copy.length}','Timing callbacks: $timingBatches · received: $timingsReceived · accepted: $timingsAccepted',
      if(timingsReceived==0)'Engine timing delivery: no callbacks received; framework cadence is independent',
      if(timingsReceived>0&&timingsAccepted==0)'Engine timing delivery: callbacks received but no samples inside capture window',
      'Pipeline budget overruns: ${copy.isEmpty||budget==null?'unavailable':List.generate(uiSamples.length,(i)=>uiSamples[i]>budget||rasterSamples[i]>budget).where((x)=>x).length}',
      stage('Total frame span',copy),stage('UI build',uiSamples),stage('Raster',rasterSamples),
      'Process RSS: ${(ProcessInfo.currentRss/1048576).toStringAsFixed(1)} MiB',StorageMetrics.report,
      'Image cache: ${(PaintingBinding.instance.imageCache.currentSizeBytes/1048576).toStringAsFixed(1)} MiB',
      'Pending records: ${widget.vault.records.keys.where(widget.vault.dirty).length}',InkInputMetrics.report,EasyWritingMetrics.report,SettledTiles.report,InkPainter.cacheMissReport,LunaWheelMotion.report,nativeMetrics
    ].join('\n');
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Performance diagnostics')),body:ListView(padding:const EdgeInsets.all(20),children:[SwitchListTile(title:const Text('Record frame timings'),subtitle:const Text('Opt-in; remains active when you leave this screen. Turn off when finished.'),value:recording,onChanged:draining?null:(_)=>toggle()),Text('$captureStatus · ${(captureClock.elapsedMilliseconds/1000).toStringAsFixed(1)} s · ${cadence.callbacks} framework frames · $timingsAccepted timings'),LunaChoiceMenu<String>(value:interaction,isExpanded:true,decoration:const InputDecoration(labelText:'Interaction label'),items:[for(final label in ['General','Panning','Zoom','Handwriting','Pane resizing','Document switching','Formatting','List / gallery','PNG export','Writing Pad'])DropdownMenuItem(value:label,child:Text(label))],onChanged:recording||draining?null:(value)=>setState(()=>interaction=value??'General')),SelectableText(report()),TextButton(onPressed:readInkMetrics,child:const Text('Refresh results')),TextButton(onPressed:recording||draining?null:()async{captureStarted=false;captureClock.reset();LunaWheelMotion.resetMetrics();InkPainter.resetMissMetrics();InkInputMetrics.reset();WindowsPlatform.resetPenMetrics();EasyWritingMetrics.reset();resetFrames();SettledTiles.resetMetrics();try{await const MethodChannel('luna/ink-diagnostics').invokeMethod('reset');}catch(_){}await readInkMetrics();},child:const Text('Reset ink counters')),TextButton(onPressed:recording||draining?null:()async{await readInkMetrics();if(!mounted)return;await saveNotesFile(fileName:'Notes-performance.txt',bytes:Uint8List.fromList(utf8.encode(report())));},child:const Text('Export report')),TextButton(onPressed:(){PaintingBinding.instance.imageCache.clear();SettledTiles.clear();setState((){});},child:const Text('Clear decoded image cache')),const Text('Frame spans are not a measured FPS or stylus latency. Native counts include all stylus events, while Flutter counts cover drawing canvases; counts are not a direct dropped-sample measurement. Budget uses the queried nominal refresh rate, not a hardcoded 60 Hz. Framework callbacks are not presentation events. Wait four seconds after stopping before exporting.') ]));
}
