import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/editor.dart';
import 'package:notes/model.dart';

void main(){
  test('floating attachments follow live text anchors, including delete and undo',(){
    final page=newPage();final id=newId();final item={'id':id,'data':base64Encode([1,2]),'freeX':80.0,'freeY':350.0};page['images']=[item];
    final anchor={'insert':{'custom':jsonEncode({'luna-element':id})}};
    page['delta']=[anchor,{'insert':'\n'}];expect(floatingItems(page).single.$3,item);
    page['delta']=[{'insert':'\n'}];expect(floatingItems(page),isEmpty);
    page['delta']=[anchor,{'insert':'\n'}];expect(floatingItems(page).single.$3['freeY'],350.0);
  });
  test('prepared note revision is isolated and commits only against its original revision',()async{
    final dir=Directory.systemTemp.createTempSync('luna-staged');
    try{final v=Vault(File('${dir.path}/vault.json'));final n=newNote(folder:'',handwritten:false,title:'Original');final id=n['id'] as String;
      n['pages'][0]['images']=[{'id':newId(),'data':base64Encode([1,2,3])}];v.save(n);
      final edited=copyJson(v.records[id]!);edited['title']='Edited';final staged=(await v.prepareSave(edited))!;
      expect(v.records[id]!['title'],'Original');expect(staged.staging.existsSync(),true);expect(staged.record['pages'][0]['images'][0]['data'],isA<String>());
      expect(v.commitPrepared(staged),true);staged.discard();expect(v.records[id]!['title'],'Edited');
      final stale=copyJson(v.records[id]!);stale['title']='Stale';final old=(await v.prepareSave(stale))!;final latest=copyJson(v.records[id]!);latest['title']='Newer';v.save(latest);
      expect(v.commitPrepared(old),false);old.discard();expect(v.records[id]!['title'],'Newer');final reopened=Vault(v.file)..load();expect(reopened.records[id]!['title'],'Newer');expect(reopened.records[id]!['pages'][0]['images'][0]['data'],base64Encode([1,2,3]));
      await Future<void>.delayed(Duration.zero);
    }finally{dir.deleteSync(recursive:true);}
  });
  testWidgets('image provider is stable when dimensions and fit change',(tester)async{
    const png='iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAFklEQVR4nGP8//8/AwMDEwMDAwMDAwAkBgMB/DXemwAAAABJRU5ErkJggg==';
    Widget page(double width,BoxFit fit)=>MaterialApp(home:Center(child:SizedBox(width:width,height:100,child:CachedAttachmentImage(data:png,fit:fit))));
    // Decoding now uses compute(), so pumpWidget alone cannot complete the
    // worker-isolate future in the widget test's fake clock. Start the worker
    // in runAsync and await the actual decoding future, not an arbitrary delay.
    final builder = find.byType(FutureBuilder<MemoryImage>);
    final firstFuture = await tester.runAsync(() async {
      await tester.pumpWidget(page(100, BoxFit.contain));
      final future = tester.widget<FutureBuilder<MemoryImage>>(builder).future!;
      return await future.timeout(const Duration(seconds: 15));
    });
    expect(firstFuture, isNotNull);
    await tester.pump();
    expect(find.byType(Image), findsOneWidget);
    final first = tester.widget<Image>(find.byType(Image)).image;
    expect(first, same(firstFuture));
    final pending = tester.widget<FutureBuilder<MemoryImage>>(builder).future;
    await tester.pumpWidget(page(200, BoxFit.fill));
    expect(tester.widget<FutureBuilder<MemoryImage>>(builder).future, same(pending));
    final resized = tester.widget<Image>(find.byType(Image));
    expect(resized.image, same(first));
    expect(resized.fit, BoxFit.fill);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
