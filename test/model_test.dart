import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/model.dart';

void main() {
  test('three-way sync never chooses a winner when both versions changed', () {
    expect(decide('a','a','a'), SyncAction.none);
    expect(decide('b','a','a'), SyncAction.upload);
    expect(decide('a','b','a'), SyncAction.download);
    expect(decide('b','c','a'), SyncAction.conflict);
    expect(decide('a',null,null), SyncAction.upload);
    expect(decide(null,'a',null), SyncAction.download);
    expect(decide(null,'a','a'), SyncAction.download);
    expect(decide(null,'b','a'), SyncAction.download);
    expect(decide(null,null,'a'), SyncAction.none);
    expect(decide('b',null,'a'), SyncAction.conflict);
    expect(decide('a',null,'a'), SyncAction.conflict);
    expect(decide('b','b','a'), SyncAction.none);
  });
  test('local save, reload, trash and deletion retain revision state', () async {
    final dir=Directory.systemTemp.createTempSync('luna-test');
    try {
      final file=File('${dir.path}/vault.json');
      final v=Vault(file);final r=newNote(folder:'',handwritten:true);final id=r['id'] as String;
      v.save(r);expect(v.dirty(id),true);
      final rev=v.records[id]!['rev'] as String;v.markUploaded(id,rev);
      final reopened=Vault(file)..load();expect(reopened.dirty(id),false);
      reopened.trash(id,true);expect(reopened.dirty(id),true);
      reopened.erase(id);expect(reopened.records[id]!['deleted'],true);
      expect(reopened.base[id],rev);
      expect((Vault(file)..load()).records[id]!['deleted'],true);
      await Future<void>.delayed(Duration.zero);
    } finally {dir.deleteSync(recursive:true);}
  });
  test('cloud account binding does not permit a different destination', () async {
    final dir=Directory.systemTemp.createTempSync('luna-test');
    try {final v=Vault(File('${dir.path}/vault.json'));v.bind('a');expect(()=>v.bind('b'),throwsStateError);await Future<void>.delayed(Duration.zero);} finally {dir.deleteSync(recursive:true);}
  });
}
