import 'luna_glass.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:crypto/crypto.dart';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'model.dart';
import 'package:file_picker/file_picker.dart';

const pdfImportMaxBytes=64*1024*1024;
const pdfImportMaxPages=5000;
class PdfImportFailure implements Exception {
  const PdfImportFailure(this.stage,this.code,this.message);
  final String stage,code,message;
  @override String toString()=>'$message\n[$stage / $code]';
}
Map<String,String> readPdfSource(String path){
  final file=File(path);
  if(!file.existsSync())throw const PdfImportFailure('read','PDF_MISSING','The temporary PDF is missing. Select the document again.');
  final size=file.lengthSync();
  if(size==0)throw const PdfImportFailure('read','PDF_EMPTY','The selected file is empty.');
  if(size>pdfImportMaxBytes)throw PdfImportFailure('read','PDF_TOO_LARGE','PDF exceeds the 64 MiB import limit (bytes=$size).');
  final stream=file.openSync();
  try{
    final bytes=stream.readSync(size+1);
    if(bytes.length!=size)throw const PdfImportFailure('read','PDF_CHANGED','The PDF changed while reading. Select it again.');
    if(!latin1.decode(bytes.take(1024).toList()).contains('%PDF-'))throw const PdfImportFailure('read','PDF_HEADER','Selected document has no PDF header.');
    return {'id':sha256.convert(bytes).toString(),'data':base64Encode(bytes)};
  }finally{stream.closeSync();}
}
int pdfImportPreviewEdge(int quality)=>math.min(1536,pdfRasterEdge(quality));
int pdfRasterEdge(int target){for(final edge in pdfPageTiers){if(edge>=target)return edge;}return 4096;}
List<Json> buildPdfPages(String id,List<dynamic> dimensions,int quality,double paperWidth){
  if(!validHash(id)||quality<128||quality>4096||!paperWidth.isFinite||paperWidth<=0)throw const PdfImportFailure('pages','PDF_METADATA','Invalid PDF import metadata.');
  if(dimensions.isEmpty||dimensions.length>pdfImportMaxPages)throw const PdfImportFailure('pages','PDF_PAGE_COUNT','PDF must contain 1 to 5000 pages.');
  final pages=<Json>[];
  for(final (i,dimension) in dimensions.indexed){
    final parts=dimension is String?dimension.split(':'):const <String>[];
    final w=parts.length==2?double.tryParse(parts[0]):null,h=parts.length==2?double.tryParse(parts[1]):null;
    if(w==null||h==null||!w.isFinite||!h.isFinite||w<=0||h<=0)throw PdfImportFailure('pages','PDF_DIMENSIONS','Invalid dimensions on page ${i+1}.');
    final ratio=w/h;if(!ratio.isFinite||ratio<=0)throw PdfImportFailure('pages','PDF_DIMENSIONS','Invalid aspect ratio on page ${i+1}.');
    final page=newPage(paperWidth:paperWidth);page['pdfBackground']=PdfSourceRef(id,i,quality).encoded;page['pdfRatio']=ratio;page['height']=math.max(200.0,math.min(3000.0,paperWidth/ratio));pages.add(page);
  }
  return pages;
}
String pdfImportTitle(Object? name){final text=(name is String?name:'').replaceAll(RegExp(r'[\x00-\x1f\x7f]'),' ').replaceFirst(RegExp(r'\.pdf$',caseSensitive:false),'').trim();return text.isEmpty?'Imported PDF':String.fromCharCodes(text.runes.take(150));}
PdfImportFailure pdfFailure(Object error,String stage){
  if(error is PdfImportFailure)return error;
  if(error is PlatformException){final details=error.details;final where=details is Map&&details['stage'] is String?details['stage'] as String:stage;final extra=details is Map?[for(final k in ['type','bytes','page','pages','width','height','edge','errno'])if(details[k]!=null)'$k=${details[k]}'].join(', '):'';return PdfImportFailure(where,error.code,'${error.message??'Android PDF operation failed.'}${extra.isEmpty?'':' ($extra)'}');}
  if(error is MissingPluginException)return PdfImportFailure(stage,'PDF_BRIDGE','PDF support is unavailable in this app build. Reinstall the signed update.');
  if(error is TimeoutException)return PdfImportFailure(stage,stage=='decode'?'PDF_DECODE_TIMEOUT':'PDF_TIMEOUT',stage=='decode'?'The first PDF page did not decode within 15 seconds. Try Smaller quality or re-export the PDF.':'PDF operation took too long. Download a local copy or try a smaller file.');
  if(error is FileSystemException)return PdfImportFailure(stage,'PDF_STORAGE','Could not access PDF storage. Check available space and retry. (errno=${error.osError?.errorCode??'unknown'})');
  if(stage=='save')return PdfImportFailure(stage,'PDF_SAVE_FAILED','Could not commit the imported PDF. Check available storage and reopen the note before retrying.');
  return PdfImportFailure(stage,'PDF_${error.runtimeType}','PDF operation failed during $stage. Try an unlocked local copy.');
}
Future<void> showPdfImportError(BuildContext context,Object error,{String stage='import',String title='PDF import failed'})async{
  final failure=pdfFailure(error,stage);debugPrint('LunaPdf: $failure');
  if(!context.mounted)return;
  await showDialog<void>(context:context,builder:(c)=>LunaAlertDialog(title:Text(title),content:SelectableText('$failure'),actions:[TextButton(onPressed:()=>Clipboard.setData(ClipboardData(text:'$failure')),child:const Text('Copy diagnostics')),TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Close'))]));
}

void writePdfSource(List<String> args){final f=File(args[0]);final bytes=base64Decode(args[1]);if(sha256.convert(bytes).toString()!=args[2])throw const FormatException('PDF source checksum mismatch');final tmp=File('${f.path}.${newId()}.pending');try{tmp.writeAsBytesSync(bytes,flush:true);tmp.renameSync(f.path);}finally{if(tmp.existsSync())tmp.deleteSync();}}
String? pdfSourceFor(Json record,dynamic marker){final ref=PdfSourceRef.parse(marker);if(ref==null)return null;final sources=record['pdfSources'];final value=sources is Map?sources[ref.id]:null;return value is String?value:null;}

/// The exact same cache identity is used by the importer, viewer and Android.
String pdfPageCacheName(PdfSourceRef ref)=>'v2-${ref.id}-${ref.page}-${ref.edge}.png';
const pdfPageTiers=<int>[256,512,1024,1536,2048,3072,4096];
int pdfPageDisplayEdge(int requested,double scale,{bool thumbnail=false}){
  if(thumbnail)return 256;
  final safe=scale.isFinite&&scale>0?scale:1.0;
  return pdfRasterEdge((requested*safe).clamp(128.0,4096.0).ceil());
}
int pdfInitialDisplayEdge(int target)=>math.min(target,1024);
List<int> pdfPreviewTiers(int target)=>[target,
  for(final edge in pdfPageTiers.reversed)if(edge<target)edge,
  for(final edge in pdfPageTiers)if(edge>target)edge,
];

/// Resolve and decode before reporting a page ready. The same FileImage key
/// is then reused by the Image widget; no full-page byte copy or second codec
/// is required on the ordinary display path.
Future<ImageProvider> decodePdfDisplayImage(FileImage image,{Duration timeout=const Duration(seconds:12)})async{
  final ready=Completer<void>();
  final stream=image.resolve(ImageConfiguration.empty);
  final listener=ImageStreamListener((info,_) {info.dispose();if(!ready.isCompleted)ready.complete();},onError:(Object error,StackTrace? stack){if(!ready.isCompleted)ready.completeError(error,stack);});
  stream.addListener(listener);
  try{await ready.future.timeout(timeout);return image;}
  on TimeoutException{throw const PdfImportFailure('decode','PDF_DISPLAY_DECODE_TIMEOUT','PDF page image decoding timed out. Retry the page.');}
  catch(_){throw const PdfImportFailure('decode','PDF_DISPLAY_DECODE','The rendered PDF page image is damaged. Retry the page.');}
  finally{stream.removeListener(listener);}
}

/// Source and page caches are disposable. Original PDF bytes remain the sole
/// synced attachment. Cached images bypass the native queue entirely.
class NativePdfCache{
  NativePdfCache({Future<Directory> Function()? directory}):_directory=directory??getTemporaryDirectory;
  static final instance=NativePdfCache();
  static const channel=MethodChannel('luna/pdf');
  final Future<Directory> Function() _directory;
  Future<Directory>? _root;
  Future<Directory> _cacheRoot()async{
    try{return await (_root??=_directory().timeout(const Duration(seconds:5)));}catch(_){_root=null;rethrow;}
  }
  final _sources=<String,Future<File>>{};
  final _jobs=<String,Future<ImageProvider>>{};
  final _cacheReads=<String,Future<ImageProvider?>>{};
  final _foreground=<Future<void> Function()>[],_background=<Future<void> Function()>[];
  bool _draining=false;
  final _failures=<String,PdfImportFailure>{};
  String _pageKey(PdfSourceRef ref)=>'${ref.id}:${ref.page}';
  PdfImportFailure? failureFor(PdfSourceRef ref)=>_failures[_pageKey(ref)];
  void rememberFailure(PdfSourceRef ref,Object error){
    final failure=pdfFailure(error,'render');_failures[_pageKey(ref)]=PdfImportFailure(failure.stage,failure.code,'${failure.message}\nDisplay context: page=${ref.page+1}, edge=${ref.edge}');
    while(_failures.length>64){_failures.remove(_failures.keys.first);}
    debugPrint('LunaPdf: page=${ref.page+1} edge=${ref.edge} $failure');
  }
  Future<File> _source(String id,String data){
    if(!validHash(id))return Future.error(const PdfImportFailure('render-source','PDF_SOURCE_ID','The PDF source reference is invalid.'));
    return _sources.putIfAbsent(id,()async{try{final dir=await _cacheRoot();final folder=Directory('${dir.path}/native-pdf-sources');await folder.create(recursive:true);final f=File('${folder.path}/$id.pdf');
    final expectedLength=data.length~/4*3-(data.endsWith('==')?2:data.endsWith('=')?1:0);if(!await f.exists()||await f.length()!=expectedLength)await compute(writePdfSource,[f.path,data,id]);return f;}finally{_sources.remove(id);}});
  }
  Future<File> _pageFile(PdfSourceRef ref)async=>File('${(await _cacheRoot()).path}/native-pdf-pages/${pdfPageCacheName(ref)}');
  Future<ImageProvider?> _cached(PdfSourceRef ref)=>_cacheReads.putIfAbsent(ref.encoded,()async{
    try{
      final file=await _pageFile(ref);
      if(!await file.exists())return null;
      if(await file.length()==0){try{await file.delete();}on FileSystemException{/* another caller removed it */}return null;}
      final provider=FileImage(file);
      try{return await decodePdfDisplayImage(provider);}
      on PdfImportFailure catch(e){
        if(e.code!='PDF_DISPLAY_DECODE')rethrow;
        await provider.evict();try{await file.delete();}on FileSystemException{/* disposable cache */}
        debugPrint('LunaPdf: discarded damaged cache page=${ref.page+1} edge=${ref.edge}');return null;
      }
    }finally{_cacheReads.remove(ref.encoded);}
  });
  void _enqueue(Future<void> Function() task,{required bool background}){
    (background?_background:_foreground).add(task);
    if(!_draining){_draining=true;unawaited(_drain());}
  }
  Future<void> _drain()async{
    try{while(_foreground.isNotEmpty||_background.isNotEmpty){final queue=_foreground.isNotEmpty?_foreground:_background;await queue.removeAt(0)();}}
    finally{_draining=false;}
  }
  Future<ImageProvider> _render(PdfSourceRef ref,String source,{required bool background}){
    final result=Completer<ImageProvider>();
    var expired=false;var stage='render-queue';
    late final Future<void> Function() task;
    final deadline=Timer(const Duration(seconds:45),(){expired=true;_foreground.remove(task);_background.remove(task);if(!result.isCompleted)result.completeError(PdfImportFailure(stage,'PDF_RENDER_TIMEOUT','PDF page ${ref.page+1} timed out at $stage. Retry the page.'));});
    task=()async{
      if(expired)return;
      try{
        stage='render-cache';final cached=await _cached(ref).timeout(const Duration(seconds:15));if(expired)return;
        if(cached!=null){result.complete(cached);return;}
        stage='render-source';final f=await _source(ref.id,source).timeout(const Duration(seconds:30));if(expired)return;
        stage='render-native';final output=Platform.isWindows?await _pageFile(ref):null;if(output!=null)await output.parent.create(recursive:true);final path=await channel.invokeMethod<String>('renderPage',{'path':f.path,'page':ref.page,'edge':ref.edge,if(output!=null)'output':output.path}).timeout(const Duration(seconds:35));if(expired)return;
        if(path==null)throw const PdfImportFailure('render-native','PDF_RENDER_RESULT','Android returned no PDF page.');
        final file=File(path);if(!await file.exists()||await file.length()==0)throw const PdfImportFailure('render-cache','PDF_RENDER_EMPTY','Android produced an empty PDF image.');
        stage='decode';final provider=await decodePdfDisplayImage(FileImage(file));if(!expired)result.complete(provider);
      }catch(e,stack){if(!expired&&!result.isCompleted)result.completeError(e is TimeoutException?PdfImportFailure(stage,'PDF_RENDER_TIMEOUT','PDF page ${ref.page+1} timed out at $stage. Retry the page.'):pdfFailure(e,stage),stack);}
      finally{deadline.cancel();}
    };
    _enqueue(task,background:background);
    return result.future;
  }
  Future<ImageProvider> provider(PdfSourceRef ref,String? source,{bool background=false}){
    if(source==null||source.isEmpty)return Future.error(const PdfImportFailure('render-source','PDF_SOURCE_MISSING','The original PDF source is unavailable. Restore the note from a complete backup or sync.'));
    if(!validHash(ref.id)||ref.page<0)return Future.error(const PdfImportFailure('render-source','PDF_SOURCE_ID','The PDF page reference is invalid.'));
    final key=ref.encoded;
    return _jobs.putIfAbsent(key,()async{
      try{
        // Cached pages, including the imported first page, never wait behind
        // a stalled renderer or a page manager's thumbnail requests.
        final cached=await _cached(ref).timeout(const Duration(seconds:15));
        final image=cached??await _render(ref,source,background:background);
        _failures.remove(_pageKey(ref));return image;
      }catch(e){rememberFailure(ref,e);rethrow;}finally{_jobs.remove(key);}
    });
  }
  Future<({ImageProvider image,int edge})> preview(PdfSourceRef ref,String? source,{bool thumbnail=false})async{
    try{
      if(source==null||source.isEmpty)throw const PdfImportFailure('render-source','PDF_SOURCE_MISSING','The original PDF source is unavailable. Restore the note from a complete backup or sync.');
      if(!validHash(ref.id)||ref.page<0)throw const PdfImportFailure('render-source','PDF_SOURCE_ID','The PDF page reference is invalid.');
      // Only probe deterministic filenames; no directory walk or raster work.
      for(final edge in pdfPreviewTiers(ref.edge)){
        if(thumbnail&&edge>1536)continue;
        final candidate=PdfSourceRef(ref.id,ref.page,edge);
        final cached=await _cached(candidate).timeout(const Duration(seconds:15));
        if(cached!=null){_failures.remove(_pageKey(ref));return (image:cached,edge:edge);}
      }
      final edge=pdfInitialDisplayEdge(ref.edge);
      return (image:await provider(PdfSourceRef(ref.id,ref.page,edge),source,background:thumbnail),edge:edge);
    }catch(e){rememberFailure(ref,e);rethrow;}
  }
}

/// A completed import is staged off-document. Cancellation never inserts pages.
class ImportedPdf {
  const ImportedPdf(this.id,this.data,this.pages,{this.name='Imported PDF'});
  final String id,data,name;
  final List<Json> pages;
}
/// Persist the validated import before exposing it in the library/editor.
Future<void> persistPdfRecord(Vault vault,Json record)async{
  PreparedEditorSave? prepared;
  try{
    prepared=await vault.prepareSave(record);
    if(prepared==null||!vault.commitPrepared(prepared,protectIndex:true))throw const PdfImportFailure('save','PDF_SAVE_CONFLICT','The note changed while saving the PDF. Retry the import.');
  }catch(e){throw pdfFailure(e,'save');}finally{prepared?.discard();}
}
/// Cancellation only wins while preparing. Once durable commit starts the
/// UI stays modal until it succeeds or reports a storage failure.
class PdfImportCancellation {
  final _cancelled=Completer<void>();bool _committing=false;
  bool get cancelled=>_cancelled.isCompleted;
  bool get committing=>_committing;
  bool cancel(){if(cancelled||committing)return false;_cancelled.complete();return true;}
  bool beginCommit(){if(cancelled)return false;_committing=true;return true;}
  Future<T?> race<T>(Future<T?> job,Duration timeout)=>Future.any<T?>([job,_cancelled.future.then<T?>((_)=>null)]).timeout(timeout);
}
Future<void> verifyPdfImportPreview(File file)async{
    ui.Codec? codec;ui.Image? image;
    try{final length=await file.length();if(length<=0||length>12*1024*1024)throw StateError('Invalid preview length');final bytes=await file.readAsBytes();codec=await ui.instantiateImageCodec(bytes);final frame=await codec.getNextFrame();image=frame.image;if(image.width<=0||image.height<=0||image.width>1536||image.height>1536)throw StateError('Empty page');}
    catch(_){throw const PdfImportFailure('decode','PDF_PAGE_DECODE','The first PDF page could not be decoded. Try Smaller quality or export a fresh PDF.');}
    finally{image?.dispose();codec?.dispose();}
  }

class PdfImporter {
  static const _channel=MethodChannel('luna/pdf');
  static bool _busy=false;
  static Future<ImportedPdf?> _pickWindows(BuildContext context,int quality,double paperWidth,Future<void> Function(ImportedPdf)? commit,{String? droppedPath})async{
    final picked=droppedPath==null?await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['pdf']):null;
    final path=droppedPath??picked?.files.single.path;if(path==null||!context.mounted)return null;
    final gate=PdfImportCancellation(),progress=ValueNotifier<String>('Reading PDF…');
    final route=DialogRoute<void>(context:context,barrierDismissible:false,builder:(_)=>PopScope(canPop:false,child:ValueListenableBuilder<String>(valueListenable:progress,builder:(_,label,__)=>LunaAlertDialog(title:const Text('Import PDF'),content:Column(mainAxisSize:MainAxisSize.min,children:[const LinearProgressIndicator(),const SizedBox(height:12),Text(label)]),actions:[TextButton(onPressed:gate.committing?null:()=>gate.cancel(),child:const Text('Cancel'))]))));
    unawaited(Navigator.of(context).push(route));
    try{
      final source=await gate.race(compute(readPdfSource,path),const Duration(minutes:2));if(source==null||gate.cancelled||!context.mounted)return null;
      final id=source['id']!,data=source['data']!;
      final folder=Directory('${(await getTemporaryDirectory()).path}/native-pdf-sources');await folder.create(recursive:true);
      final file=File('${folder.path}/$id.pdf');if(!await file.exists())await compute(writePdfSource,[file.path,data,id]);
      if(gate.cancelled||!context.mounted)return null;
      progress.value='Inspecting PDF pages…';
      final dimensions=await gate.race(_channel.invokeListMethod<dynamic>('inspect',{'path':file.path}),const Duration(minutes:2));
      if(dimensions==null||gate.cancelled||!context.mounted)return null;
      final pages=buildPdfPages(id,dimensions,quality,paperWidth),edge=pdfImportPreviewEdge(quality);
      progress.value='Rendering first page…';
      final previewDir=Directory('${folder.parent.path}/native-pdf-pages');await previewDir.create(recursive:true);
      final output=File('${previewDir.path}/${pdfPageCacheName(PdfSourceRef(id,0,edge))}');
      final rendered=await gate.race(_channel.invokeMethod<String>('renderPage',{'path':file.path,'page':0,'edge':edge,'output':output.path}),const Duration(seconds:35));
      if(rendered==null||gate.cancelled||!context.mounted)return null;
      await verifyPdfImportPreview(File(rendered)).timeout(const Duration(seconds:15));
      if(gate.cancelled||!context.mounted)return null;
      final imported=ImportedPdf(id,data,pages,name:pdfImportTitle(File(path).uri.pathSegments.last));
      if(commit!=null){if(!gate.beginCommit())return null;progress.value='Saving PDF…';await commit(imported);}
      return imported;
    }finally{if(route.isActive)route.navigator?.removeRoute(route);unawaited(route.completed.then<void>((_)=>progress.dispose()));}
  }
  static Future<void> _delete(Map<String,dynamic>? result)async{
    for(final key in ['path','previewPath']){final path=result?[key];if(path is String&&File(path).uri.pathSegments.last.startsWith(key=='path'?'luna-import-':'luna-preview-')){try{await File(path).delete();}on FileSystemException{/* already moved or deleted */}}}
  }
  static Future<void> _cancel(String token)async{try{await _channel.invokeMethod<void>('cancelImport',{'token':token}).timeout(const Duration(seconds:3));}catch(e){debugPrint('LunaPdf: cancel bridge ${e.runtimeType}');}}
  static Future<ImportedPdf?> pick(BuildContext context,{required double paperWidth,Future<void> Function(ImportedPdf)? commit,String? droppedPath})async{
    if(_busy)throw const PdfImportFailure('picker','PDF_BUSY','Another PDF import is running.');
    if(!Platform.isAndroid&&!Platform.isWindows)throw const PdfImportFailure('picker','PDF_PLATFORM','PDF import is unavailable on this platform.');
    _busy=true;String stage='quality';Map<String,dynamic>? lastStatus;Map<String,dynamic>? inspection;
    try{
      final quality=await showDialog<int>(context:context,builder:(c)=>LunaSimpleDialog(title:const Text('PDF quality'),children:[for(final e in [(1000,'Smaller'),(1400,'Balanced'),(2200,'High quality')])SimpleDialogOption(onPressed:()=>Navigator.pop(c,e.$1),child:Text(e.$2))]));
      if(quality==null||!context.mounted)return null;
      if(Platform.isWindows)return await _pickWindows(context,quality,paperWidth,commit,droppedPath:droppedPath);
      final token=newId(),gate=PdfImportCancellation(),progress=ValueNotifier<String>('Selecting PDF…');
      Map<String,dynamic>? result;bool abandoned=false,polling=false;Future<Map<String,String>>? sourceRead;Timer? poll;
      void cancel(){if(gate.cancel())unawaited(_cancel(token));}
      final route=DialogRoute<void>(context:context,barrierDismissible:false,builder:(_)=>PopScope(canPop:false,child:ValueListenableBuilder<String>(valueListenable:progress,builder:(_,v,__)=>LunaAlertDialog(title:const Text('Import PDF'),content:Column(mainAxisSize:MainAxisSize.min,children:[const LinearProgressIndicator(),const SizedBox(height:12),Text(v)]),actions:[TextButton(onPressed:gate.committing?null:cancel,child:const Text('Cancel'))]))));
      unawaited(Navigator.of(context).push(route));
      try{
        stage='picker';
        final request=_channel.invokeMapMethod<String,dynamic>('importPdf',{'token':token,'previewEdge':pdfImportPreviewEdge(quality)});
        unawaited(request.then<void>((lateResult)async{if(abandoned||gate.cancelled)await _delete(lateResult);},onError:(Object _,StackTrace __){}));
        poll=Timer.periodic(const Duration(milliseconds:500),(_)async{if(polling||abandoned||stage!='picker')return;polling=true;try{final status=await _channel.invokeMapMethod<String,dynamic>('importStatus',{'token':token});if(!abandoned&&stage=='picker'&&status!=null){lastStatus=status;final label=status['label'];if(label is String)progress.value=label;}}catch(_){}finally{polling=false;}});
        result=await gate.race<Map<String,dynamic>>(request,const Duration(minutes:5));poll.cancel();
        if(result==null||gate.cancelled||!context.mounted)return null;
        stage='decode';final path=result['path'];final dimensions=result['pages'];final previewPath=result['previewPath'];final previewEdge=result['previewEdge'];inspection={'bytes':result['size'],'pages':dimensions is List?dimensions.length:null,'firstPage':dimensions is List&&dimensions.isNotEmpty?dimensions.first:null,'quality':quality,'edge':previewEdge};
        if(path is! String||dimensions is! List||previewPath is! String||previewEdge is! int||previewEdge!=pdfImportPreviewEdge(quality))throw const PdfImportFailure('inspect','PDF_RESULT','Android returned incomplete PDF inspection data.');
        progress.value='Decoding first PDF page…';
        final decoded=await gate.race(verifyPdfImportPreview(File(previewPath)).then((_)=>true),const Duration(seconds:15));
        if(decoded!=true||gate.cancelled||!context.mounted)return null;
        stage='read';progress.value='Reading original PDF…';
        final read=compute(readPdfSource,path);sourceRead=read;
        final source=await gate.race(read,const Duration(minutes:2));
        if(source==null||gate.cancelled||!context.mounted)return null;
        final id=source['id']!,data=source['data']!;
        stage='pages';final pages=buildPdfPages(id,dimensions,quality,paperWidth);
        stage='cache';final cache=Directory('${(await getTemporaryDirectory()).path}/native-pdf-sources');await cache.create(recursive:true);
        final cached=File('${cache.path}/$id.pdf');
        // Move the validated source atomically; it can also be reconstructed from data.
        try{await File(path).rename(cached.path);}on FileSystemException{if(!await cached.exists())debugPrint('LunaPdf: source cache move failed; reconstructing from verified bytes');}
        if(gate.cancelled||!context.mounted)return null;
        // Keep the validated preview under its real tier, including High quality.
        // The viewer uses it immediately and refines only after interaction settles.
        {
          try{final folder=Directory('${cache.parent.path}/native-pdf-pages');await folder.create(recursive:true);await File(previewPath).rename('${folder.path}/${pdfPageCacheName(PdfSourceRef(id,0,previewEdge))}');}on FileSystemException{/* disposable cache; normal rendering can rebuild */}
        }
        if(gate.cancelled||!context.mounted)return null;
        final imported=ImportedPdf(id,data,pages,name:pdfImportTitle(result['name']));
        if(commit!=null){if(!gate.beginCommit())return null;stage='save';progress.value='Saving ${pages.length} PDF ${pages.length==1?'page':'pages'}…';await commit(imported);}
        return imported;
      }catch(_){
        cancel();rethrow;
      }finally{
        abandoned=true;poll?.cancel();
        if(result==null||gate.cancelled)unawaited(_cancel(token));
        if(route.isActive)route.navigator?.removeRoute(route);
        unawaited(route.completed.then<void>((_)=>progress.dispose()));final read=sourceRead;if(read==null){await _delete(result);}else{final owned=result;unawaited(read.then<void>((_)=>_delete(owned),onError:(Object _,StackTrace __)=>_delete(owned)));}
      }
    }catch(e){
      final status=lastStatus;
      final reportedStage=status?['stage'];
      final actualStage=stage=='picker'&&reportedStage is String?reportedStage:stage;
      final failure=pdfFailure(e,actualStage);
      final details=inspection??status;
      final extra=details==null?'':[for(final k in ['bytes','page','pages','width','height','firstPage','quality','edge'])if(details[k]!=null)'$k=${details[k]}'].join(', ');
      final diagnostic=extra.isEmpty?failure:PdfImportFailure(failure.stage,failure.code,'${failure.message}\nImport context: $extra');
      debugPrint('LunaPdf: $diagnostic');throw diagnostic;
    }finally{_busy=false;}
  }
}
