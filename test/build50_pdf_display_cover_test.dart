import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/main.dart';
import 'package:notes/model.dart';
import 'package:notes/native_pdf.dart';
import 'package:notes/stationery_cover.dart';

Future<List<int>> _png()async{
  final recorder=ui.PictureRecorder();
  Canvas(recorder).drawRect(const Rect.fromLTWH(0,0,16,16),Paint()..color=Colors.white);
  final picture=recorder.endRecording();
  final image=await picture.toImage(16,16);picture.dispose();
  try{final data=(await image.toByteData(format:ui.ImageByteFormat.png))!;return data.buffer.asUint8List(data.offsetInBytes,data.lengthInBytes);}
  finally{image.dispose();}
}
void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  const blue=0xff4389ef;
  final bytes=utf8.encode('%PDF-1.7\nsynthetic source for bridge test');
  final id=sha256.convert(bytes).toString(),source=base64Encode(bytes);
  test('yellow is the default accent and available in both palettes',(){
    final dir=Directory.systemTemp.createTempSync('accent50');
    final vault=Vault(File('${dir.path}/vault.json'));
    try{expect(vault.accent,defaultAccentColor);expect(accents.first,defaultAccentColor);expect(coverColors,contains(defaultAccentColor));}
    finally{vault.dispose();dir.deleteSync(recursive:true);}
  });
  test('inherited colors are dynamic, explicit and legacy custom colors are preserved',(){
    final note=newNote(folder:'',handwritten:false),board=newBoard();
    for(final r in [note,board]){
      expect(r['coverCustom'],isFalse);expect(stationeryColor(r,defaultAccentColor).toARGB32(),defaultAccentColor);
      expect(stationeryColor(r,blue).toARGB32(),blue);
      final chosen=stationerySettingsRecord(r,style:CoverStyle.spiral,color:defaultAccentColor,custom:true);
      expect(stationeryColor(chosen,blue).toARGB32(),defaultAccentColor);
      final reset=stationerySettingsRecord(chosen,style:CoverStyle.spiral,color:blue,custom:false);
      expect(coverStyleOf(reset),CoverStyle.spiral);expect(stationeryColor(reset,blue).toARGB32(),blue);
      expect(stationeryColor(reset,defaultAccentColor).toARGB32(),defaultAccentColor);
    }
    final oldNote={...note,'cover':0xff224a9f}..remove('coverCustom');
    final oldBoard={...board,'cover':0xff647fa8}..remove('coverCustom');
    expect(stationeryColor(oldNote,blue).toARGB32(),blue);expect(stationeryColor(oldBoard,blue).toARGB32(),blue);
    expect(stationeryColor({...oldNote,'cover':0xff35554d},blue).toARGB32(),0xff35554d);
    expect(stationeryColor({...oldNote,'coverCustom':true},blue).toARGB32(),0xff224a9f);
    expect(stationeryColor(newNote(folder:'',handwritten:true,cover:blue),defaultAccentColor).toARGB32(),blue);
  });
  testWidgets('changing cover style alone does not freeze the accent; yellow can be explicit',(tester)async{
    ({CoverStyle style,int color,bool custom})? result;
    final record=newBoard();
    await tester.pumpWidget(MaterialApp(home:Builder(builder:(context)=>Scaffold(body:TextButton(onPressed:()async{result=await showStationerySettings(context,record:record,accent:blue,palette:coverColors);},child:const Text('Open settings'))))));
    await tester.tap(find.text('Open settings'));await tester.pumpAndSettle();
    await tester.tap(find.text('Spiral sketchboard'));await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));await tester.pumpAndSettle();
    expect(result?.custom,isFalse);expect(result?.style,CoverStyle.spiral);
    await tester.tap(find.text('Open settings'));await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey(defaultAccentColor)));
    await tester.tap(find.byKey(const ValueKey(defaultAccentColor)));await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));await tester.pumpAndSettle();
    expect(result?.custom,isTrue);expect(result?.color,defaultAccentColor);
  });
  test('cache filename is independent of import metadata and display edges are bounded',(){
    expect(pdfPageCacheName(PdfSourceRef(id,0,1536)),'v2-$id-0-1536.png');
    expect(pdfPageDisplayEdge(2200,1),3072);expect(pdfPageDisplayEdge(1400,double.infinity),1536);
    expect(pdfPageDisplayEdge(2200,20),4096);expect(pdfPageDisplayEdge(1400,1,thumbnail:true),256);
    expect(pdfInitialDisplayEdge(3072),1024);expect(pdfPreviewTiers(3072),[3072,2048,1536,1024,512,256,4096]);
  });
  testWidgets('a validated import preview is decoded directly without the native render queue',(tester)async{
    await tester.runAsync(()async{
      final dir=Directory.systemTemp.createTempSync('pdf-display50');
      final cache=NativePdfCache(directory:()async=>dir);
      final folder=Directory('${dir.path}/native-pdf-pages')..createSync();
      var calls=0;
      final messenger=TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(NativePdfCache.channel,(call)async{calls++;throw PlatformException(code:'UNEXPECTED_NATIVE_RENDER');});
      try{
        final file=File('${folder.path}/${pdfPageCacheName(PdfSourceRef(id,0,1536))}');await file.writeAsBytes(await _png());
        final preview=await cache.preview(PdfSourceRef(id,0,3072),source);
        expect(preview.edge,1536);expect(preview.image,isA<FileImage>());expect(calls,0);
        expect((preview.image as FileImage).file.path,file.path);
        await preview.image.evict();
      }finally{messenger.setMockMethodCallHandler(NativePdfCache.channel,null);dir.deleteSync(recursive:true);}
    });
  });
  testWidgets('corrupt cached page regenerates; multiple pages use their own native indices and decode',(tester)async{
    await tester.runAsync(()async{
      final dir=Directory.systemTemp.createTempSync('pdf-render50');
      final cache=NativePdfCache(directory:()async=>dir);
      final folder=Directory('${dir.path}/native-pdf-pages')..createSync();
      final sourceDir=Directory('${dir.path}/native-pdf-sources')..createSync();
      await File('${sourceDir.path}/$id.pdf').writeAsBytes(bytes);
      final png=await _png(),calls=<int>[];
      final messenger=TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(NativePdfCache.channel,(call)async{
        expect(call.method,'renderPage');final page=call.arguments['page'] as int,edge=call.arguments['edge'] as int;calls.add(page);
        expect(call.arguments['path'],'${sourceDir.path}/$id.pdf');
        final file=File('${folder.path}/${pdfPageCacheName(PdfSourceRef(id,page,edge))}');await file.writeAsBytes(png);return file.path;
      });
      try{
        final bad=File('${folder.path}/${pdfPageCacheName(PdfSourceRef(id,0,1024))}');await bad.writeAsString('corrupt');
        final first=await cache.preview(PdfSourceRef(id,0,1024),source);
        final second=await cache.preview(PdfSourceRef(id,1,3072),source);
        expect(calls,[0,1]);expect(first.edge,1024);expect(second.edge,1024);
        expect((first.image as FileImage).file.path,isNot((second.image as FileImage).file.path));
        await first.image.evict();await second.image.evict();
      }finally{messenger.setMockMethodCallHandler(NativePdfCache.channel,null);dir.deleteSync(recursive:true);}
    });
  });
  test('missing PDF source produces a stage-specific viewer diagnostic',()async{
    final cache=NativePdfCache(directory:()async=>Directory.systemTemp);
    final ref=PdfSourceRef(id,3,1024);
    await expectLater(cache.preview(ref,null),throwsA(isA<PdfImportFailure>().having((e)=>e.code,'code','PDF_SOURCE_MISSING')));
    expect(cache.failureFor(ref)?.stage,'render-source');
  });
}
