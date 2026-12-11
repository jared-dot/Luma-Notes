import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/model.dart';
void main(){
  test('opening notes persists ordering without changing synced revisions',()async{
    final dir=Directory.systemTemp.createTempSync('luna-recents');
    try{
      final f=File('${dir.path}/vault.json');final v=Vault(f);
      final a=newNote(folder:'',handwritten:false),b=newNote(folder:'',handwritten:false);
      v.save(a);v.save(b);final id=a['id'] as String;
      final rev=v.records[id]!['rev'] as String;v.markUploaded(id,rev,etag:'"a"');
      v.markOpened(id);final reopen=Vault(f)..load();
      expect(reopen.opened[id],isNotNull);expect(reopen.records[id]!['rev'],rev);expect(reopen.dirty(id),false);
      expect(reopen.openedOrder(reopen.records[id]!),reopen.opened[id]);
      await Future<void>.delayed(Duration.zero);
    }finally{dir.deleteSync(recursive:true);}
  });
}
