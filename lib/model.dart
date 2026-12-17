import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:crypto/crypto.dart';

typedef Json = Map<String, dynamic>;
final _random = Random.secure();
String newId() => List.generate(16, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
bool validId(String id) => RegExp(r'^[0-9a-f]{32}$').hasMatch(id);
dynamic copyJsonValue(dynamic value){if(value is Map)return <String,dynamic>{for(final e in value.entries)(e.key as String):copyJsonValue(e.value)};if(value is List)return value.map(copyJsonValue).toList();return value;}
Json copyJson(Json value) => copyJsonValue(value) as Json;
bool jsonValuesEqual(dynamic a,dynamic b){if(identical(a,b))return true;if(a is List&&b is List){if(a.length!=b.length)return false;for(var i=0;i<a.length;i++){if(!jsonValuesEqual(a[i],b[i]))return false;}return true;}if(a is Map&&b is Map){if(a.length!=b.length)return false;for(final k in a.keys){if(!b.containsKey(k)||!jsonValuesEqual(a[k],b[k]))return false;}return true;}return a==b;}
String now() => DateTime.now().toUtc().toIso8601String();
const double defaultDocumentPaperWidth=400.0;
const int defaultAccentColor=0xffdcb12c;
double letterPageHeight(double width)=>width*11/8.5;
int effectivePaperColor(Map note,Map page)=>(page['paper'] is int?page['paper']:note['paper'] is int?note['paper']:0xffffffff) as int;
String effectivePaperPattern(Map note,Map page)=>(page['pattern'] is String?page['pattern']:note['pattern'] is String?note['pattern']:'Blank') as String;
bool canUseLetterPage(Map page){
  if(page['pdfBackground']!=null)return false;
  final height=letterPageHeight((page['paperWidth'] as num? ?? defaultDocumentPaperWidth).toDouble());
  if((page['height'] as num? ?? height)<=height)return true;
  return ['ink','images','tables','audio'].every((k)=>(page[k] as List? ?? const []).isEmpty);
}
Json newPage({double? paperWidth,String paperMode='legacy'}) => {'delta': [{'insert': '\n'}], 'ink': [], 'images': [], 'tables': [], 'audio': [], 'height': paperMode=='letter'?letterPageHeight(paperWidth??defaultDocumentPaperWidth):760.0,if(paperMode!='legacy')'paperMode':paperMode,if(paperWidth!=null)'paperWidth':paperWidth};
Json newNote({required String folder, required bool handwritten, int paper = 0xffffffff, int? cover, String title = ''}) => {
  'schema': 1, 'id': newId(), 'rev': newId(), 'kind': 'note', 'title': title,
  'folder': folder, 'handwritten': handwritten, 'paper': paper, 'cover': cover??defaultAccentColor, 'coverCustom':cover!=null, 'coverStyle':'journal',
  'created': now(), 'modified': now(), 'trash': false, 'deleted': false, 'paperMode':'letter', 'pages': [newPage(paperWidth:defaultDocumentPaperWidth,paperMode:'letter')],
};
Json newChecklist(String folder) => newNote(folder:folder,handwritten:false)
  ..['paperMode']='long'
  ..['pages']=[newPage(paperWidth:defaultDocumentPaperWidth,paperMode:'long')
    ..['inlineVersion']=1
    ..['delta']=[{'insert':'\n','attributes':{'list':'unchecked'}}]];

Json newFolder(String title) => {'schema': 1, 'id': newId(), 'rev': newId(), 'kind': 'folder', 'title': title, 'modified': now(), 'deleted': false};
Json newBoard({String folder=''}) => {'schema':1,'id':newId(),'rev':newId(),'kind':'board','title':'','folder':folder,'cover':defaultAccentColor,'coverCustom':false,'coverStyle':'journal','created':now(),'modified':now(),'trash':false,'deleted':false,'cards':[]};
bool ensureDocumentPaperWidths(Json note){
  final pages=note['pages'] as List? ?? const [];
  bool valid(dynamic n)=>n is num&&n.isFinite&&n>0;
  final known=pages.whereType<Map>().map((p)=>p['paperWidth']).where(valid).firstOrNull;
  final fallback=(known as num?)?.toDouble()??defaultDocumentPaperWidth;
  var changed=false;
  for(final p in pages.whereType<Map>()){
    if(!valid(p['paperWidth'])){p['paperWidth']=fallback;changed=true;}
  }
  return changed;
}
// Only genuinely blank, untitled notes are eligible for automatic cleanup.
// A blank checklist marker, embedded object or PDF is document content.
bool isEmptyUntitledNote(Json r){
  if(r['kind']!='note'||r['deleted']==true||r['trash']==true||
      (r['title'] as String? ?? '').trim().isNotEmpty)return false;
  final pages=r['pages'] as List? ?? const [];
  return pages.isNotEmpty&&pages.every((p){
    if(p is! Map||p['pdfBackground']!=null)return false;
    if(['ink','images','tables','audio'].any((k)=>(p[k] as List? ?? []).isNotEmpty))return false;
    return (p['delta'] as List? ?? []).every((op)=>op is Map&&op['insert'] is String&&
      (op['insert'] as String).trim().isEmpty&&((op['attributes'] as Map?)?.containsKey('list')!=true));
  });
}
String titleOf(Json r) => (r['title'] as String? ?? '').trim().isEmpty ? (r['kind']=='board'?(r['boardFolder']==true?'Untitled folder':'Untitled board'):'Untitled note') : r['title'] as String;
String textOf(Json r) => ((r['pages'] as List?) ?? []).map((p) => '${((p['delta'] as List?) ?? []).map((op) => op['insert'] is String ? op['insert'] : '').join()} ${((p['tables'] as List?) ?? []).map((t)=>(t['rows'] as List).map((row)=>(row as List).join(' ')).join(' ')).join(' ')}').join('\n');
void validateRecord(Json r, String id) {
  if (!validId(id) || r['id'] != id || r['schema'] != 1 || r['rev'] is! String || !validId(r['rev'] as String) || !['note','folder','board','boardPreset','boardTemplate'].contains(r['kind']) || r['title'] is! String || r['deleted'] is! bool || r['modified'] is! String) {
    throw const FormatException('Invalid note record');
  }
  if(r['kind']=='board'&&r['deleted']!=true&&(r['cards'] is! List||r['trash'] is! bool||r['cover'] is! int))throw const FormatException('Invalid board');
  if (r['kind'] == 'note' && r['deleted'] != true) {
    final pages = r['pages'];
    if (pages is! List || pages.isEmpty || r['folder'] is! String || r['handwritten'] is! bool || r['trash'] is! bool || r['cover'] is! int || r['paper'] is! int) throw const FormatException('Invalid notebook');
    for (final p in pages) {
      if (p is! Map || p['delta'] is! List || p['ink'] is! List || p['images'] is! List || p['tables'] is! List || p['height'] is! num) throw const FormatException('Invalid page');
      final marker=p['pdfBackground'];final pdfRef=PdfSourceRef.parse(marker);if(marker is String&&marker.startsWith('@pdf:')&&pdfRef==null)throw const FormatException('Invalid PDF page reference');if(pdfRef!=null){final sources=r['pdfSources'];if(sources is! Map||!sources.containsKey(pdfRef.id))throw const FormatException('Missing PDF source');}
    }
  }
}

/// PDF source references are small page descriptors, never binary data.
/// The source is one content-addressed attachment shared by all imported pages.
class PdfSourceRef {
  const PdfSourceRef(this.id,this.page,this.edge);
  final String id;final int page,edge;
  String get encoded=>'@pdf:$id:$page:$edge';
  static PdfSourceRef? parse(dynamic value){if(value is! String||!value.startsWith('@pdf:'))return null;final p=value.split(':');if(p.length!=4||!validHash(p[1]))return null;final index=int.tryParse(p[2]),edge=int.tryParse(p[3]);if(index==null||index<0||edge==null||edge<128||edge>4096)return null;return PdfSourceRef(p[1],index,edge);}
}
// Shared slots: all binary data is content-addressed on disk and on WebDAV.
Iterable<MapEntry<Map,String>> mediaSlots(Json r) sync* {
  for(final page in (r['pages'] as List? ?? [])){if(page is! Map)continue;if(page.containsKey('pdfBackground')&&PdfSourceRef.parse(page['pdfBackground'])==null)yield MapEntry(page,'pdfBackground');for(final item in [...(page['images'] as List? ?? []),...(page['audio'] as List? ?? [])]){if(item is Map&&item.containsKey('data'))yield MapEntry(item,'data');}}
  final pdfSources=r['pdfSources'];if(pdfSources is Map){for(final key in pdfSources.keys.toList()){if(key is String)yield MapEntry(pdfSources,key);}}
  for(final card in (r['cards'] as List? ?? [])){if(card is Map&&card.containsKey('data'))yield MapEntry(card,'data');}
  final assets=r['assets'];if(assets is Map){for(final key in assets.keys.toList()){if(key is String)yield MapEntry(assets,key);}}
}
/// Local-only page files are immutable and content addressed. A revision
/// becomes visible only when its small record manifest is atomically renamed.
/// DAV records and exported backups always contain complete page data.
Json splitLocalPages(Json record,Directory directory){final pages=record['pages'];if(record['kind']!='note'||record['deleted']==true||pages is! List)return record;final refs=<Json>[];for(final page in pages){final text=jsonEncode(page);final hash=sha256.convert(utf8.encode(text)).toString();final f=File('${directory.path}/$hash.json');if(!f.existsSync()){directory.createSync(recursive:true);final tmp=File('${f.path}.${newId()}.pending');try{tmp.writeAsStringSync(text,flush:true);tmp.renameSync(f.path);}finally{if(tmp.existsSync())tmp.deleteSync();}}refs.add({'pageBlob':hash});}record['pages']=refs;record['localPageFormat']=1;return record;}
Json expandLocalPages(Json record,Directory directory){if(record['localPageFormat']!=1)return record;final pages=record['pages'];if(pages is! List)throw const FormatException('Invalid local page manifest');record['pages']=[for(final ref in pages)readLocalPage(ref,directory)];record.remove('localPageFormat');return record;}
Json readLocalPage(dynamic ref,Directory directory){if(ref is! Map||ref['pageBlob'] is! String||!validHash(ref['pageBlob'] as String))throw const FormatException('Invalid local page reference');final hash=ref['pageBlob'] as String;final bytes=File('${directory.path}/$hash.json').readAsBytesSync();if(sha256.convert(bytes).toString()!=hash)throw const FormatException('Local page checksum mismatch');return Map<String,dynamic>.from(jsonDecode(utf8.decode(bytes)) as Map);}
bool validHash(String hash)=>RegExp(r'^[0-9a-f]{64}$').hasMatch(hash);

/// Prepare one note revision in a worker isolate. Existing attachment hashes
/// are reused; staging files cannot replace the current durable revision.
Json prepareEditorRecord(Json args){
  final record=args['record'] as Json;final blobs=Directory(args['blobs'] as String);final target=File(args['target'] as String);final hints=args['hints'] as List;final hashes=<String>[];var i=0;
  try{for(final slot in mediaSlots(record)){final value=slot.key[slot.value];if(value is! String)continue;var hash=hints[i++] as String?;File? blob;if(hash!=null&&validHash(hash))blob=File('${blobs.path}/$hash');if(blob==null||!blob.existsSync()){final bytes=base64Decode(value);hash=sha256.convert(bytes).toString();blob=File('${blobs.path}/$hash');if(!blob.existsSync()){blobs.createSync(recursive:true);final tmp=File('${blob.path}.${record['rev']}.pending');try{tmp.writeAsBytesSync(bytes,flush:true);tmp.renameSync(blob.path);}finally{if(tmp.existsSync())tmp.deleteSync();}}}hashes.add(hash!);slot.key[slot.value]={'blob':hash};}
    target.parent.createSync(recursive:true);splitLocalPages(record,Directory(args['pages'] as String));target.writeAsStringSync(jsonEncode(record),flush:true);return {'hashes':hashes};
  }catch(_){if(target.existsSync())target.deleteSync();rethrow;}
}
/// Run full comparison, validation and the durable staging preparation off
/// the UI isolate. Preserve the hydrated snapshot for the live library.
bool sameDocumentContent(Json a,Json b){
  Json content(Json r)=>{...r}..remove('rev')..remove('modified')..remove('lastPage')..remove('continuous');
  return jsonValuesEqual(content(a),content(b));
}
Json? prepareEditorSnapshot(Json args){
  final c=args['record'] as Json, previous=args['previous'] as Json?;
  if(previous!=null&&args['force']!=true&&sameDocumentContent(c,previous))return null;
  c['rev']=args['rev'];c['modified']=args['modified'];validateRecord(c,c['id'] as String);
  final result=prepareEditorRecord({...args,'record':copyJson(c)});
  return {'record':c,'hashes':result['hashes']};
}
class PreparedEditorSave {
  PreparedEditorSave(this.record,this.expected,this.staging,this.hashes);final Json record;final String? expected;final File staging;final List<String> hashes;
  void discard(){if(staging.existsSync())staging.deleteSync();}
}
class StorageMetrics{static int saves=0,totalUs=0,maxUs=0;static void record(Duration d){saves++;totalUs+=d.inMicroseconds;maxUs=max(maxUs,d.inMicroseconds);}static String get report=>'Editor save operations: $saves\nMean save wall time: ${saves==0?'unavailable':'${(totalUs/saves/1000).toStringAsFixed(2)} ms'}\nLongest save wall time: ${saves==0?'unavailable':'${(maxUs/1000).toStringAsFixed(2)} ms'}';}
class Vault extends ChangeNotifier {
  Vault(this.file);
  final File file;
  final Map<String, Json> records = {};final Map<String,String> unreadableRecords={};
  final Map<String, String> base = {};
  // Initial durable revision is the recovery marker. Never store draft flags
  // in portable records. A different durable revision proves promotion.
  final _draftRevisions=<String,String>{};
  final _listStarters=<String>{};
  final _draftTouched=<String>{};
  bool isDraft(String id)=>_draftRevisions.containsKey(id);
  bool syncEligible(String id){if(isDraft(id))return false;final parent=records[id]?['parentBoard'];if(parent is! String)return true;final seen=<String>{id};String? current=parent;while(current!=null&&seen.add(current)){if(isDraft(current))return false;final ancestor=records[current]?['parentBoard'];current=ancestor is String?ancestor:null;}return true;}
  void beginDraft(Json record,{bool listStarter=false}){
    final c=copyJson(record),id=c['id'] as String;
    if(records.containsKey(id)||base.containsKey(id)||tags.containsKey(id)||unreadableRecords.containsKey(id)||!['note','board'].contains(c['kind']))throw StateError('Cannot start draft for existing record');
    validateRecord(c,id);if(listStarter&&c['kind']=='note'&&c['paperMode']=='long'&&jsonValuesEqual(c['pages'],newChecklist('')['pages'])&&c['title']=='')_listStarters.add(id);records[id]=c;_draftRevisions[id]=c['rev'] as String;
    _persist();
  }
  void observeDraftEdit(Json candidate){
    final id=candidate['id'] as String;
    final previous=records[id];
    if(!isDraft(id)||_draftTouched.contains(id)||previous==null||sameDocumentContent(candidate,previous))return;
    protectDraft(id);
  }
  void protectDraft(String id){
    if(!isDraft(id)||!_draftTouched.add(id))return;
    // One small index write on first edit protects a draft even if the user
    // undoes it or the subsequent autosave fails. Do not hide disk errors by
    // removing the draft; retain the in-memory protection on failure.
    try{_writeLibraryIndex();}on FileSystemException{/* save path will retry */}
  }
  void _promoteSavedDraft(String id){
    if(!isDraft(id)||records[id]?['rev']==_draftRevisions[id])return;
    _draftRevisions.remove(id);_draftTouched.remove(id);
    // The durable record revision already proves promotion after a crash.
    // The next ordinary index write drops the obsolete ledger entry.
  }
  void _restoreDraftLedger(Map data){
    final saved=data['draftRevisions'];final touched=data['draftTouched'];
    if(saved is Map){for(final e in saved.entries){final id=e.key,rev=e.value;
      if(id is String&&rev is String&&validId(id)&&validId(rev)&&records[id]?['rev']==rev&&!base.containsKey(id)&&!tags.containsKey(id)&&!unreadableRecords.containsKey(id))_draftRevisions[id]=rev;
    }}
    if(data['listStarters'] is List)_listStarters.addAll((data['listStarters'] as List).whereType<String>().where(isDraft));
    if(touched is List)_draftTouched.addAll(touched.whereType<String>().where(isDraft));
  }
  bool finalizeDraft(String id){
    if(!isDraft(id)||_draftTouched.contains(id)||activeId==id||base.containsKey(id)||tags.containsKey(id)||unreadableRecords.containsKey(id))return false;
    final r=records[id];if(r==null||r['rev']!=_draftRevisions[id])return false;
    // Preserve any draft with a relationship or unexpected content. No shared
    // content-addressed blob/page sweep on close; storage maintenance owns it.
    if(r['kind']=='note'&&((!isEmptyUntitledNote(r)&&!(_listStarters.contains(id)&&r['title']==''&&r['paperMode']=='long'&&jsonValuesEqual(r['pages'],newChecklist('')['pages'])))||(r['pages'] as List).length!=1))return false;
    if(r['kind']=='board'&&((r['cards'] as List).isNotEmpty||(r['title'] as String).isNotEmpty||r['boardFolder']==true))return false;
    if(mediaSlots(r).isNotEmpty||records.values.any((p)=>p['id']!=id&&(p['parentBoard']==id||(p['cards'] as List? ?? const []).any((c)=>c is Map&&c['target']==id))))return false;
    final rev=_draftRevisions.remove(id)!;records.remove(id);
    final oldOpened=opened.remove(id),oldPage=lastPages.remove(id),oldZoom=zooms.remove(id);
    final oldPrefs=<String,dynamic>{};
    for(final key in ['open-count-$id','pin-$id','continuous-$id','boardView-$id']){if(preferences.containsKey(key))oldPrefs[key]=preferences.remove(key);}
    final wasSplit=splitNotes.remove(id);
    try{_persist();return true;}catch(_){
      records[id]=r;_draftRevisions[id]=rev;if(oldOpened!=null)opened[id]=oldOpened;if(oldPage!=null)lastPages[id]=oldPage;if(oldZoom!=null)zooms[id]=oldZoom;preferences.addAll(oldPrefs);if(wasSplit)splitNotes.add(id);
      // If the index write succeeded but file removal failed, restore the
      // original manifest/index as far as possible; never synthesize deletion.
      try{_persist();}catch(_){}rethrow;
    }
  }

  String account = '';
  String? activeId;bool inkInProgress=false;DateTime lastEdit=DateTime.now();
  bool dark = false;
  int accent=defaultAccentColor; double blur=18, opacity=.55; bool autoSync=true, afterEdit=true; int interval=60;
  final Map<String,String> tags={};
  final Map<String,String> opened={};
  final Map<String,int> lastPages={}; final Map<String,double> zooms={}; final Map<String,dynamic> preferences={};
  Timer? _viewTimer;int libraryEpoch=0;
  bool _disposed=false;
  void rememberView(String id,int page,double zoom,{bool immediate=false}){if(_disposed)return;lastPages[id]=page;zooms[id]=zoom;_viewTimer?.cancel();if(immediate){_persist();return;}_viewTimer=Timer(const Duration(milliseconds:600),flushViewWhenIdle);}
  void flushViewWhenIdle(){_viewTimer=null;if(_disposed)return;if(inkInProgress){_viewTimer=Timer(const Duration(milliseconds:600),flushViewWhenIdle);return;} _persist();}
  void setPreference(String key,dynamic value){if(jsonValuesEqual(preferences[key],value))return;preferences[key]=value;if(!key.startsWith('boardView-')&&!key.startsWith('continuous-')&&key!='desktopLayout')libraryEpoch++;_persist();}
  // Transport hints do not affect UI sorting and can safely be lost on process death.
  void setInternalPreference(String key,dynamic value){preferences[key]=value;}
  int openCount(Json r)=>(preferences['open-count-${r['id']}'] as num? ?? 0).toInt();
  void markOpened(String id){opened[id]=now();final key='open-count-$id';preferences[key]=(preferences[key] as num? ?? 0).toInt()+1;libraryEpoch++;_persist();}
  String openedOrder(Json r)=>opened[r['id']]??(r['created'] as String?)??(r['modified'] as String);
  final Map<String,String> written={};
  Directory get recordDir=>Directory('${file.path}.records');
  Directory get blobDir=>Directory('${file.path}.blobs');
  Directory get pageDir=>Directory('${file.path}.pages');final Set<String> splitNotes={};
  File blobFile(String hash){if(!validHash(hash))throw const FormatException('Invalid attachment ID');return File('${blobDir.path}/$hash');}
  // Identity keys retain the existing immutable Base64 strings, not copies.
  // Bounded cache avoids decoding every unchanged PDF page on each ink save.
  final _blobHashes=Map<String,String>.identity();
  String ensureLocalBlob(String data){var hash=_blobHashes.remove(data);if(hash!=null&&blobFile(hash).existsSync()){_blobHashes[data]=hash;return hash;}final bytes=base64Decode(data);hash=sha256.convert(bytes).toString();final f=blobFile(hash);if(!f.existsSync()){f.parent.createSync(recursive:true);final tmp=File('${f.path}.tmp');tmp.writeAsBytesSync(bytes,flush:true);tmp.renameSync(f.path);}_blobHashes[data]=hash;while(_blobHashes.length>256){_blobHashes.remove(_blobHashes.keys.first);}return hash;}
  Json diskRecord(Json value){final r=copyJson(value);for(final e in mediaSlots(r)){final data=e.key[e.value];if(data is String)e.key[e.value]={'blob':ensureLocalBlob(data)};}return r;}
  final _hydratedBlobs=<String,String>{};int _hydratedBytes=0;
  Json hydrateDisk(Json r){for(final e in mediaSlots(r)){final data=e.key[e.value];if(data is Map&&data['blob'] is String){final hash=data['blob'] as String;var encoded=_hydratedBlobs.remove(hash);if(encoded!=null){_hydratedBlobs[hash]=encoded;}else{final f=blobFile(hash);final bytes=f.readAsBytesSync();if(sha256.convert(bytes).toString()!=hash)throw const FormatException('Local attachment checksum mismatch');encoded=base64Encode(bytes);if(encoded.length<=16*1024*1024){_hydratedBlobs[hash]=encoded;_hydratedBytes+=encoded.length;while(_hydratedBytes>16*1024*1024){_hydratedBytes-=_hydratedBlobs.remove(_hydratedBlobs.keys.first)!.length;}}}e.key[e.value]=encoded;_blobHashes[encoded]=hash;while(_blobHashes.length>256){_blobHashes.remove(_blobHashes.keys.first);}}}return r;}
  void clearHydrationCache(){_hydratedBlobs.clear();_hydratedBytes=0;_blobHashes.clear();}
  /// Read and validate disk records on a worker, with no concurrent writes at
  /// startup. The cloud schema is unchanged; both local manifest versions are supported.
  Future<void> loadAsync()async{final snapshot=await compute(readVaultSnapshot,file.path);records.addAll((snapshot['records'] as Map).cast<String,Json>());unreadableRecords.addAll((snapshot['unreadable'] as Map).cast<String,String>());written.addAll((snapshot['written'] as Map).cast<String,String>());splitNotes.addAll((snapshot['splitNotes'] as List).cast<String>());base.addAll((snapshot['base'] as Map).cast<String,String>());tags.addAll((snapshot['tags'] as Map).cast<String,String>());opened.addAll((snapshot['opened'] as Map).cast<String,String>());lastPages.addAll((snapshot['lastPages'] as Map).cast<String,int>());zooms.addAll((snapshot['zooms'] as Map).cast<String,double>());preferences.addAll((snapshot['preferences'] as Map).cast<String,dynamic>());account=snapshot['account'] as String;dark=snapshot['dark'] as bool;accent=snapshot['accent'] as int;blur=snapshot['blur'] as double;opacity=snapshot['opacity'] as double;autoSync=snapshot['autoSync'] as bool;afterEdit=snapshot['afterEdit'] as bool;interval=snapshot['interval'] as int;_restoreDraftLedger(snapshot);
    final hints=snapshot['hints'] as List;for(final pair in hints){_blobHashes[pair[0] as String]=pair[1] as String;}}

  int get storageBytes{var total=0;for(final dir in [recordDir,blobDir,pageDir]){if(dir.existsSync()){for(final f in dir.listSync()){if(f is File)total+=f.lengthSync();}}}return total;}
  // Backup files include all content but no login credentials, account binding or cached cloud revision.
  String exportBackup(){if(unreadableRecords.isNotEmpty)throw StateError('Resolve unreadable records before exporting a complete backup');return jsonEncode({'version':1,'records':records.values.where((r)=>r['deleted']!=true&&(!isDraft(r['id'] as String)||_draftTouched.contains(r['id']))).toList()});}
  int importBackup(String data){final parsed=jsonDecode(data) as Map;if(parsed['version']!=1||parsed['records'] is! List)throw const FormatException('Unsupported backup');final incoming=<Json>[];for(final value in parsed['records'] as List){final r=Map<String,dynamic>.from(value as Map);validateRecord(r,r['id'] as String);if(r['deleted']!=true)incoming.add(r);}final ids={for(final r in incoming)r['id'] as String:newId()};for(final r in incoming){r['id']=ids[r['id']];if(r['folder'] is String)r['folder']=ids[r['folder']]??'';if(r['parentBoard'] is String)r['parentBoard']=ids[r['parentBoard']];for(final c in (r['cards'] as List? ?? [])){if(c['target'] is String)c['target']=ids[c['target']];}save(r);}return incoming.length;}
  int cleanupLocalBlobs(){if(unreadableRecords.isNotEmpty||activeId!=null)return 0;final referenced=<String>{};for(final r in records.values){for(final e in mediaSlots(r)){final v=e.key[e.value];if(v is String)referenced.add(sha256.convert(base64Decode(v)).toString());else if(v is Map&&v['blob'] is String)referenced.add(v['blob'] as String);}}var removed=0;if(blobDir.existsSync()){for(final f in blobDir.listSync()){if(f is File){final name=f.uri.pathSegments.last;if(validHash(name)&&!referenced.contains(name)){f.deleteSync();removed++;}}}}return removed;}

  int cleanupLocalPages(){if(unreadableRecords.isNotEmpty||activeId!=null||!pageDir.existsSync())return 0;final used=<String>{};try{for(final id in records.keys){final r=jsonDecode(File('${recordDir.path}/$id.json').readAsStringSync()) as Map;if(r['localPageFormat']!=1)continue;for(final ref in r['pages'] as List){final hash=ref['pageBlob'];if(hash is! String||!validHash(hash))return 0;used.add(hash);}}}catch(_){return 0;}var removed=0;for(final f in pageDir.listSync()){if(f is! File)continue;final name=f.uri.pathSegments.last;if(name.endsWith('.json')&&validHash(name.substring(0,name.length-5))&&!used.contains(name.substring(0,name.length-5))){f.deleteSync();removed++;}}return removed;}
  void atomic(File target,String value){target.parent.createSync(recursive:true);final tmp=File('${target.path}.tmp');try{tmp.writeAsStringSync(value,flush:true);tmp.renameSync(target.path);}finally{if(tmp.existsSync()){try{tmp.deleteSync();}on FileSystemException{/* preserve original failure */}}}}
  void previewAppearance({double? sigma,double? alpha}){blur=sigma??blur;opacity=alpha??opacity;if(!_disposed)notifyListeners();}
  void updateAppearance({int? color,double? sigma,double? alpha}){accent=color??accent;blur=sigma??blur;opacity=alpha??opacity;_persist();}
  void updateSync({bool? automatic,bool? editing,int? seconds}){autoSync=automatic??autoSync;afterEdit=editing??afterEdit;interval=seconds??interval;_persist();}
  void cacheTag(String id,String? tag){if(tag==null){tags.remove(id);}else{tags[id]=tag;}_persist();}
  void removeEmpty(String id){finalizeDraft(id);}
  void load() {
    for(final dir in [recordDir,blobDir,pageDir]){if(dir.existsSync()){for(final f in dir.listSync()){if(f is File&&f.path.endsWith('.pending')){try{f.deleteSync();}catch(_){}}}}}
    if (!file.existsSync()) return;
    final data = jsonDecode(file.readAsStringSync()) as Map;
    final old=data['records'];
    if(old is Map){
      for(final entry in old.entries){final id=entry.key as String;final r=Map<String,dynamic>.from(entry.value as Map);validateRecord(r,id);records[id]=r;}
    }else{
      for(final id in (data['ids'] as List? ?? []).cast<String>()){if(!validId(id))throw const FormatException('Invalid library index');try{final r=Map<String,dynamic>.from(jsonDecode(File('${recordDir.path}/$id.json').readAsStringSync()) as Map);if(r['localPageFormat']==1){splitNotes.add(id);expandLocalPages(r,pageDir);}validateRecord(r,id);records[id]=hydrateDisk(r);written[id]=r['rev'] as String;}catch(_){unreadableRecords[id]='Record or attachment could not be read; original files retained.';}}
    }
    base.addAll(Map<String,String>.from(data['base'] as Map? ?? {}));
    tags.addAll(Map<String,String>.from(data['tags'] as Map? ?? {}));
    opened.addAll(Map<String,String>.from(data['opened'] as Map? ?? {}));
    lastPages.addAll(Map<String,int>.from(data['lastPages'] as Map? ?? {}));zooms.addAll((data['zooms'] as Map? ?? {}).map((k,v)=>MapEntry(k as String,(v as num).toDouble())));preferences.addAll(Map<String,dynamic>.from(data['preferences'] as Map? ?? {}));
    account=data['account'] as String? ?? '';dark=data['dark']==true;
    accent=data['accent'] as int? ?? accent;blur=(data['blur'] as num? ?? blur).toDouble();opacity=(data['opacity'] as num? ?? opacity).toDouble();autoSync=data['autoSync']!=false;afterEdit=data['afterEdit']!=false;interval=data['interval'] as int? ?? 60;_restoreDraftLedger(data);
    if(old is Map){final backup=File('${file.path}.pre-1.0.2');if(!backup.existsSync())atomic(backup,file.readAsStringSync());_persist();}
  }
  bool _notifyQueued=false;
  void _writeLibraryIndex(){atomic(file,jsonEncode({'ids':{...records.keys,...unreadableRecords.keys}.toList(),'listStarters':_listStarters.where(isDraft).toList(),'draftRevisions':_draftRevisions,'draftTouched':_draftTouched.toList(),'base':base,'tags':tags,'opened':opened,'lastPages':lastPages,'zooms':zooms,'preferences':preferences,'account':account,'dark':dark,'accent':accent,'blur':blur,'opacity':opacity,'autoSync':autoSync,'afterEdit':afterEdit,'interval':interval}));}
  void _queueLibraryNotification(){
    if(_disposed||_notifyQueued)return;
    _notifyQueued=true;
    scheduleMicrotask((){
      _notifyQueued=false;
      if(!_disposed)notifyListeners();
    });
  }
  @override
  void dispose(){
    _disposed=true;
    _viewTimer?.cancel();
    _viewTimer=null;
    super.dispose();
  }
  void _persist(){
    _viewTimer?.cancel();_viewTimer=null;
    if(records.entries.any((e)=>written[e.key]!=e.value['rev'])||written.keys.any((id)=>!records.containsKey(id)))libraryEpoch++;
    for(final e in records.entries){if(written[e.key]==e.value['rev'])continue;final disk=diskRecord(e.value);if(splitNotes.contains(e.key)||(disk['kind']=='note'&&(disk['pages'] as List? ?? []).length>1)){splitLocalPages(disk,pageDir);if(disk['localPageFormat']==1)splitNotes.add(e.key);}atomic(File('${recordDir.path}/${e.key}.json'),jsonEncode(disk));written[e.key]=e.value['rev'] as String;}
    _writeLibraryIndex();
    for(final id in written.keys.where((id)=>!records.containsKey(id)).toList()){final f=File('${recordDir.path}/$id.json');if(f.existsSync())f.deleteSync();written.remove(id);}
    _queueLibraryNotification();
  }
  void setDark(bool value) { dark = value; _persist(); }
  void bind(String key) {
    if (account.isNotEmpty && account != key) throw StateError('This local library is bound to another cloud account. Reconnect the original account.');
    account = key; _persist();
  }
  void save(Json r) {
    if(unreadableRecords.containsKey(r['id']))throw StateError('Unreadable record is protected');final c = copyJson(r); final previous=records[c['id']];
    final id=c['id'] as String;observeDraftEdit(c);if(previous!=null&&sameDocumentContent(c,previous)&&!_draftTouched.contains(id))return;
    lastEdit=DateTime.now();c['rev'] = newId(); c['modified'] = now();
    validateRecord(c, c['id'] as String); records[id] = c; _persist();_promoteSavedDraft(id);
  }
  Future<PreparedEditorSave?> prepareSave(Json r)async{
    final id=r['id'] as String;if(unreadableRecords.containsKey(id))throw StateError('Unreadable record is protected');final previous=records[id];observeDraftEdit(r);final expected=previous?['rev'] as String?;final rev=newId();
    final staging=File('${recordDir.path}/$id.$rev.pending');final hints=[for(final slot in mediaSlots(r))if(slot.key[slot.value] is String)_blobHashes[slot.key[slot.value]]];
    final result=await compute(prepareEditorSnapshot,{'record':r,'previous':previous,'force':_draftTouched.contains(id),'rev':rev,'modified':now(),'blobs':blobDir.path,'pages':pageDir.path,'target':staging.path,'hints':hints});
    if(result==null)return null;
    return PreparedEditorSave(result['record'] as Json,expected,staging,(result['hashes'] as List).cast<String>());
  }
  bool commitPrepared(PreparedEditorSave prepared,{bool protectIndex=false}){final c=prepared.record,id=c['id'] as String;if(unreadableRecords.containsKey(id)||records[id]?['rev']!=prepared.expected)return false;
    final target=File('${recordDir.path}/$id.json');
    if(protectIndex){
      // PDF imports publish the record and library index as one visible step.
      // Keep the prior small manifest until the index is committed. Page/blob
      // files are immutable; failed preparation never overwrites old assets.
      final previous=records[id];final backup=File('${target.path}.${newId()}.pdf-rollback');
      var moved=false,keepBackup=false;
      try{
        if(target.existsSync())target.copySync(backup.path);
        prepared.staging.renameSync(target.path);moved=true;records[id]=c;
        _writeLibraryIndex();
      }catch(_){
        if(previous==null){records.remove(id);}else{records[id]=previous;}
        if(moved){try{if(backup.existsSync()){backup.renameSync(target.path);}else if(target.existsSync()){target.deleteSync();}}catch(_){keepBackup=true;throw StateError('PDF manifest rollback failed; original manifest backup retained');}}
        rethrow;
      }finally{if(!keepBackup&&backup.existsSync()){try{backup.deleteSync();}on FileSystemException{/* committed manifest remains valid */}}}
    }else{prepared.staging.renameSync(target.path);}
    var i=0;for(final slot in mediaSlots(c)){final value=slot.key[slot.value];if(value is String)_blobHashes[value]=prepared.hashes[i++];}while(_blobHashes.length>256){_blobHashes.remove(_blobHashes.keys.first);}
    records[id]=c;libraryEpoch++;if(c['kind']=='note'&&c['deleted']!=true)splitNotes.add(id);written[id]=c['rev'] as String;lastEdit=DateTime.now();
    if(protectIndex){_viewTimer?.cancel();_viewTimer=null;_queueLibraryNotification();}else{_persist();}_promoteSavedDraft(id);return true;
  }
  void acceptRemote(String id, Json? r, {String? etag}) {if(unreadableRecords.containsKey(id))throw StateError('Unreadable record is protected');libraryEpoch++;
    if (r == null) { records.remove(id); base.remove(id); tags.remove(id); }
    else { validateRecord(r,id); records[id] = copyJson(r); base[id] = r['rev'] as String; if(etag!=null)tags[id]=etag;else tags.remove(id); }
    _persist();
  }
  void markUploaded(String id, String rev, {String? etag}) { base[id] = rev; if(etag!=null)tags[id]=etag;else tags.remove(id); _persist(); }
  // A board subtree is trashed as one logical operation. Keep the link and
  // edge metadata in the parent until permanent deletion so restore is lossless.
  Set<String> boardTree(String id){final ids={id};bool more=true;while(more){more=false;for(final r in records.values){if(r['kind']=='board'&&r['deleted']!=true&&ids.contains(r['parentBoard'])&&ids.add(r['id'] as String))more=true;}}return ids;}
  void trash(String id, bool value) {
    final root=records[id];if(root==null||root['deleted']==true)return;
    if(root['kind']!='board'){save({...root,'trash':value});return;}
    if(!value){final seen=<String>{id};var parent=root['parentBoard'];while(parent is String&&seen.add(parent)){final p=records[parent];if(p==null||p['deleted']==true){save({...records[id]!,'parentBoard':null});break;}if(p['trash']==true){save({...p,'trash':false});}parent=p['parentBoard'];}}
    final ids=boardTree(id);for(final item in ids){final r=records[item]!;if(value){if(r['trash']!=true){final parent=records[r['parentBoard']];final links=(parent?['cards'] as List? ?? []).where((c)=>c['target']==item).toList();final linkIds=links.map((c)=>c['id']).toSet();final edges=(parent?['edges'] as List? ?? []).where((e)=>(e as List).any(linkIds.contains)).toList();save({...r,'trash':true,'trashRoot':id,if(links.isNotEmpty)'trashLinks':links,if(edges.isNotEmpty)'trashEdges':edges});}}else if(item==id||r['trashRoot']==id){save({...r,'trash':false,'trashRoot':null});final parent=records[records[item]?['parentBoard']];if(parent!=null&&parent['deleted']!=true){final copy=copyJson(parent);final cards=copy['cards'] as List;for(final c in (r['trashLinks'] as List? ?? [])){if(!cards.any((x)=>x['id']==c['id']))cards.add(c);}final edges=(copy['edges']??=[]) as List;for(final e in (r['trashEdges'] as List? ?? [])){if((e as List).every((x)=>cards.any((c)=>c['id']==x))&&!edges.any((x)=>jsonEncode(x)==jsonEncode(e)))edges.add(e);}save(copy);}}}
  }
  void moveBoard(String id,String? parent){final r=records[id];if(r==null||r['kind']!='board'||r['deleted']==true||r['parentBoard']==parent)return;if(parent!=null&&boardTree(id).contains(parent))throw StateError('Cannot move into a descendant');final old=records[r['parentBoard']];if(old!=null&&old['deleted']!=true){final copy=copyJson(old);final cards=copy['cards'] as List;final removed=cards.where((c)=>c['target']==id).map((c)=>c['id']).toSet();if(removed.isNotEmpty){cards.removeWhere((c)=>removed.contains(c['id']));(copy['edges'] as List?)?.removeWhere((e)=>(e as List).any(removed.contains));save(copy);}}save({...r,'parentBoard':parent});}
  void duplicateRecord(String id){final original=records[id]!;final tree=original['kind']=='board'?boardTree(id).where((x)=>records[x]?['trash']!=true).toSet():{id};final mapping={for(final item in tree)item:newId()};for(final item in tree){final r=copyJson(records[item]!);r['id']=mapping[item];if(item==id){r['title']='${titleOf(original)} copy';}else{r['parentBoard']=mapping[r['parentBoard']];}r['created']=now();r['trash']=false;r.remove('trashRoot');r.remove('trashLinks');r.remove('trashEdges');final cards=r['cards'] as List?;if(cards!=null){final removed=cards.where((c)=>c['target']!=null&&records[c['target']]?['trash']==true).map((c)=>c['id']).toSet();cards.removeWhere((c)=>removed.contains(c['id']));(r['edges'] as List?)?.removeWhere((e)=>(e as List).any(removed.contains));for(final c in cards){if(mapping.containsKey(c['target']))c['target']=mapping[c['target']];}}save(r);}}

  void erase(String id) {final r=records[id];if(r==null||r['deleted']==true)return;if(r['kind']=='board'){for(final child in boardTree(id).where((x)=>x!=id).toList().reversed){_eraseOne(child);}}_eraseOne(id);}
  void _eraseOne(String id){final r=records[id]!;
    if(r['kind']=='board'){for(final p in records.values.toList()){if(p['kind']!='board'||p['deleted']==true||p['id']==id)continue;final copy=copyJson(p);final cards=copy['cards'] as List;final removed=cards.where((c)=>c['target']==id).map((c)=>c['id']).toSet();if(removed.isEmpty)continue;cards.removeWhere((c)=>removed.contains(c['id']));(copy['edges'] as List?)?.removeWhere((e)=>(e as List).any(removed.contains));save(copy);}}
    save({'schema':1,'id':id,'rev':newId(),'kind':r['kind'],'title':r['title'],'modified':now(),'deleted':true});
  }
  bool dirty(String id) => syncEligible(id)&&records[id]?['rev'] != base[id];
}

Json readVaultSnapshot(String path){final v=Vault(File(path));v.load();return {'records':v.records,'unreadable':v.unreadableRecords,'written':v.written,'splitNotes':v.splitNotes.toList(),'listStarters':v._listStarters.toList(),'draftRevisions':v._draftRevisions,'draftTouched':v._draftTouched.toList(),'base':v.base,'tags':v.tags,'opened':v.opened,'lastPages':v.lastPages,'zooms':v.zooms,'preferences':v.preferences,'account':v.account,'dark':v.dark,'accent':v.accent,'blur':v.blur,'opacity':v.opacity,'autoSync':v.autoSync,'afterEdit':v.afterEdit,'interval':v.interval,'hints':[for(final entry in v._blobHashes.entries)[entry.key,entry.value]]};}

enum SyncAction { none, upload, download, conflict }
SyncAction decide(String? local, String? remote, String? base) {
  if (local == remote) return SyncAction.none;
  // Absence is not a deletion intent. Explicit deletion is a record with
  // deleted=true and its own revision. Recover a missing local record from DAV.
  if (local == null) return SyncAction.download;
  // A physically missing previously synced file is ambiguous (e.g. deleted cloud folder).
  if (remote == null && base != null) return SyncAction.conflict;
  if (local == base) return SyncAction.download;
  if (remote == base) return SyncAction.upload;
  return SyncAction.conflict;
}
