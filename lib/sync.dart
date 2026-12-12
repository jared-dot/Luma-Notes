import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';
import 'package:crypto/crypto.dart';
import 'model.dart';

class CloudConfig {
  CloudConfig(String server, String user, String password, {String? userId})
      : server = normalizeServer(server), user = user.trim(), password = password.trim(), userId = userId ?? user.trim() {
    final uri = Uri.parse(this.server);
    if (uri.scheme != 'https' || uri.host.isEmpty || uri.hasQuery || uri.hasFragment || uri.userInfo.isNotEmpty || this.user.isEmpty || this.password.isEmpty || this.userId.isEmpty) {
      throw const FormatException('Use an HTTPS Nextcloud server URL, username and app password.');
    }
  }
  final String server, user, password, userId;
  String get account => '$server|$userId';
  Uri get files => Uri.parse('$server/remote.php/dav/files/${Uri.encodeComponent(userId)}/');
  Uri get root => files.resolve('LunaNotes-v1/');
  Json toJson() => {'server':server,'user':user,'password':password,'userId':userId};
  static CloudConfig fromJson(Json j) => CloudConfig(j['server'] as String,j['user'] as String,j['password'] as String,userId:j['userId'] as String?);
  static String normalizeServer(String value) {
    var v=value.trim();
    if (!v.contains('://')) v='https://$v';
    final u=Uri.parse(v);
    if(u.scheme!='https'||u.host.isEmpty||u.hasQuery||u.hasFragment||u.userInfo.isNotEmpty) throw const FormatException('Enter an HTTPS Nextcloud base URL.');
    return u.toString().replaceFirst(RegExp(r'/+$'),'');
  }

}
String encodeWireRecord(Json record)=>jsonEncode(record);
Json decodeWireRecord(List<int> bytes){
  final decoded=jsonDecode(utf8.decode(bytes));
  if(decoded is! Map<String,dynamic>)throw const FormatException('Invalid note JSON object');
  return decoded;
}

class RemoteRecord {
  const RemoteRecord(this.data, this.etag);
  final Json data;
  final String etag;
}
/// A missing record is not equivalent to a live record. Never auto-resolve
/// a delete-versus-edit conflict or an unreadable/synthetic remote manifest.
bool bothDeleted(Map? local,Map? remote)=>(local==null||local['deleted']==true)&&(remote==null||remote['deleted']==true);
class Conflict {
  const Conflict(this.id,this.local,this.remote,{this.corruptRemoteTag});
  final String id;
  final Json? local;
  final RemoteRecord? remote;
  final String? corruptRemoteTag;
}
class CloudException implements Exception {
  CloudException(this.message); final String message;
  @override String toString() => message;
}
class RemoteRevisionChanged extends CloudException {
  RemoteRevisionChanged():super('Remote note is being edited. Waiting for a stable revision.');
}
class UnreadableRemote extends CloudException {
  UnreadableRemote(this.etag):super('Nextcloud returned incomplete or invalid note data twice. Local copy retained. If a valid local copy exists, review the conflict to replace the damaged cloud copy.');
  final String etag;
}
class Dav {
  Dav(this.config, {http.Client? client,this.vault}) : _client = client ?? http.Client(), _ownsClient=client==null;
  final Vault? vault;
  final Set<String> readyFolders={};
  final Map<String,String?> ledgerTags={};
  final Map<String,String?> rootTags={};
  final CloudConfig config;
  http.Client _client;
  final bool _ownsClient;
  void close() => _client.close();
  Future<http.Response> request(String method, Uri uri, {Map<String,String> headers = const {}, String? body, List<int>? bytes}) async {
    // Only reads and preconditioned writes can safely be replayed. A lost
    // response to a committed PUT is reconciled by the existing GET check.
    final replayable=method=='GET'||method=='PROPFIND'||(method=='PUT'&&(headers.containsKey('If-Match')||headers.containsKey('If-None-Match')));
    for(var attempt=0;;attempt++){
      final req=http.Request(method,uri)..followRedirects=false;
      req.headers.addAll({'Authorization':'Basic ${base64Encode(utf8.encode('${config.user}:${config.password}'))}','User-Agent':'LunaNotes/1.0.9',...headers});
      if(body!=null)req.body=body;
      if(bytes!=null)req.bodyBytes=bytes;
      try{return await (http.Response.fromStream(await _client.send(req).timeout(const Duration(seconds:45)))).timeout(const Duration(seconds:120));}
      catch(e){if(!isConnectionFailure(e)||!replayable||attempt>=2||!_ownsClient)rethrow;
        _client.close();_client=http.Client();await Future<void>.delayed(Duration(milliseconds:350*(1<<attempt)));}
    }
  }
  Never failure(String operation, http.Response r) {
    final detail = switch(r.statusCode) {
      401 => 'Nextcloud rejected authentication. Try browser sign-in; check reverse proxy Authorization forwarding if it persists.',
      403 => 'Access denied. Check account permissions and server policy.',
      423 => 'Nextcloud has locked this file. Local changes are retained. Automatic sync will retry when enabled; otherwise tap Sync to retry. If it persists, check the server file lock.',
      404 => 'Path not found. Check the server base URL and Nextcloud subfolder.',
      301 || 302 || 307 || 308 => 'Server redirected the request. Use its canonical HTTPS base URL.',
      _ => 'Check your Nextcloud connection and server settings.'
    };
    throw CloudException('$operation failed (HTTP ${r.statusCode}). $detail');
  }
  Future<CloudConfig> identify() async {
    final r=await request('GET',Uri.parse('${config.server}/ocs/v2.php/cloud/user?format=json'),headers:{'OCS-APIRequest':'true','Accept':'application/json'});
    if(r.statusCode!=200) failure('Verify Nextcloud account',r);
    final ocs=(jsonDecode(utf8.decode(r.bodyBytes)) as Map)['ocs'] as Map;
    final id=(ocs['data'] as Map?)?['id'];
    if(id is! String || id.isEmpty) throw CloudException('Nextcloud did not return a user ID. Check credentials and server URL.');
    return CloudConfig(config.server,config.user,config.password,userId:id);
  }
  Future<void> ensureRoot() async {
    final headers={'Depth':'0','Content-Type':'application/xml'};
    const body='<d:propfind xmlns:d="DAV:"><d:prop><d:resourcetype/></d:prop></d:propfind>';
    final probe=await request('PROPFIND',config.root,headers:headers,body:body);
    if(probe.statusCode==207) return;
    if(probe.statusCode!=404) failure('Check sync folder',probe);
    final home=await request('PROPFIND',config.files,headers:headers,body:body);
    if(home.statusCode!=207) failure('Open account files',home);
    final r=await request('MKCOL',config.files.resolve('LunaNotes-v1'));
    if(r.statusCode!=201 && r.statusCode!=405) failure('Create sync folder',r);
  }
  Future<Set<String>> list() async => (await listTags()).keys.toSet();
  Future<Map<String,String?>> listTags({String folder='',bool missingOk=false}) async {
    final response=await request('PROPFIND',config.root.resolve(folder),headers:{'Depth':'1','Content-Type':'application/xml','Cache-Control':'no-cache'},body:'<d:propfind xmlns:d="DAV:"><d:prop><d:getetag/></d:prop></d:propfind>');
    if(missingOk&&response.statusCode==404)return {};
    if(response.statusCode!=207)failure('List notes',response);
    final xml=XmlDocument.parse(response.body);final ids=<String,String?>{};
    for(final e in xml.descendants.whereType<XmlElement>().where((e)=>e.name.local=='response')){
      final href=e.childElements.where((e)=>e.name.local=='href').firstOrNull;if(href==null)continue;
      final path=Uri.parse(href.innerText).pathSegments;if(path.isEmpty)continue;final name=path.last;
      if(!name.endsWith('.json')||!validId(name.substring(0,name.length-5)))continue;
      String? tag;for(final ps in e.childElements.where((e)=>e.name.local=='propstat')){final status=ps.childElements.where((e)=>e.name.local=='status').firstOrNull;if(status==null||!RegExp(r'^HTTP/[^ ]+ 200(?: |$)').hasMatch(status.innerText.trim()))continue;tag=strongEtag(ps.descendants.whereType<XmlElement>().where((e)=>e.name.local=='getetag').firstOrNull?.innerText);if(tag!=null)break;}
      ids[name.substring(0,name.length-5)]=tag;
    }return ids;
  }
  Future<void> ensureFolder(String name) async {
    if(readyFolders.contains(name))return;
    final r=await request('MKCOL',config.root.resolve(name));
    if(![201,405].contains(r.statusCode))failure('Create $name folder',r);
    readyFolders.add(name);
  }
  Future<Map<String,String?>> discoverOne(String id) async {final tag=await fileTag(id);if(tag!=null)return {id:tag};final ledger=await fileTag(id,folder:'deletions/');if(ledger==null)return {};ledgerTags[id]=ledger;return {id:'ledger:$ledger'};}
  Future<Map<String,String?>> discover() async {
    rootTags..clear()..addAll(await listTags());
    ledgerTags..clear()..addAll(await listTags(folder:'deletions/',missingOk:true));
    return {for(final e in ledgerTags.entries)e.key:e.value==null?null:'ledger:${e.value}',...rootTags};
  }
  File? blobFile(String hash)=>vault==null?null:File('${vault!.file.path}.blobs/$hash');
  Future<void> cacheBlob(String hash,List<int> bytes) async {
    final f=blobFile(hash);if(f==null||await f.exists())return;
    await f.parent.create(recursive:true);final temp=File('${f.path}.${newId()}.pending');try{await temp.writeAsBytes(bytes,flush:true);await temp.rename(f.path);}finally{if(await temp.exists())await temp.delete();}
  }
  Future<void> putBlob(String hash,List<int> bytes) async {
    await cacheBlob(hash,bytes);
    // Cache only confirmed immutable uploads; a failed manifest write may leave a harmless blob.
    final key='uploaded-${config.account}-$hash';
    if(vault?.preferences[key]==true)return;
    await ensureFolder('attachments');final uri=config.root.resolve('attachments/$hash.bin');
    final r=await request('PUT',uri,headers:{'If-None-Match':'*','Content-Type':'application/octet-stream'},bytes:bytes);
    if(![200,201,204,412].contains(r.statusCode))failure('Upload attachment',r);
    if(r.statusCode==412){final existing=await request('GET',uri);if(existing.statusCode!=200||sha256.convert(existing.bodyBytes).toString()!=hash)throw CloudException('Existing attachment did not match its checksum.');}
    vault?.setInternalPreference(key,true);
  }
  Future<List<int>> getBlob(String hash) async {
    if(!RegExp(r'^[0-9a-f]{64}$').hasMatch(hash))throw const FormatException('Invalid attachment hash');
    final f=blobFile(hash);if(f!=null&&await f.exists()){final b=await f.readAsBytes();if(sha256.convert(b).toString()==hash)return b;await f.delete();}
    final r=await request('GET',config.root.resolve('attachments/$hash.bin'));if(r.statusCode!=200)failure('Download attachment',r);
    if(sha256.convert(r.bodyBytes).toString()!=hash)throw CloudException('Attachment checksum mismatch.');
    await cacheBlob(hash,r.bodyBytes);return r.bodyBytes;
  }
  Future<void> externalize(Json r) async {for(final e in mediaSlots(r)){final value=e.key[e.value];if(value is! String)continue;final local=vault;if(local!=null){final hash=local.ensureLocalBlob(value);if(local.preferences['uploaded-${config.account}-$hash']!=true){await putBlob(hash,await local.blobFile(hash).readAsBytes());}e.key[e.value]={'blob':hash};}else{final bytes=base64Decode(value);final hash=sha256.convert(bytes).toString();await putBlob(hash,bytes);e.key[e.value]={'blob':hash};}}}
  Future<void> hydrate(Json r) async {for(final e in mediaSlots(r)){final value=e.key[e.value];if(value is Map&&value['blob'] is String)e.key[e.value]=base64Encode(await getBlob(value['blob'] as String));}}
  Future<String> finalizeDeletion(Json record,String tag) async {
    final id=record['id'] as String;if(record['deleted']!=true)throw StateError('Not a deletion record');
    if(tag.startsWith('ledger:'))return tag;
    // The root tombstone is already conditionally committed. Persist a ledger before removing it.
    await ensureFolder('deletions');final uri=config.root.resolve('deletions/$id.json');
    final old=await fileTag(id,folder:'deletions/');
    final put=await request('PUT',uri,headers:{'Content-Type':'application/json',if(old==null)'If-None-Match':'*' else 'If-Match':old},body:jsonEncode(record));
    if(![200,201,204].contains(put.statusCode))failure('Write deletion ledger',put);
    final ledger=await fileTag(id,folder:'deletions/');if(ledger==null)throw CloudException('Deletion ledger could not be verified.');
    final verify=await request('GET',uri,headers:{'If-Match':ledger});if(verify.statusCode!=200||!jsonValuesEqual(jsonDecode(utf8.decode(verify.bodyBytes)),record))throw CloudException('Deletion ledger verification failed.');
    final del=await request('DELETE',config.root.resolve('$id.json'),headers:{'If-Match':tag});
    if(![200,204,404].contains(del.statusCode))failure('Delete remote note',del);
    if(await fileTag(id)!=null)throw CloudException('Remote note still exists; deletion will retry.');
    ledgerTags[id]=ledger;return 'ledger:$ledger';
  }

  String? uploadedTag;
  // Use the native DAV validator, not a potentially transformed HTTP GET ETag.
  // Based on the same PROPFIND-first approach used by Saber Reimagined.
  static String? strongEtag(String? value) {
    if(value==null) return null;
    final tag=value.trim();
    if(tag.isEmpty || tag.startsWith('W/') || tag.contains('\r') || tag.contains('\n')) return null;
    if(tag.startsWith('"') && tag.endsWith('"') && tag.length>2 && !tag.substring(1,tag.length-1).contains('"')) return tag;
    if(tag.contains('"') || tag.contains(' ') || tag=='*') return null;
    return '"$tag"';
  }
  Future<String?> fileTag(String id,{String folder=''}) async {
    final uri=config.root.resolve('$folder$id.json');
    final response=await request('PROPFIND',uri,headers:{'Depth':'0','Content-Type':'application/xml','Cache-Control':'no-cache'},body:'<d:propfind xmlns:d="DAV:"><d:prop><d:getetag/></d:prop></d:propfind>');
    if(response.statusCode==404) return null;
    if(response.statusCode!=207) failure('Read note revision',response);
    final xml=XmlDocument.parse(response.body);
    for(final entry in xml.descendants.whereType<XmlElement>().where((e)=>e.name.local=='response')) {
      final href=entry.childElements.where((e)=>e.name.local=='href').firstOrNull;
      if(href==null) continue;
      final segments=Uri.parse(href.innerText).pathSegments;
      if(segments.isEmpty || segments.last!='$id.json') continue;
      for(final propstat in entry.childElements.where((e)=>e.name.local=='propstat')) {
        final status=propstat.childElements.where((e)=>e.name.local=='status').firstOrNull;
        if(status==null || !RegExp(r'^HTTP/[^ ]+ 200(?: |$)').hasMatch(status.innerText.trim())) continue;
        final prop=propstat.childElements.where((e)=>e.name.local=='prop').firstOrNull;
        final tag=strongEtag(prop?.childElements.where((e)=>e.name.local=='getetag').firstOrNull?.innerText);
        if(tag!=null) return tag;
      }
    }
    throw CloudException('Nextcloud did not return a strong DAV ETag. No note was overwritten.');
  }
  Future<RemoteRecord?> get(String id,{bool hydrateAttachments=true}) async {
    for(var attempt=0;;attempt++){
      try{return await _getOnce(id,hydrateAttachments:hydrateAttachments);}
      on RemoteRevisionChanged {if(attempt>=2)rethrow;await Future<void>.delayed(Duration(milliseconds:300*(1<<attempt)));}
    }
  }
  Future<RemoteRecord?> _getOnce(String id,{required bool hydrateAttachments}) async {
    var folder='';var etag=await fileTag(id);
    if(etag==null){folder='deletions/';etag=await fileTag(id,folder:folder);}
    if(etag==null) return null;
    final expectedTag=etag;
    for(var attempt=0;attempt<2;attempt++){
      final r=await request('GET',config.root.resolve('$folder$id.json'),headers:{'If-Match':expectedTag,'Accept-Encoding':'identity','Cache-Control':'no-cache'});
      if(r.statusCode==412 || r.statusCode==404) throw RemoteRevisionChanged();
      if(r.statusCode!=200) failure('Download note',r);
      final length=int.tryParse(r.headers['content-length']??'');
      final encoding=r.headers['content-encoding'];
      if(length!=null&&(encoding==null||encoding=='identity')&&length!=r.bodyBytes.length){
        if(attempt==0)continue;
        throw CloudException('Nextcloud download was incomplete. Local copy retained; retry on a stable connection.');
      }
      Json data;
      try{
        data=await compute(decodeWireRecord,r.bodyBytes);
        validateRecord(data,id);
      } on FormatException {
        if(await fileTag(id,folder:folder)!=expectedTag)throw RemoteRevisionChanged();
        if(attempt==0)continue;
        if(folder.isNotEmpty)throw CloudException('Invalid deletion record. No local data changed.');
        throw UnreadableRemote(expectedTag);
      }
      if(await fileTag(id,folder:folder)!=expectedTag) throw RemoteRevisionChanged();
      if(hydrateAttachments&&mediaSlots(data).isNotEmpty){await hydrate(data);if(await fileTag(id,folder:folder)!=expectedTag)throw RemoteRevisionChanged();}
      return RemoteRecord(data,folder.isEmpty?expectedTag:'ledger:$expectedTag');
    }
    throw CloudException('Nextcloud download could not be verified. Local copy retained.');
  }
  Future<bool> put(Json record, RemoteRecord? expected) async {
    uploadedTag=null;
    final id=record['id'] as String;
    if(vault?.syncEligible(id)==false)throw CloudException('Local draft is not eligible for synchronization');
    final wire=await compute(copyJson,record);await externalize(wire);
    final onLedger=expected?.etag.startsWith('ledger:')??false;
    final uri=config.root.resolve('$id.json');
    final headers={'Content-Type':'application/json; charset=utf-8',if(expected==null||onLedger) 'If-None-Match':'*' else 'If-Match':expected.etag};
    final body=await compute(encodeWireRecord,wire);
    var r=await request('PUT',uri,headers:headers,body:body);
    for(var attempt=0;attempt<2&&r.statusCode==423;attempt++){
      await Future<void>.delayed(Duration(seconds:1<<attempt));
      r=await request('PUT',uri,headers:headers,body:body);
    }
    final rejected=r.statusCode==412 || r.statusCode==409;
    if(!rejected && ![200,201,204].contains(r.statusCode)) failure('Upload note',r);
    final fresh=await get(id,hydrateAttachments:false);
    if(fresh!=null && (jsonValuesEqual(fresh.data,wire)||jsonValuesEqual(fresh.data,record))){uploadedTag=fresh.etag;return true;}
    if(rejected) {
      final unchanged=fresh?.etag==expected?.etag && fresh?.data['rev']==expected?.data['rev'];
      if(unchanged) {
        final operation=expected==null?'create':'replace';
        throw CloudException('Nextcloud rejected note $operation (HTTP ${r.statusCode}); cloud revision unchanged. Local note retained.');
      }
      return false;
    }
    throw CloudException('Upload returned HTTP ${r.statusCode}, but the stored note could not be verified. Local note retained.');
  }

}

// Transport failures are not evidence of conflicting note revisions.
bool isConnectionFailure(Object e)=>e is SocketException||e is TimeoutException||e is http.ClientException;
String syncFailureMessage(Object e){final message=e.toString();if(isConnectionFailure(e)){if(message.toLowerCase().contains('failed host lookup')||message.toLowerCase().contains('no address associated'))return 'Nextcloud host unavailable (DNS). Check your network and Tailscale if required. Will retry automatically.';return 'Nextcloud connection interrupted (${e.runtimeType}). Will retry automatically.';}return message;}
class SyncEngine extends ChangeNotifier {
  SyncEngine(this.vault, {Dav Function(CloudConfig, Vault)? davFactory}) : _davFactory = davFactory;
  final Dav Function(CloudConfig, Vault)? _davFactory;
  final Vault vault;
  final _secure = const FlutterSecureStorage();
  CloudConfig? config;
  bool busy = false;
  int _resolutionWaiters=0;
  void _drainQueued(){if(busy||_resolutionWaiters>0)return;if(queued){queued=false;queuedIds.clear();unawaited(sync());}else if(queuedIds.isNotEmpty){final id=queuedIds.first;queuedIds.remove(id);unawaited(sync(onlyId:id));}}
  DateTime? connectionRetryAt; int connectionFailures=0;
  void deferConnection(){connectionFailures++;connectionRetryAt=DateTime.now().add(Duration(seconds:5*(1<<(connectionFailures>5?5:connectionFailures-1))));}
  String status = 'Local only';
  final Map<String,Conflict> conflicts = {};
  // Persist an explicit Keep Local choice for exactly the reviewed remote validator.
  final Map<String,String?> pendingLocal={};
  final List<String> history=[];
  final Map<String,String> errors={}; final Map<String,DateTime> retryAfter={}; final Map<String,int> failures={}; DateTime? lastSync; bool queued=false; final queuedIds=<String>{};
  File get conflictFile=>File('${vault.file.path}.conflicts.json');
  void persistConflicts(){try{vault.atomic(conflictFile,jsonEncode({'account':vault.account,'pendingLocal':pendingLocal,'retryAfter':retryAfter.map((k,v)=>MapEntry(k,v.toIso8601String())),'failures':failures,'errors':errors,'history':history,'conflicts':conflicts.values.map((c)=>{'id':c.id,'local':c.local,'remote':c.remote?.data,'tag':c.remote?.etag,'corruptRemoteTag':c.corruptRemoteTag}).toList()}));}catch(_){/* Revision checks recreate conflicts if cache cannot be written. */}}
  void loadConflicts(){try{if(!conflictFile.existsSync())return;final data=jsonDecode(conflictFile.readAsStringSync()) as Map;if(data['account']!=vault.account)return;pendingLocal.addAll(Map<String,String?>.from(data['pendingLocal'] as Map? ?? {}));retryAfter.addAll((data['retryAfter'] as Map? ?? {}).map((k,v)=>MapEntry(k as String,DateTime.parse(v as String))));failures.addAll(Map<String,int>.from(data['failures'] as Map? ?? {}));errors.addAll(Map<String,String>.from(data['errors'] as Map? ?? {}));history.addAll((data['history'] as List? ?? []).cast<String>());for(final c in data['conflicts'] as List){final id=c['id'] as String;if(!validId(id))continue;final local=c['local']==null?null:Map<String,dynamic>.from(c['local'] as Map);final remote=c['remote']==null?null:Map<String,dynamic>.from(c['remote'] as Map);if(local!=null)validateRecord(local,id);if(remote!=null)validateRecord(remote,id);conflicts[id]=Conflict(id,local,remote==null?null:RemoteRecord(remote,c['tag'] as String),corruptRemoteTag:c['corruptRemoteTag'] as String?);}}catch(_){conflicts.clear();}}
  Future<void> load() async {
    try { final s = await _secure.read(key:'nextcloud'); if(s != null) { config = CloudConfig.fromJson(Map<String,dynamic>.from(jsonDecode(s) as Map)); status = 'Ready to sync'; loadConflicts(); } }
    catch(e) { status = 'Could not read cloud settings'; }
  }
  Future<void> savePendingLogin(CloudConfig c)=>_secure.write(key:'nextcloud-pending',value:jsonEncode(c.toJson()));
  Future<CloudConfig?> readPendingLogin() async {final s=await _secure.read(key:'nextcloud-pending');return s==null?null:CloudConfig.fromJson(Map<String,dynamic>.from(jsonDecode(s) as Map));}
  Future<void> clearPendingLogin()=>_secure.delete(key:'nextcloud-pending');
  Future<void> connect(CloudConfig c) async {
    if(busy) throw CloudException('Sync is running. Try again shortly.');
    busy = true; notifyListeners(); final login = Dav(c);
    try {
      final verified=await login.identify();
      if(vault.account.isNotEmpty && vault.account != verified.account) throw CloudException('This library is bound to another account. Reconnect the original account.');
      final dav=Dav(verified);
      try { await dav.ensureRoot(); await dav.list(); } finally { dav.close(); }
      vault.bind(verified.account); await _secure.write(key:'nextcloud',value:jsonEncode(verified.toJson())); config=verified; status='Connected';
    } finally { login.close(); busy=false; notifyListeners(); }
  }
  Future<void> disconnect() async {
    if(busy) return;
    await _secure.delete(key:'nextcloud');await clearPendingLogin(); config=null; conflicts.clear();pendingLocal.clear(); persistConflicts(); status='Local only'; notifyListeners();
  }
  Future<void> sync({bool manual=false,String? onlyId}) async {
    final c=config;if(c==null||onlyId!=null&&!vault.syncEligible(onlyId))return;if(vault.unreadableRecords.isNotEmpty){status='Sync paused: ${vault.unreadableRecords.length} unreadable local records; original files retained';notifyListeners();return;}if(busy||_resolutionWaiters>0){if(onlyId==null)queued=true;else queuedIds.add(onlyId);return;}if(manual){retryAfter.clear();connectionRetryAt=null;}else if(connectionRetryAt?.isAfter(DateTime.now())??false){return;}
    busy=true;
    if(vault.preferences['wifiOnly']==true){try{if(await const MethodChannel('luna/network').invokeMethod<bool>('wifi')!=true){status='Waiting for Wi-Fi';busy=false;notifyListeners();return;}}catch(_){status='Wi-Fi status unavailable';busy=false;notifyListeners();return;}}
    busy=true;status='Syncing…';notifyListeners();final dav=_davFactory?.call(c,vault)??Dav(c,vault:vault);
    try{
      if(vault.account!=c.account)throw CloudException('Account mismatch. Sync stopped.');
      final tags=onlyId==null?await dav.discover():await dav.discoverOne(onlyId);final boardWorkspace=vault.records[vault.activeId]?['kind']=='board';var deferred=0;final ids=onlyId==null?{...vault.records.keys,...vault.base.keys,...vault.tags.keys,...errors.keys,...conflicts.keys,...tags.keys}.toList():[onlyId];
      ids.sort((a,b)=>(vault.dirty(b)?1:0).compareTo(vault.dirty(a)?1:0));
      for(final id in ids){
        if(!vault.syncEligible(id))continue;
        final tag=tags[id];
        final damaged=conflicts[id];
        if(!manual&&tag!=null&&damaged?.corruptRemoteTag==tag){
          final local=vault.records[id];
          if(local?['rev']!=damaged?.local?['rev']){
            conflicts[id]=Conflict(id,local==null||local['deleted']==true?null:copyJson(local),null,corruptRemoteTag:tag);
          }
          continue;
        }
        if(!manual&&damaged?.corruptRemoteTag==null&&(retryAfter[id]?.isAfter(DateTime.now())??false)){deferred++;continue;}
        if(tag!=null&&tag==vault.tags[id]&&!vault.dirty(id)&&vault.records[id]!=null&&!conflicts.containsKey(id)&&(vault.records[id]?['deleted']!=true||tag.startsWith('ledger:'))){errors.remove(id);retryAfter.remove(id);failures.remove(id);continue;}
        try{
          final localBefore=vault.records[id];final cachedBase=vault.base[id];
          final remote=tag!=null&&tag==vault.tags[id]&&cachedBase!=null&&localBefore!=null&&vault.dirty(id)&&localBefore['deleted']!=true&&!conflicts.containsKey(id)?RemoteRecord({'rev':cachedBase},tag):tags.containsKey(id)||cachedBase!=null||vault.tags.containsKey(id)||errors.containsKey(id)||conflicts.containsKey(id)?await dav.get(id):null;
          if(!vault.syncEligible(id))continue;final local=vault.records[id];final l=local?['rev'] as String?;final r=remote?.data['rev'] as String?;
          // Deletion is a state, not a distinct edit for every tombstone revision.
          // Only reconcile when neither side contains a live document.
          if(vault.activeId!=id&&bothDeleted(local,remote?.data)){
            if(remote!=null&&remote.data['deleted']==true){
              final etag=await dav.finalizeDeletion(remote.data,remote.etag);
              if(vault.records[id]?['rev']!=l){deferred++;continue;}
              vault.acceptRemote(id,remote.data,etag:etag);
            }else if(local?['deleted']==true&&remote==null){
              final snapshot=copyJson(local!);
              if(!await dav.put(snapshot,null))throw RemoteRevisionChanged();
              final etag=dav.uploadedTag;if(etag==null)throw RemoteRevisionChanged();
              final ledger=await dav.finalizeDeletion(snapshot,etag);
              vault.markUploaded(id,l!,etag:ledger);
            }else{vault.acceptRemote(id,null);}
            conflicts.remove(id);pendingLocal.remove(id);errors.remove(id);retryAfter.remove(id);failures.remove(id);continue;
          }
          switch(decide(l,r,vault.base[id])){
            case SyncAction.none: if(l!=null){var etag=remote?.etag;if(local?['deleted']==true&&etag!=null)etag=await dav.finalizeDeletion(local!,etag);vault.markUploaded(id,l,etag:etag);}else if(vault.base.containsKey(id)||vault.tags.containsKey(id)){vault.acceptRemote(id,null);}conflicts.remove(id);break;
            case SyncAction.download: if(boardWorkspace&&['board','boardTemplate','boardPreset'].contains(remote?.data['kind'])){deferred++;break;}final actual=remote?.data['id']==null&&remote!=null?await dav.get(id):remote;if(vault.activeId==id||vault.records[id]?['rev']!=l){deferred++;break;}vault.acceptRemote(id,actual?.data,etag:actual?.etag);conflicts.remove(id);break;
            case SyncAction.upload:
              if(local==null)throw CloudException('Unexpected missing local note.');
              final snapshot=copyJson(local);if(await dav.put(snapshot,remote)){var etag=dav.uploadedTag;if(snapshot['deleted']==true&&etag!=null)etag=await dav.finalizeDeletion(snapshot,etag);vault.markUploaded(id,l!,etag:etag);conflicts.remove(id);}else{throw RemoteRevisionChanged();}break;
            case SyncAction.conflict:
              if(pendingLocal.containsKey(id)&&pendingLocal[id]==remote?.etag&&local!=null){final snapshot=copyJson(local);if(!await dav.put(snapshot,remote)){pendingLocal.remove(id);throw CloudException('Cloud changed again. Review the new conflict.');}var etag=dav.uploadedTag;if(snapshot['deleted']==true&&etag!=null)etag=await dav.finalizeDeletion(snapshot,etag);vault.markUploaded(id,snapshot['rev'] as String,etag:etag);conflicts.remove(id);pendingLocal.remove(id);}
              else{pendingLocal.remove(id);final conflictRemote=remote?.data['id']==null&&remote!=null?await dav.get(id):remote;conflicts[id]=Conflict(id,local==null?null:copyJson(local),conflictRemote);}break;
          }
          if(!conflicts.containsKey(id))pendingLocal.remove(id);errors.remove(id);retryAfter.remove(id);failures.remove(id);
        }catch(e){if(isConnectionFailure(e))rethrow;
          if(e is RemoteRevisionChanged){deferred++;errors.remove(id);failures.remove(id);retryAfter[id]=DateTime.now().add(const Duration(seconds:5));continue;}
          if(e is UnreadableRemote){
            final local=vault.records[id];
            conflicts[id]=Conflict(id,local==null||local['deleted']==true?null:copyJson(local),null,corruptRemoteTag:e.etag);
          }
          errors[id]=e is UnreadableRemote?'Invalid cloud document $id.json. ${vault.records[id]==null?'No local copy. Import a verified recovery file using its original identity.':'Local copy retained. Review the recovery conflict.'}':syncFailureMessage(e);final n=(failures[id]??0)+1;failures[id]=n;retryAfter[id]=DateTime.now().add(Duration(seconds:15*(1<<(n>6?6:n))));}
      }
      connectionFailures=0;connectionRetryAt=null;if(errors.isEmpty&&conflicts.isEmpty&&deferred==0)lastSync=DateTime.now();status=conflicts.isNotEmpty||errors.isNotEmpty||deferred>0?'${conflicts.length} conflicts • ${errors.length} failed • $deferred deferred':'Sync checked';
    }catch(e){if(isConnectionFailure(e))deferConnection();status='Sync paused: ${syncFailureMessage(e)}';}
    finally{history.insert(0,'${now()} $status');if(history.length>100)history.removeLast();persistConflicts();dav.close();busy=false;notifyListeners();_drainQueued();}
  }
  Future<void> resolve(Conflict conflict, {required bool keepLocal}) async {
    if(!vault.syncEligible(conflict.id))return;
    final c=config;if(c==null){status='Resolution paused: Nextcloud is not connected';notifyListeners();return;}
    // Give explicit user choices priority over queued automatic syncs.
    _resolutionWaiters++;
    try{while(busy){await Future<void>.delayed(const Duration(milliseconds:100));}}
    finally{_resolutionWaiters--;}
    if(config?.account!=c.account){status='Resolution paused: account changed';notifyListeners();return;}
    if(!keepLocal&&vault.activeId==conflict.id){status='Close the note before replacing its local version';notifyListeners();_drainQueued();return;}
    busy=true;status='Resolving conflict…';if(keepLocal&&conflict.corruptRemoteTag==null){pendingLocal[conflict.id]=conflict.remote?.etag;persistConflicts();}else{pendingLocal.remove(conflict.id);}notifyListeners();final dav=_davFactory?.call(c,vault)??Dav(c,vault:vault);
    try {
      final current=vault.records[conflict.id];
      RemoteRecord? remote;
      try{remote=await dav.get(conflict.id,hydrateAttachments:!keepLocal);}on UnreadableRemote catch(e){
        if(!keepLocal||conflict.corruptRemoteTag!=e.etag)rethrow;
        remote=RemoteRecord(<String,dynamic>{},e.etag);
      }
      if(conflict.corruptRemoteTag!=null&&(!keepLocal||remote?.data.isNotEmpty!=false||current?['deleted']==true)){
        throw CloudException('Cloud status changed. Sync again before repairing.');
      }
      if((!keepLocal&&(vault.activeId==conflict.id||current?['rev']!=conflict.local?['rev']||vault.records[conflict.id]?['rev']!=current?['rev'])) || remote?.etag!=(conflict.corruptRemoteTag??conflict.remote?.etag)) {
        pendingLocal.remove(conflict.id);throw CloudException('A version changed. Sync again and review the latest versions.');
      }
      if(keepLocal) {
        final latest=vault.records[conflict.id];if(latest==null) throw CloudException('No local version to upload.');
        final snapshot=copyJson(latest);validateRecord(snapshot,conflict.id);
        if(!await dav.put(snapshot,remote)){pendingLocal.remove(conflict.id);throw CloudException('Cloud changed again. No overwrite performed.');}
        var etag=dav.uploadedTag;if(snapshot['deleted']==true&&etag!=null)etag=await dav.finalizeDeletion(snapshot,etag);vault.markUploaded(conflict.id,snapshot['rev'] as String,etag:etag);
      } else {
        vault.acceptRemote(conflict.id,remote?.data,etag:remote?.etag);
      }
      pendingLocal.remove(conflict.id);conflicts.remove(conflict.id);errors.remove(conflict.id);retryAfter.remove(conflict.id);failures.remove(conflict.id);status='Conflict resolved';
    } catch(e) { if(isConnectionFailure(e))deferConnection();if(e is! RemoteRevisionChanged&&!isConnectionFailure(e)&&!e.toString().contains('HTTP 423'))pendingLocal.remove(conflict.id);status='Resolution paused: ${syncFailureMessage(e)}${pendingLocal.containsKey(conflict.id)?" Keep Local will be retried for the reviewed cloud revision.":""}';errors[conflict.id]=status; }
    finally { history.insert(0,'${now()} $status');if(history.length>100)history.removeLast();persistConflicts();dav.close(); busy=false; notifyListeners();scheduleMicrotask(_drainQueued); }
  }
}
