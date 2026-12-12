import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/editor.dart';
import 'package:notes/main.dart';
import 'package:notes/model.dart';
import 'package:notes/native_pdf.dart';
import 'package:notes/settled_tiles.dart';
import 'package:notes/stationery_cover.dart';
import 'package:notes/sync.dart';
import 'package:pdf/widgets.dart' as pw;

void main(){
  test('PDF read rejects missing, empty, non-PDF and oversized files before encoding',(){
    final dir=Directory.systemTemp.createTempSync('pdf47-invalid');
    try{
      final file=File('${dir.path}/source.pdf');
      Matcher code(String value)=>throwsA(isA<PdfImportFailure>().having((e)=>e.code,'code',value));
      expect(()=>readPdfSource(file.path),code('PDF_MISSING'));
      file.createSync();expect(()=>readPdfSource(file.path),code('PDF_EMPTY'));
      file.writeAsStringSync('not a PDF');expect(()=>readPdfSource(file.path),code('PDF_HEADER'));
      final out=file.openSync(mode:FileMode.write);try{out.truncateSync(pdfImportMaxBytes+1);}finally{out.closeSync();}
      expect(()=>readPdfSource(file.path),code('PDF_TOO_LARGE'));
    }finally{dir.deleteSync(recursive:true);}
  });
  test('inspection rejects empty and malformed dimensions, accepts mixed page sizes',(){
    final id=List.filled(64,'a').join();
    for(final dims in <List<dynamic>>[[],['0:100'],['10:NaN'],['100'],[42],List.filled(pdfImportMaxPages+1,'100:200')]){
      expect(()=>buildPdfPages(id,dims,1400,720),throwsA(isA<PdfImportFailure>()));
    }
    final pages=buildPdfPages(id,['600:800','800:600','100:100'],1400,720);
    expect(pages.map((p)=>PdfSourceRef.parse(p['pdfBackground'])!.page),[0,1,2]);
    expect(pages.map((p)=>p['height']),[960.0,540.0,720.0]);
    expect(pdfRasterEdge(1400),1536);expect(pdfImportTitle('Travel plans.PDF'),'Travel plans');
  });
  test('cancellation before commit wins and late inspection cannot insert pages',()async{
    final gate=PdfImportCancellation(),lateResult=Completer<int>();
    final pending=gate.race(lateResult.future,const Duration(seconds:1));
    expect(gate.cancel(),isTrue);expect(await pending,isNull);expect(gate.beginCommit(),isFalse);
    lateResult.complete(5);expect(gate.cancel(),isFalse);
    final saving=PdfImportCancellation();expect(saving.beginCommit(),isTrue);expect(saving.cancel(),isFalse);
  });
  test('nullable native picker result completes as cancellation without a type mismatch',()async{
    final gate=PdfImportCancellation();
    final picked=await gate.race<Map<String,dynamic>>(Future<Map<String,dynamic>?>.value(null),const Duration(seconds:1));
    expect(picked,isNull);
    final next=await PdfImportCancellation().race<Map<String,dynamic>>(Future<Map<String,dynamic>?>.value({'pages':12}),const Duration(seconds:1));
    expect(next?['pages'],12);
  });
  test('native errors preserve stage and code for copyable diagnostics',(){
    final failure=pdfFailure(PlatformException(code:'PDF_PROTECTED',message:'Unlock the PDF',details:{'stage':'inspect'}),'picker');
    expect(failure.stage,'inspect');expect(failure.code,'PDF_PROTECTED');expect('$failure',contains('Unlock the PDF'));
    expect(pdfFailure(TimeoutException('private file name'),'render').code,'PDF_TIMEOUT');
    final detailed=pdfFailure(PlatformException(code:'PDF_DIMENSIONS',message:'Invalid dimensions',details:{'stage':'inspect','page':27,'pages':41,'width':0,'height':800,'bytes':4096,'uri':'content://private'}),'picker');
    expect(detailed.stage,'inspect');expect('$detailed',contains('page=27'));expect('$detailed',contains('pages=41'));expect('$detailed',contains('height=800'));expect('$detailed',isNot(contains('content://private')));
  });
  test('valid multi-page PDF source persists once and reloads all page references',()async{
    final dir=Directory.systemTemp.createTempSync('pdf47-save');
    try{
      final pdf=pw.Document();for(var i=0;i<12;i++){pdf.addPage(pw.Page(build:(_)=>pw.SizedBox(width:20,height:20)));}
      final file=File('${dir.path}/source.pdf')..writeAsBytesSync(await pdf.save());
      final source=readPdfSource(file.path),id=source['id']!,data=source['data']!;
      final vault=Vault(File('${dir.path}/vault.json'));
      final record=newNote(folder:'',handwritten:true)..['title']='Imported PDF'..['pages']=buildPdfPages(id,List.filled(12,'600:800'),1400,720)..['pdfSources']={id:data};
      await persistPdfRecord(vault,record);
      expect(vault.records[record['id']]!['pages'],hasLength(12));expect(vault.blobDir.listSync(),hasLength(1));
      final reopened=Vault(vault.file)..load();final saved=reopened.records[record['id']]!;
      expect(saved['pages'],record['pages']);expect(pdfSourceFor(saved,saved['pages'][11]['pdfBackground']),data);
      final before=saved['rev'];final invalid={...saved,'pdfSources':<String,String>{}};
      await expectLater(persistPdfRecord(reopened,invalid),throwsA(isA<PdfImportFailure>()));
      expect(reopened.records[record['id']]!['rev'],before);
      expect((Vault(vault.file)..load()).records[record['id']]!['pages'],hasLength(12));
      await Future<void>.delayed(Duration.zero);
    }finally{dir.deleteSync(recursive:true);}
  });
  test('failed library-index commit rolls back new imported note visibility',()async{
    final dir=Directory.systemTemp.createTempSync('pdf47-failed-index');
    try{
      final target=Directory('${dir.path}/vault.json')..createSync();
      final v=Vault(File(target.path));
      final pdf=pw.Document()..addPage(pw.Page(build:(_)=>pw.SizedBox(width:20,height:20)));
      final source=File('${dir.path}/source.pdf')..writeAsBytesSync(await pdf.save());
      final data=readPdfSource(source.path),id=data['id']!;
      final record=newNote(folder:'',handwritten:true)..['pages']=buildPdfPages(id,['100:200'],1400,720)..['pdfSources']={id:data['data']!};
      await expectLater(persistPdfRecord(v,record),throwsA(isA<PdfImportFailure>()));
      expect(v.records,isEmpty);expect(File('${v.recordDir.path}/${record['id']}.json').existsSync(),isFalse);
      expect(v.recordDir.listSync().where((f)=>f.path.endsWith('.pending')),isEmpty);
    }finally{dir.deleteSync(recursive:true);}
  });
  test('Home separates pinned boards and notes, then ranks by frequency and recency',(){
    final dir=Directory.systemTemp.createTempSync('home47-sort');
    try{
      final v=Vault(File('${dir.path}/vault.json'));
      final a=newNote(folder:'',handwritten:false),b=newBoard(),c=newNote(folder:'',handwritten:true),d=newBoard();
      v.preferences['pin-${b['id']}']=true;v.preferences['open-count-${a['id']}']=3;v.preferences['open-count-${c['id']}']=3;v.preferences['open-count-${d['id']}']=2;
      v.opened[a['id'] as String]='2026-12-01';v.opened[c['id'] as String]='2026-12-02';
      final sections=homeLibrarySections([a,b,d,c],v);
      expect(sections.first.$1,'Pinned');expect(sections.first.$2,[b]);
      expect(sections.last.$1,'Most Frequently Opened');expect(sections.last.$2,[c,a,d]);
    }finally{dir.deleteSync(recursive:true);}
  });
  testWidgets('library header uses shared gradient and stationery has no legacy card container',(tester)async{
    final dir=Directory.systemTemp.createTempSync('home47-ui');
    final v=Vault(File('${dir.path}/vault.json'))..autoSync=false;
    final s=SyncEngine(v);
    try{
      final note=newNote(folder:'',handwritten:false)..['title']='Notebook example';
      final board=newBoard()..['title']='Portfolio example';
      v.save(note);v.save(board);v.setPreference('pin-${board['id']}',true);
      await tester.binding.setSurfaceSize(const Size(900,800));
      await tester.pumpWidget(MaterialApp(home:Library(vault:v,sync:s)));await tester.pumpAndSettle();
      // Build 64 places the tablet header outside the collection. Verify the
      // full-width shared gradient, not an obsolete internal sliver type.
      expect(find.byType(LunaGlassEdge),findsOneWidget);
      final edge=tester.getRect(find.byType(LunaGlassEdge));
      final viewport=tester.getRect(find.byType(Scaffold));
      expect(edge.left,closeTo(viewport.left,1));
      expect(edge.right,closeTo(viewport.right,1));
      expect(find.byType(StationeryCover),findsNWidgets(2));expect(find.byType(Card),findsNothing);
      expect(find.widgetWithText(ListTile,'Home').evaluate().single.widget,isA<ListTile>().having((w)=>w.selected,'selected',true));
      await tester.tap(find.widgetWithText(ListTile,'Notes'));await tester.pumpAndSettle();
      expect(find.byType(StationeryCover),findsOneWidget);expect(find.text('Pinned'),findsNothing);
      await tester.tap(find.widgetWithText(ListTile,'Creative boards'));await tester.pumpAndSettle();
      expect(find.byType(StationeryCover),findsOneWidget);expect(find.text('Pinned'),findsOneWidget);
      await tester.binding.handlePopRoute();await tester.pumpAndSettle();
      expect(find.text('Pinned'),findsOneWidget);expect(find.text('Most Frequently Opened'),findsOneWidget);
      expect(find.byType(StationeryCover),findsNWidgets(2));expect(find.byType(Card),findsNothing);
      expect(tester.takeException(),isNull);
      await tester.binding.setSurfaceSize(const Size(400,800));
      await tester.pump();
      expect(tester.takeException(),isNull,reason:'No overflow on the first resize frame');
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(),isNull,reason:'No overflow during the resize transition');
      await tester.pumpAndSettle();
      // The compact phone path still uses its original pinned header.
      expect(find.byType(PinnedHeaderSliver),findsOneWidget);
      await tester.tap(find.byTooltip('Folders').hitTestable());await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile,'Home'),findsOneWidget);
      expect(find.widgetWithText(ListTile,'Notes').hitTestable(),findsOneWidget);
      await tester.binding.setSurfaceSize(const Size(900,800));
      await tester.pump();
      expect(tester.takeException(),isNull,reason:'No overflow on the first resize frame');
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(),isNull,reason:'No overflow during the resize transition');
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile,'Home'),findsOneWidget);
      expect(find.widgetWithText(ListTile,'Notes').hitTestable(),findsOneWidget);
      expect(tester.takeException(),isNull);
    }finally{await tester.pumpWidget(const SizedBox.shrink());await tester.binding.setSurfaceSize(null);s.dispose();v.dispose();dir.deleteSync(recursive:true);}
  });
  test('shared pin state filters sections without empty or duplicate pinned groups',(){
    final dir=Directory.systemTemp.createTempSync('pins49');
    final v=Vault(File('${dir.path}/vault.json'));
    try{
      final n=newNote(folder:'',handwritten:true),b=newBoard(),other=newNote(folder:'',handwritten:false);
      expect(homeLibrarySections([n,b],v).map((s)=>s.$1),['Most Frequently Opened']);
      v.preferences['pin-${n['id']}']=true;v.preferences['pin-${b['id']}']=true;
      final notes=librarySections([n,other],v,home:false);
      expect(notes.first.$2,[n]);expect(notes.last.$2,[other]);
      expect(librarySections([b],v,home:false).single.$2,[b]);
      expect(librarySections([other],v,home:false).single.$1,'');
      expect(librarySections([n],v,home:false,trash:true).single.$1,'');
      expect(homeLibrarySections([n,b,other],v).first.$2,containsAll([n,b]));
      v.preferences['pin-${n['id']}']=false;
      expect(librarySections([n,other],v,home:false).single.$1,'');
    }finally{v.dispose();dir.deleteSync(recursive:true);}
  });
  test('a timed-out preview cannot proceed to durable commit',()async{
    final gate=PdfImportCancellation(),preview=Completer<bool>();
    await expectLater(gate.race(preview.future,Duration.zero),throwsA(isA<TimeoutException>()));
    expect(gate.cancel(),isTrue);preview.complete(true);expect(gate.beginCommit(),isFalse);
  });
  test('first-page preview has a bounded edge and distinct decode timeout',(){
    expect(pdfImportPreviewEdge(1000),1024);expect(pdfImportPreviewEdge(1400),1536);expect(pdfImportPreviewEdge(2200),1536);
    expect(pdfFailure(TimeoutException('decode'),'decode').code,'PDF_DECODE_TIMEOUT');
  });
  testWidgets('first-page validation really decodes an image and rejects corrupt bytes',(tester)async{
    await tester.runAsync(()async{
      final dir=Directory.systemTemp.createTempSync('preview49');
      final file=File('${dir.path}/preview.png');
      try{
        final recorder=ui.PictureRecorder();Canvas(recorder).drawRect(const Rect.fromLTWH(0,0,16,16),Paint());
        final picture=recorder.endRecording();final image=await picture.toImage(16,16);picture.dispose();
        try{final bytes=(await image.toByteData(format:ui.ImageByteFormat.png))!;await file.writeAsBytes(bytes.buffer.asUint8List(bytes.offsetInBytes,bytes.lengthInBytes));}finally{image.dispose();}
        await verifyPdfImportPreview(file);
        await file.writeAsString('corrupt image');
        await expectLater(verifyPdfImportPreview(file),throwsA(isA<PdfImportFailure>().having((e)=>e.code,'code','PDF_PAGE_DECODE')));
      }finally{dir.deleteSync(recursive:true);}
    });
  });
  test('hierarchy changes only invalidate the affected scene',()async{
    final a=Object(),b=Object();
    final recorder=ui.PictureRecorder();Canvas(recorder).drawRect(const Rect.fromLTWH(0,0,8,8),Paint());final picture=recorder.endRecording();
    final first=await picture.toImage(8,8),second=await picture.toImage(8,8);picture.dispose();
    try{
      SettledTiles.debugRegisterPreview(first,a,const Rect.fromLTWH(0,0,8,8));final before=SettledTiles.debugSceneRevision(a);
      SettledTiles.debugRegisterPreview(second,b,const Rect.fromLTWH(0,0,8,8));expect(SettledTiles.debugSceneRevision(a),before);
      SettledTiles.invalidatePreviewRegion(b,const Rect.fromLTWH(0,0,1,1));expect(SettledTiles.debugSceneRevision(a),before);
      SettledTiles.invalidatePreviewRegion(a,const Rect.fromLTWH(0,0,1,1));expect(SettledTiles.debugSceneRevision(a),isNot(before));
    }finally{SettledTiles.debugForgetPreview(first);SettledTiles.debugForgetPreview(second);first.dispose();second.dispose();}
  });
}
