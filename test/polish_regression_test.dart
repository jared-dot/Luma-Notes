import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/model.dart';
import 'package:notes/editor.dart';
import 'package:notes/creative_board_model.dart';

void main(){
  test('zoom retains fixed page gaps and document coordinates',(){
    expect(scalePageOffset(4,2,[100,100]),4);
    expect(scalePageOffset(58,2,[100,100]),108);
    expect(scalePageOffset(114,2,[100,100]),214);
    expect(scalePageOffset(170,2,[100,100]),320);
    expect(scalePageOffset(scalePageOffset(170,2,[100,100]),.5,[200,200]),170);
  });
  test('accent links survive round trip while explicit colors stay fixed',(){
    final card=CreativeCard('c','Shot','Opening',const Rect.fromLTWH(0,0,100,100),color:0xffdcb12c,followAccent:true);
    final restored=CreativeCard.fromJson(card.toJson());
    expect(restored.resolvedColor(0xff4389ef),0xff4389ef);
    restored.followAccent=false;
    expect(restored.resolvedColor(0xff4389ef),0xffdcb12c);
  });
  test('template creates independent child and grandchild boards',(){
    final store=CreativeStore();final source=store.create('Source');final child=store.create('Child',parent:source.id);final grand=store.create('Grandchild',parent:child.id);
    child.cards.add(CreativeCard(store.id(),'Board','Grandchild',const Rect.fromLTWH(0,0,100,100),target:grand.id));
    source.cards.add(CreativeCard(store.id(),'Board','Child',const Rect.fromLTWH(0,0,100,100),target:child.id));
    final snapshot=store.templateSnapshot(source);store.boards.clear();final dest=store.create('Copy');store.applyTemplate(dest,snapshot);
    final newChild=store.board(dest.cards.single.target!)!;
    expect(newChild.id,isNot(child.id));expect(newChild.parent,dest.id);
    final newGrand=store.board(newChild.cards.single.target!)!;
    expect(newGrand.id,isNot(grand.id));expect(newGrand.parent,newChild.id);
  });
  test('trash subtree, restore link and permanently delete only owned descendants',()async{
    final dir=Directory.systemTemp.createTempSync('luna-polish');try{
      final v=Vault(File('${dir.path}/vault.json'));final p=newBoard(),c=newBoard(),g=newBoard();final pid=p['id'] as String,cid=c['id'] as String,gid=g['id'] as String;
      p['cards']=[{'id':'link','kind':'Board','target':cid}];c['parentBoard']=pid;g['parentBoard']=cid;
      v.save(p);v.save(c);v.save(g);v.trash(cid,true);expect(v.records[gid]!['trash'],true);expect(v.records[pid]!['trash'],false);
      v.save({...v.records[pid]!,'cards':[]});v.trash(cid,false);expect(v.records[gid]!['trash'],false);expect((v.records[pid]!['cards'] as List).single['target'],cid);
      v.duplicateRecord(pid);final copy=v.records.values.firstWhere((x)=>x['title']=='Untitled board copy');final newId=(copy['cards'] as List).single['target'];expect(newId,isNot(cid));expect(v.records[newId]!['parentBoard'],copy['id']);
      v.erase(cid);expect(v.records[gid]!['deleted'],true);expect(v.records[pid]!['cards'],isEmpty);expect(v.records[copy['id']]!['deleted'],false);
      await Future<void>.delayed(Duration.zero);
    }finally{dir.deleteSync(recursive:true);}
  });
  test('unreadable record retains its file and index while healthy records load',()async{
    final dir=Directory.systemTemp.createTempSync('luna-recovery');try{
      final f=File('${dir.path}/vault.json');final v=Vault(f);final a=newNote(folder:'',handwritten:false),b=newNote(folder:'',handwritten:false);v.save(a);v.save(b);
      final damaged=File('${v.recordDir.path}/${a['id']}.json');damaged.writeAsStringSync('damaged');final reopened=Vault(f)..load();expect(reopened.unreadableRecords.containsKey(a['id']),true);expect(reopened.records.containsKey(b['id']),true);reopened.setPreference('test',true);expect(damaged.readAsStringSync(),'damaged');expect((Vault(f)..load()).unreadableRecords.containsKey(a['id']),true);expect(reopened.cleanupLocalBlobs(),0);await Future<void>.delayed(Duration.zero);
    }finally{dir.deleteSync(recursive:true);}
  });
  testWidgets('shared header remains compact at phone and tablet sizes',(tester)async{
    for(final w in [360.0,800.0,1200.0]){await tester.binding.setSurfaceSize(Size(w,700));await tester.pumpWidget(MaterialApp(home:Scaffold(body:Row(children:[headerAction(Icons.menu_open,'Close menu',(){}),headerAction(Icons.check,'Done',(){},filled:true)]))));expect(tester.getSize(find.byType(HeaderCircle).first),const Size(44,44));expect(tester.takeException(),isNull);}
    await tester.binding.setSurfaceSize(null);
  });
}
