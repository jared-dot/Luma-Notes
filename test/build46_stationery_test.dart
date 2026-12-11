import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/brush_math.dart';
import 'package:notes/easy_writing_pad.dart';
import 'package:notes/editor.dart';
import 'package:notes/local_tile_cache.dart';
import 'package:notes/model.dart';
import 'package:notes/stationery_cover.dart';

void main(){
  test('legacy and new notes and boards default to journal without a migration',(){
    final note=newNote(folder:'',handwritten:true),board=newBoard();
    expect(coverStyleOf(note),CoverStyle.journal);
    expect(coverStyleOf(board),CoverStyle.journal);
    note.remove('coverStyle');board.remove('coverStyle');
    expect(coverStyleOf(note),CoverStyle.journal);
    expect(coverStyleOf(board),CoverStyle.journal);
    expect(coverStyleOf({...note,'coverStyle':'future-style'}),CoverStyle.journal);
    expect(coverStyleLabel(CoverStyle.journal,true),'Studio portfolio');
  });
  test('cover style and custom palette choice survive note and board reload',() async {
    final dir=Directory.systemTemp.createTempSync('notes-stationery46');
    try{
      final file=File('${dir.path}/vault.json'),v=Vault(file);
      final note=newNote(folder:'',handwritten:false)..['coverStyle']='spiral'..['cover']=0xff35554d..['coverCustom']=true;
      final board=newBoard()..['coverStyle']='hardcover'..['cover']=0xff647fa8..['coverCustom']=true;
      v.save(note);v.save(board);
      final reload=Vault(file)..load();
      expect(coverStyleOf(reload.records[note['id']]!),CoverStyle.spiral);
      expect(coverStyleOf(reload.records[board['id']]!),CoverStyle.hardcover);
      expect(stationeryColor(reload.records[board['id']]!,0xffeab308),const Color(0xff647fa8));
      await Future<void>.delayed(Duration.zero);
    }finally{dir.deleteSync(recursive:true);}
  });
  testWidgets('portrait notebook and square static portfolio fit the same grid cells',(tester)async{
    await tester.pumpWidget(const MaterialApp(home:Scaffold(body:Row(children:[
      SizedBox(width:180,height:210,child:StationeryCover(title:'Personal',color:Color(0xff526d60),style:CoverStyle.journal)),
      SizedBox(width:180,height:210,child:StationeryCover(title:'Project ideas',color:Color(0xff526d60),style:CoverStyle.journal,board:true)),
    ]))));
    expect(find.text('NOTEBOOK'),findsOneWidget);expect(find.text('Personal'),findsOneWidget);expect(find.text('Project ideas'),findsOneWidget);
    expect(find.byWidgetPredicate((w)=>w is SizedBox&&w.width==120&&w.height==164),findsOneWidget);
    expect(find.byWidgetPredicate((w)=>w is SizedBox&&w.width==164&&w.height==164),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
  testWidgets('cover labels fit long titles and large system text in every style', (tester) async {
    const title = 'A very long title for a project or notebook';
    for (final style in CoverStyle.values) {
      for (final scale in [1.0, 1.5, 2.0]) {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Row(children: [
            SizedBox(width: 180, height: 210, child: StationeryCover(title: title, color: Colors.green, style: style)),
            SizedBox(width: 180, height: 210, child: StationeryCover(title: title, color: Colors.green, style: style, board: true)),
            SizedBox(width: 42, height: 48, child: StationeryCover(title: title, color: Colors.green, style: style, folder: true)),
          ]),
        ))));
        expect(find.text(title), findsNWidgets(3));
        expect(tester.takeException(), isNull, reason: '$style at text scale $scale');
      }
    }
  });
  testWidgets('shared cover settings can select a board style and color',(tester)async{
    ({CoverStyle style,int color,bool custom})? result;
    final record=newBoard()..['title']='Project ideas';
    await tester.pumpWidget(MaterialApp(home:Builder(builder:(context)=>Scaffold(body:TextButton(onPressed:()async{result=await showStationerySettings(context,record:record,accent:0xffeab308,palette:[0xff35554d,0xff647fa8]);},child:const Text('Open settings'))))));
    await tester.tap(find.text('Open settings'));await tester.pumpAndSettle();
    await tester.tap(find.text('Spiral sketchboard'));await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey(0xff35554d)));await tester.tap(find.byKey(const ValueKey(0xff35554d)));await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));await tester.pumpAndSettle();
    expect(result?.style,CoverStyle.spiral);expect(result?.color,0xff35554d);expect(result?.custom,isTrue);
    expect(record['coverStyle'],'journal');
  });
  test('overview follows orientation, independent of the precision mapping',(){
    expect(easyWritingOverviewZoom(1,orientation:Orientation.landscape),.65);expect(easyWritingOverviewZoom(1.5,orientation:Orientation.landscape),closeTo(.975,1e-9));
    expect(easyWritingOverviewZoom(1,orientation:Orientation.portrait),1);expect(easyWritingOverviewZoom(1.5,orientation:Orientation.portrait),1.5);
    final mapped=easyWritingMapStroke(points:[const Offset(40,20)],pressures:[.5],anchor:const Offset(20,30),magnification:4,pageWidth:400,pageHeight:760);
    expect(mapped,[[.075,35.0,.5]]);
  });
  test('hard graphite shared scalar contract is thin, fine and bounded',(){
    expect(BrushMath.pencilHardWidth(10,.5,true),closeTo(2.665,1e-6));
    expect(BrushMath.pencilHardWidth(10,.08,true),lessThan(BrushMath.pencilHardWidth(10,.8,true)));
    expect(BrushMath.pencilGrainCount(10,2),72);
    expect(BrushMath.pencilGrainCount(500,100),240);
    expect(BrushMath.pencilGrainAlpha(.5,.5),closeTo(.364,1e-6));
    expect(BrushMath.pencilGrainDiameter(.5),closeTo(.31,1e-6));
  });
  test('opening prepares only neighboring pages, retains editable bounds and invalidates old digests',(){
    final note=newNote(folder:'',handwritten:true)..['pages']=List.generate(5,(_)=>newPage());
    for(final page in note['pages'] as List){page['ink']=[{'tool':'pen','color':0xff202020,'width':2.0,'points':[[.1,12,.5],[.2,24,.8]]}];}
    final prepared=prepareNoteOpening(note,activePage:2),editable=prepared['note'] as Json;
    final warm=prepared['inkWarm'] as List;
    expect(warm.map((r)=>r[0]),[2,3,1]);
    final stroke=editable['pages'][2]['ink'][0] as Map;
    InkPainter.seedPreparedBounds(editable,warm);
    expect(InkPainter.strokeBounds(stroke),const Rect.fromLTRB(.1,12,.2,24));
    final digest=InkPainter.strokeDigest(stroke);expect(digest,tileDigest(stroke));
    stroke['points']=[[.2,10,.5],[.4,30,.7]];InkPainter.invalidate([stroke]);
    expect(InkPainter.strokeDigest(stroke),isNot(digest));
    expect(InkPainter.strokeBounds(stroke),const Rect.fromLTRB(.2,10,.4,30));
    InkPainter.clearCache();
  });
  testWidgets('tile persistence skips active interaction and duplicate cache writes',(tester)async{
    await tester.runAsync(()async{
      final dir=Directory.systemTemp.createTempSync('notes-tile46');
      final cache=LocalTileCache(directory:()async=>dir);
      final recorder=ui.PictureRecorder();Canvas(recorder).drawRect(const Rect.fromLTWH(0,0,8,8),Paint()..color=Colors.black);
      final picture=recorder.endRecording(),image=await picture.toImage(8,8);picture.dispose();
      try{
        final key=tileDigest('tile');await cache.write(key,image,canWrite:()=>false);expect(cache.writes,0);
        await cache.write(key,image,canWrite:()=>true);expect(cache.writes,1);
        await cache.write(key,image,canWrite:()=>true);expect(cache.writes,1);
        expect(await cache.read(key,8,8,canRead:()=>false),isNull);expect(cache.misses,0);
        final restored=await cache.read(key,8,8,canRead:()=>true);expect(restored,isNotNull);restored?.dispose();expect(cache.hits,1);
      }finally{image.dispose();dir.deleteSync(recursive:true);}
    });
  });
}
