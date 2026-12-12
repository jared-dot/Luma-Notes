import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:notes/model.dart';
import 'package:notes/sync.dart';
import 'package:notes/luna_glass.dart';
import 'package:notes/desktop_workspace.dart';

void main(){
  late Directory dir;late Vault v;
  setUp((){dir=Directory.systemTemp.createTempSync('notes64');v=Vault(File('${dir.path}/vault.json'));});
  tearDown(() async {await Future<void>.delayed(Duration.zero);v.dispose();dir.deleteSync(recursive:true);});
  for(final kind in ['note','board']){
    test('only explicitly created untouched $kind draft is removed',(){
      final draft=kind=='note'?newNote(folder:'',handwritten:false):newBoard();
      final id=draft['id'] as String;v.beginDraft(draft);
      expect(v.isDraft(id),isTrue);expect(v.syncEligible(id),isFalse);
      v.markOpened(id);v.rememberView(id,0,1.8,immediate:true);
      v.activeId=id;expect(v.finalizeDraft(id),isFalse);v.activeId=null;
      expect(v.finalizeDraft(id),isTrue);expect(v.records.containsKey(id),isFalse);
      expect(v.base.containsKey(id),isFalse);expect(v.tags.containsKey(id),isFalse);
      expect(v.opened.containsKey(id),isFalse);expect(v.lastPages.containsKey(id),isFalse);
      expect(v.zooms.containsKey(id),isFalse);expect(v.preferences.containsKey('open-count-$id'),isFalse);
      expect(File('${v.recordDir.path}/$id.json').existsSync(),isFalse);
      final existing=kind=='note'?newNote(folder:'',handwritten:false):newBoard();v.save(existing);
      expect(v.finalizeDraft(existing['id'] as String),isFalse);expect(v.records.containsKey(existing['id']),isTrue);
    });
  }
  test('first saved edit promotes a draft, even if emptied later',(){
    final note=newNote(folder:'',handwritten:false),id=note['id'] as String;v.beginDraft(note);
    v.save({...note,'title':'Edited'});expect(v.isDraft(id),isFalse);expect(v.syncEligible(id),isTrue);
    v.save({...note,'title':''});expect(v.finalizeDraft(id),isFalse);
    final reload=Vault(v.file)..load();expect(reload.isDraft(id),isFalse);expect(reload.records.containsKey(id),isTrue);reload.dispose();
  });
  test('a touched draft stays protected after undo and restart',(){
    final note=newNote(folder:'',handwritten:false),id=note['id'] as String;v.beginDraft(note);
    v.observeDraftEdit({...note,'title':'Temporary edit'});
    expect(v.finalizeDraft(id),isFalse);
    final reload=Vault(v.file)..load();expect(reload.isDraft(id),isTrue);expect(reload.finalizeDraft(id),isFalse);
    reload.save(note);expect(reload.isDraft(id),isFalse);reload.dispose();
  });
  test('worker save promotes draft only after successful commit',()async{
    final note=newNote(folder:'',handwritten:false),id=note['id'] as String;v.beginDraft(note);
    final prepared=(await v.prepareSave({...note,'title':'Worker edit'}))!;
    try{expect(v.isDraft(id),isTrue);expect(v.commitPrepared(prepared),isTrue);expect(v.isDraft(id),isFalse);}finally{prepared.discard();}
  });
  test('untouched draft survives reload as local-only and may then be discarded',()async{
    final note=newNote(folder:'',handwritten:false),id=note['id'] as String;v.beginDraft(note);
    final reload=Vault(v.file);await reload.loadAsync();expect(reload.isDraft(id),isTrue);expect(reload.syncEligible(id),isFalse);
    expect(reload.finalizeDraft(id),isTrue);reload.dispose();
  });
  test('manual and full sync skip untouched drafts without remote mutations',()async{
    final note=newNote(folder:'',handwritten:false),id=note['id'] as String;v.beginDraft(note);
    final config=CloudConfig('https://example.test','u','p');v.bind(config.account);
    var writes=0,requests=0;
    final engine=SyncEngine(v,davFactory:(c,vault)=>Dav(c,vault:vault,client:MockClient((r)async{
      requests++;if(r.method!='PROPFIND'){writes++;throw StateError('Unexpected mutation');}
      return http.Response('<d:multistatus xmlns:d="DAV:"/>',207);
    })))..config=config;
    try{await engine.sync(manual:true,onlyId:id);expect(requests,0);await engine.sync(manual:true);expect(writes,0);expect(engine.errors,isEmpty);expect(v.isDraft(id),isTrue);}finally{engine.dispose();}
  });
  testWidgets('touch pane has an immediately visible collapse control',(tester)async{
    var tapped=false;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:LunaPaneTitle(title:'Library',touch:true,tooltip:'Collapse Library',onCollapse:()=>tapped=true))));
    expect(tester.getSize(find.byTooltip('Collapse Library')).width,greaterThanOrEqualTo(48));
    await tester.tap(find.byTooltip('Collapse Library'));expect(tapped,isTrue);expect(tester.takeException(),isNull);
  });
  testWidgets('shared sheet uses one glass surface and retains dismissal',(tester)async{
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(c)=>TextButton(onPressed:()=>showLunaSheet<void>(context:c,builder:(ctx)=>ListTile(title:const Text('Example action'),onTap:()=>Navigator.pop(ctx))),child:const Text('Open sheet'))))));
    await tester.tap(find.text('Open sheet'));await tester.pumpAndSettle();
    expect(find.byType(LunaModalSurface),findsOneWidget);expect(find.byType(Pill),findsOneWidget);
    await tester.tap(find.text('Example action'));await tester.pumpAndSettle();expect(find.byType(LunaModalSurface),findsNothing);expect(tester.takeException(),isNull);
  });
}
