import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/model.dart';
import 'package:notes/sync.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main(){
  test('binary attachments are deduplicated and restored from individual manifests',()async{
    final dir=Directory.systemTemp.createTempSync('luna-blobs');
    try{
      final v=Vault(File('${dir.path}/vault.json'));
      final a=newNote(folder:'',handwritten:false),b=newNote(folder:'',handwritten:false);
      final binary=base64Encode([1,2,3,4,5]);
      for(final r in [a,b]){r['pages'][0]['pdfBackground']=binary;v.save(r);}
      expect(v.blobDir.listSync().length,1);
      final id=a['id'] as String;
      final manifest=jsonDecode(File('${v.recordDir.path}/$id.json').readAsStringSync());
      expect(manifest['pages'][0]['pdfBackground']['blob'],hasLength(64));
      final reopened=Vault(v.file)..load();
      expect(reopened.records[id]!['pages'][0]['pdfBackground'],binary);
      final rev=reopened.records[id]!['rev'];
      reopened.save({...reopened.records[id]!, 'lastPage':1,'continuous':true});
      expect(reopened.records[id]!['rev'],rev);
      expect(reopened.cleanupLocalBlobs(),0);
      final count=reopened.records.length;
      expect(reopened.importBackup(reopened.exportBackup()),count);
      expect(reopened.records.length,count*2);
      await Future<void>.delayed(Duration.zero);
    }finally{dir.deleteSync(recursive:true);}
  });
  test('attachment manifest and permanent deletion ledger use separate DAV files',()async{
    final dir=Directory.systemTemp.createTempSync('luna-dav');
    final bodies=<String,List<int>>{},tags=<String,String>{};var serial=0,blobWrites=0;
    final v=Vault(File('${dir.path}/vault.json'));
    final config=CloudConfig('https://example.test','u','p');
    final d=Dav(config,vault:v,client:MockClient((r)async{
      final path=r.url.path;
      String? h(String n)=>r.headers.entries.where((e)=>e.key.toLowerCase()==n.toLowerCase()).firstOrNull?.value;
      if(r.method=='MKCOL')return http.Response('',201);
      if(r.method=='PROPFIND'){
        if(!bodies.containsKey(path))return http.Response('',404);
        return http.Response('<d:multistatus xmlns:d="DAV:"><d:response><d:href>$path</d:href><d:propstat><d:prop><d:getetag>${tags[path]}</d:getetag></d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response></d:multistatus>',207);
      }
      if(r.method=='GET')return bodies.containsKey(path)?http.Response.bytes(bodies[path]!,200):http.Response('',404);
      if(r.method=='PUT'){
        if(h('If-None-Match')=='*'&&bodies.containsKey(path))return http.Response('',412);
        if(h('If-Match')!=null&&h('If-Match')!=tags[path])return http.Response('',412);
        if(path.endsWith('.bin'))blobWrites++;
        bodies[path]=r.bodyBytes;tags[path]='"t${++serial}"';return http.Response('',201);
      }
      if(r.method=='DELETE'){
        if(h('If-Match')!=tags[path])return http.Response('',412);
        bodies.remove(path);tags.remove(path);return http.Response('',204);
      }
      throw StateError('Unexpected ${r.method}');
    }));
    try{
      final r=newNote(folder:'',handwritten:false),id=r['id'] as String;
      r['pages'][0]['pdfBackground']=base64Encode([1,2,3]);
      expect(await d.put(r,null),true);
      final path=config.root.resolve('$id.json').path;
      expect(jsonDecode(utf8.decode(bodies[path]!))['pages'][0]['pdfBackground']['blob'],hasLength(64));
      final old=await d.get(id);expect(old!.data,r);
      final edit={...r,'title':'Changed','rev':newId()};expect(await d.put(edit,old),true);expect(blobWrites,1);
      final tomb={'schema':1,'id':id,'rev':newId(),'kind':'note','title':'Changed','modified':now(),'deleted':true};
      expect(await d.put(tomb,await d.get(id)),true);
      expect(await d.finalizeDeletion(tomb,d.uploadedTag!),startsWith('ledger:'));
      expect(bodies.containsKey(path),false);
      expect(bodies.containsKey(config.root.resolve('deletions/$id.json').path),true);
      await d.discoverOne(id);expect((await d.get(id))!.data['deleted'],true);
      await Future<void>.delayed(Duration.zero);
    }finally{d.close();dir.deleteSync(recursive:true);}
  });
}
