import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/model.dart';
import 'package:notes/editor.dart';

void main(){
  test('page manifest changes only the modified page and preserves cloud/backup content',()async{
    final dir=Directory.systemTemp.createTempSync('luna-page-revisions');
    try{
      final v=Vault(File('${dir.path}/vault.json'));
      final n=newNote(folder:'',handwritten:false,title:'Notebook');
      n['pages']=List.generate(3,(i)=>{...newPage(),'delta':[{'insert':'Page $i\n'}]});
      n['pages'][1]['pdfBackground']=base64Encode([1,2,3]);
      v.save(n);final id=n['id'] as String;final record=File('${v.recordDir.path}/$id.json');
      final before=jsonDecode(record.readAsStringSync()) as Map;expect(before['localPageFormat'],1);
      final page0=File('${v.pageDir.path}/${before['pages'][0]['pageBlob']}.json');final stamp=page0.lastModifiedSync();
      final edit=copyJson(v.records[id]!);edit['pages'][2]['delta']=[{'insert':'Edited\n'}];
      final staged=(await v.prepareSave(edit))!;expect(v.commitPrepared(staged),true);staged.discard();
      final after=jsonDecode(record.readAsStringSync()) as Map;
      expect(after['pages'][0],before['pages'][0]);expect(after['pages'][1],before['pages'][1]);expect(after['pages'][2],isNot(before['pages'][2]));expect(page0.lastModifiedSync(),stamp);
      final loaded=Vault(v.file);await loaded.loadAsync();expect(loaded.records[id]!['pages'][2]['delta'][0]['insert'],'Edited\n');expect(loaded.records[id]!['pages'][1]['pdfBackground'],base64Encode([1,2,3]));expect(loaded.records[id]!.containsKey('localPageFormat'),false);
      final backup=jsonDecode(loaded.exportBackup());expect(backup['records'][0]['pages'][0]['delta'][0]['insert'],'Page 0\n');
      expect(loaded.cleanupLocalPages(),1);expect(page0.existsSync(),true);
      await Future<void>.delayed(Duration.zero);
    }finally{dir.deleteSync(recursive:true);}
  });
  test('missing local page is protected, not treated as a deleted note',()async{
    final dir=Directory.systemTemp.createTempSync('luna-page-protection');
    try{final v=Vault(File('${dir.path}/vault.json'));final n=newNote(folder:'',handwritten:false);n['pages']=[newPage(),newPage()];v.save(n);final id=n['id'] as String;final record=File('${v.recordDir.path}/$id.json');final manifest=record.readAsStringSync();final hash=jsonDecode(manifest)['pages'][0]['pageBlob'];File('${v.pageDir.path}/$hash.json').deleteSync();final reopened=Vault(v.file)..load();expect(reopened.unreadableRecords.containsKey(id),true);expect(reopened.cleanupLocalPages(),0);reopened.setPreference('test',true);expect(record.readAsStringSync(),manifest);await Future<void>.delayed(Duration.zero);}
    finally{dir.deleteSync(recursive:true);}
  });
  test('attachment state snapshots restore geometry without changing data',(){
    final item=<String,dynamic>{'id':'audio','data':'unchanged','w':.8,'h':100.0,'rows':[['one']]};final before=elementState(item,rows:true);item['freeX']=50.0;item['h']=200.0;(item['rows'][0] as List)[0]='two';restoreElementState(item,before,rows:true);expect(item.containsKey('freeX'),false);expect(item['h'],100.0);expect(item['rows'][0][0],'one');expect(item['data'],'unchanged');
  });
  test('deleted attachment is pruned from saved copy only, and legacy data is retained',(){
    final n=newNote(folder:'',handwritten:false);final p=n['pages'][0] as Map;p['inlineVersion']=1;p['audio']=[{'id':'keep','data':'a'},{'id':'remove','data':'b'}];p['delta']=[{'insert':{'custom':jsonEncode({'luna-element':'keep'})}},{'insert':'\n'}];final removed=Map<Map,Set<String>>.identity()..[p]={'remove'};final snapshot=pruneInactiveAttachments(n,removed);expect(snapshot['pages'][0]['audio'],hasLength(1));expect(p['audio'],hasLength(2));p.remove('inlineVersion');expect(pruneInactiveAttachments(n,removed)['pages'][0]['audio'],hasLength(2));
  });
  test('overlapping floating attachments are detected and rotated object is bounded',(){
    final a=<String,dynamic>{'id':'a','freeX':10.0,'freeY':10.0,'w':.3,'h':60.0};final b=<String,dynamic>{'id':'b','freeX':100.0,'freeY':10.0,'w':.3,'h':60.0};final p=newPage();p['images']=[a,b];p['delta']=[for(final id in ['a','b']){'insert':{'custom':jsonEncode({'luna-element':id})}}];final previous=elementState(a);a['freeX']=100.0;expect(newAttachmentOverlap(p,a,previous,400),true);a['angle']=1.57;a['freeY']=-80.0;expect(fitAttachmentToPaper(a,const Size(400,700)),true);expect(attachmentVisualBounds(a,400)!.top,greaterThanOrEqualTo(-.00001));
  });
}
