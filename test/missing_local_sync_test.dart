import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:notes/model.dart';
import 'package:notes/sync.dart';

void main() {
  test('invalid remote without a local copy is quarantined until ETag changes', () async {
    final dir=Directory.systemTemp.createTempSync('luna-quarantine');
    final config=CloudConfig('https://example.test','u','p');
    final v=Vault(File('${dir.path}/vault.json'));
    final note=newNote(folder:'',handwritten:false);
    final id=note['id'] as String;
    final path=config.root.resolve('$id.json').path;
    var reads=0;var tag='broken';
    final engine=SyncEngine(v,davFactory:(c,vault)=>Dav(c,vault:vault,client:MockClient((r)async{
      if(r.url.path!=path)return http.Response('',404);
      if(r.method=='GET'){reads++;return http.Response(tag=='broken'?'{"x":47.':jsonEncode(note),200);}
      if(r.method!='PROPFIND')throw StateError('Unexpected remote mutation');
      return http.Response('<d:multistatus xmlns:d="DAV:"><d:response><d:href>$path</d:href><d:propstat><d:prop><d:getetag>$tag</d:getetag></d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response></d:multistatus>',207);
    })));
    try{
      v.bind(config.account);engine.config=config;
      await engine.sync(manual:true,onlyId:id);
      expect(reads,2);expect(engine.conflicts[id]?.local,isNull);expect(engine.conflicts[id]?.corruptRemoteTag,'"broken"');
      await engine.sync(onlyId:id);expect(reads,2);
      tag='repaired';await engine.sync(onlyId:id);
      expect(reads,3);expect(engine.conflicts,isEmpty);expect(v.records[id],note);
      await Future<void>.delayed(Duration.zero);
    }finally{engine.dispose();v.dispose();dir.deleteSync(recursive:true);}
  });
  for (final scenario in ['same revision', 'new revision', 'ledger only', 'both absent']) {
    test('missing local record: $scenario recovers without remote writes', () async {
      final dir = Directory.systemTemp.createTempSync('luna-missing');
      final config = CloudConfig('https://example.test', 'u', 'p');
      final v = Vault(File('${dir.path}/vault.json'));
      final note = newNote(folder: '', handwritten: false);
      final id = note['id'] as String;
      final base = note['rev'] as String;
      final Json remote = scenario == 'ledger only'
          ? {'schema': 1, 'id': id, 'rev': newId(), 'kind': 'note', 'title': '', 'modified': now(), 'deleted': true}
          : {...note, if (scenario == 'new revision') 'rev': newId(), 'title': 'Cloud content'};
      final remotePath = config.root.resolve('${scenario == 'ledger only' ? 'deletions/' : ''}$id.json').path;
      final ledgerTag = '"cloud"';
      var writes = 0;
      final engine = SyncEngine(v, davFactory: (c, vault) => Dav(c, vault: vault, client: MockClient((request) async {
        if (request.method != 'PROPFIND' && request.method != 'GET') {
          writes++;
          throw StateError('Unexpected remote mutation');
        }
        if (scenario == 'both absent' || request.url.path != remotePath) return http.Response('', 404);
        if (request.method == 'GET') return http.Response(jsonEncode(remote), 200);
        return http.Response('<d:multistatus xmlns:d="DAV:"><d:response><d:href>$remotePath</d:href><d:propstat><d:prop><d:getetag>$ledgerTag</d:getetag></d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response></d:multistatus>', 207);
      })));
      try {
        v.bind(config.account);
        // Reproduce an upload acknowledgement arriving after a new local note was discarded.
        v.beginDraft(note);
        v.removeEmpty(id);
        v.markUploaded(id, base, etag: '"old"');
        expect(v.records[id], isNull);
        engine.config = config;
        engine.errors[id] = 'Unexpected missing local note.';
        engine.failures[id] = 1;
        engine.retryAfter[id] = DateTime.now().add(const Duration(days: 1));
        await engine.sync(manual: true, onlyId: id);
        expect(writes, 0);
        expect(engine.errors, isEmpty);
        expect(engine.failures, isEmpty);
        expect(engine.retryAfter, isEmpty);
        expect(engine.conflicts, isEmpty);
        expect(engine.status, 'Sync checked');
        final reopened = Vault(v.file)..load();
        if (scenario == 'both absent') {
          expect(reopened.records[id], isNull);
          expect(reopened.base[id], isNull);
          expect(reopened.tags[id], isNull);
        } else {
          expect(reopened.records[id], remote);
          expect(reopened.base[id], remote['rev']);
          expect(reopened.tags[id], scenario == 'ledger only' ? 'ledger:$ledgerTag' : ledgerTag);
          expect(reopened.dirty(id), isFalse);
        }
        await Future<void>.delayed(Duration.zero);
      } finally {
        engine.dispose();
        v.dispose();
        dir.deleteSync(recursive: true);
      }
    });
  }
}
