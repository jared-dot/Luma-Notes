import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:notes/model.dart';
import 'package:notes/sync.dart';
void main(){
  test('old library migrates without changing note revisions or unrelated files',()async{
    final dir=Directory.systemTemp.createTempSync('luna-migration');
    try{final file=File('${dir.path}/vault.json');final a=newNote(folder:'',handwritten:false),b=newNote(folder:'',handwritten:true);final aid=a['id'] as String,bid=b['id'] as String;
      file.writeAsStringSync(jsonEncode({'records':{aid:a,bid:b},'base':{aid:a['rev']},'account':'account','dark':false}));
      final v=Vault(file)..load();expect(v.records[aid],a);expect(v.records[bid],b);expect(v.dirty(aid),false);expect(File('${file.path}.pre-1.0.2').existsSync(),true);
      final unchanged=File('${v.recordDir.path}/$bid.json');final stamp=unchanged.statSync().modified;v.save({...a,'title':'Edited'});expect(unchanged.statSync().modified,stamp);expect(jsonDecode(unchanged.readAsStringSync()),b);
      v.markUploaded(aid,v.records[aid]!['rev'] as String,etag:'"tag"');final reopened=Vault(file)..load();expect(reopened.tags[aid],'"tag"');expect(reopened.dirty(aid),false);expect(reopened.records[aid]!['title'],'Edited');
      await Future<void>.delayed(Duration.zero);
    }finally{dir.deleteSync(recursive:true);}
  });
  test('boards are independent records and retain identity after reload',()async{final dir=Directory.systemTemp.createTempSync('luna-board');try{final f=File('${dir.path}/vault.json');final v=Vault(f);final b=newBoard();v.save(b);final id=b['id'] as String;expect((Vault(f)..load()).records[id]!['kind'],'board');v.erase(id);expect(v.records[id]!['cards'],isNull);await Future<void>.delayed(Duration.zero);}finally{dir.deleteSync(recursive:true);}});
  test('one metadata request obtains strong ETags without GET',()async{final id=newId();var calls=0;final d=Dav(CloudConfig('https://example.test','u','p'),client:MockClient((r)async{calls++;expect(r.method,'PROPFIND');return http.Response('<d:multistatus xmlns:d="DAV:"><d:response><d:href>/LunaNotes-v1/$id.json</d:href><d:propstat><d:prop><d:getetag>native</d:getetag></d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response></d:multistatus>',207);}));try{expect(await d.listTags(),{id:'"native"'});expect(calls,1);}finally{d.close();}});
}
