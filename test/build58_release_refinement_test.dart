import 'dart:io';
import 'package:flutter/material.dart';
import 'package:notes/shared_pen_toolbar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/attachment_layout.dart';
import 'package:notes/change_ink_style.dart';
import 'package:notes/editor.dart' show InkPainter;
import 'package:notes/model.dart';
import 'package:notes/page_flow.dart';
import 'package:notes/paper_resize.dart';
import 'package:notes/responsive_layout.dart';
import 'package:notes/spatial_editor.dart';

void main() {
  test('swept style hit testing crosses sparse samples and dots', () {
    expect(inkSegmentsTouch(const Offset(0, 0), const Offset(100, 100),
        const Offset(0, 100), const Offset(100, 0), 1), isTrue);
    expect(inkPathTouched([const Offset(50, 53)], const Offset(0, 50),
        const Offset(100, 50), 4), isTrue);
    expect(inkSegmentsTouch(const Offset(0, 0), const Offset(100, 0),
        const Offset(0, 20), const Offset(100, 20), 5), isFalse);
  });
  test('style changes metadata without modifying geometry or pressure', () {
    final points = [[.1, 10.0, .2], [.4, 30.0, .9]];
    final old = {'tool':'pencil', 'color':0xff000000, 'width':2.0,
      'opacity':.65, 'highlight':false, 'points':points};
    final next = restyleNoteStroke(old, 0xffdcb12c, 5, 'keep');
    expect(next['points'], same(points));
    expect(next['tool'], 'pencil');
    expect(next['opacity'], .65);
    expect(old['color'], 0xff000000);
    expect(restyleNoteStroke(next, 0xffdcb12c, 9, 'highlighter')['highlight'], isTrue);
    expect(restyleNoteStroke(next, 0xffdcb12c, 900, 'pen')['width'], 24);
    final page = newPage()..['ink'] = [old];
    final history = DocumentTimeline([page], 0);
    page['ink'] = [next]; history.record([page], 0);
    expect(history.step(redo:false)!.$1.single['ink'].single['color'], 0xff000000);
    expect(history.canUndo, isFalse);
    expect(history.step(redo:true)!.$1.single['ink'].single['points'], points);
  });
  test('style broad phase limits candidates to the swept region', () {
    final strokes = [
      {'points':[[.1, 20.0, .5],[.3, 30.0, .8]],'width':3.0},
      {'points':[[.1, 1300.0, .5],[.3, 1310.0, .8]],'width':3.0}
    ];
    final index = StyleStrokeIndex(strokes, 400, InkPainter.strokeBounds);
    expect(index.query(const Rect.fromLTWH(10, 0, 150, 100)), [0]);
    expect(index.query(const Rect.fromLTWH(10, 1200, 150, 200)), [1]);
  });
  testWidgets('Long paper reclaims empty space but preserves ink and rotated attachments', (tester) async {
    final page = newPage(paperWidth:400,paperMode:'long')..['height']=2200.0;
    const style=TextStyle(fontSize:16);
    double minimum()=>minimumLongPaperHeight(page,style,TextDirection.ltr);
    final empty=minimum();expect(empty, closeTo(letterPageHeight(400),1));
    page['ink']=[{'width':4.0,'points':[[.1,900.0,.5],[.3,930.0,.8]]}];
    final inkHeight=minimum();expect(inkHeight, greaterThan(930));
    expect(boundedLongPaperHeight(200,inkHeight,2200),inkHeight);
    expect(boundedLongPaperHeight(2400,inkHeight,2200),2400);
    page['delta']=insertAttachmentBlock(page['delta'] as List,'photo',0);
    page['images']=[{'id':'photo','w':.5,'h':150.0,'spatialY':1200.0,'anchorMode':'floating','angle':.4}];
    expect(minimum(),greaterThan(1350));
    page['images']=[];page['delta']=[{'insert':'\n'}];page['ink']=[];
    expect(minimum(),empty);
  });
  testWidgets('attachment insertion keeps final numbered item caret and formatting', (tester) async {
    final before=[{'insert':'First'},{'insert':'\n','attributes':{'list':'ordered'}},
      {'insert':'Final item'},{'insert':'\n','attributes':{'list':'ordered'}}];
    final offset=deltaLayoutText(before).length-1;
    final after=insertAttachmentBlock(before,'photo',offset);
    final mapped=caretAfterAttachmentInsertion(before,after,offset);
    expect(mapped,offset+2);
    expect(deltaLayoutText(after).substring(mapped-10,mapped),'Final item');
    final layout=SpatialTextLayout(after,const TextStyle(fontSize:16),TextDirection.ltr);
    try {
      layout.layout(300,[const Rect.fromLTWH(180,30,120,100)],maxHeight:900);
      final last=layout.fragments.lastWhere((f)=>f.end==mapped);
      expect(layout.hit(last.bounds.center),inInclusiveRange(last.start,last.end));
      expect(layout.trailingOrdered,2);
    } finally {layout.dispose();}
  });
  test('tablet and desktop adapt independently of phone orientation', () {
    expect(LunaLayoutSpec.resolve(const Size(850,400),TargetPlatform.android).kind,LunaLayout.phone);
    final tablet=LunaLayoutSpec.resolve(const Size(752,1100),TargetPlatform.android);
    expect(tablet.kind,LunaLayout.tablet);expect(tablet.wide,isTrue);
    expect(tablet.libraryInset,24);
    expect(LunaLayoutSpec.resolve(const Size(580,900),TargetPlatform.android).wide,isFalse);
    expect(LunaLayoutSpec.resolve(const Size(580,900),TargetPlatform.windows).kind,LunaLayout.desktop);
  });
  testWidgets('Change Style stays in utility group and popup reverses on rapid taps', (tester) async {
    final dir=Directory.systemTemp.createTempSync('notes58-style');
    final vault=Vault(File('${dir.path}/vault.json'))..blur=0;
    tester.view.physicalSize=const Size(840,900);tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
    var active='pen',board=false;
    late StateSetter update;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:StatefulBuilder(builder:(context,setState){
      update=setState;return FloatingLunaPenTray(builder:(move)=>LunaPenTray(vault:vault,activeTool:active,boardStyleSlot:board,onMove:move,onChanged:(tool,_,__,___)=>setState(()=>active=tool),onMinimize:(){},trailingTools:const SizedBox(width:120,height:76)));
    }))));
    await tester.pumpAndSettle();
    final style=find.byTooltip('Change Style'),eraser=find.byTooltip('Eraser');
    expect(tester.getCenter(style).dx,greaterThan(tester.getCenter(eraser).dx));
    await tester.tap(style);await tester.pumpAndSettle();expect(active,changeStyleTool);
    expect(find.text('Change Style'),findsNothing);
    await tester.tap(style);await tester.pump();await tester.pump(const Duration(milliseconds:100));
    expect(find.text('Keep original brush'),findsOneWidget);
    await tester.tap(style);await tester.pump();await tester.pump(const Duration(milliseconds:60));
    await tester.tap(style);await tester.pumpAndSettle();expect(find.text('Change Style'),findsOneWidget);
    await tester.tap(style);await tester.pumpAndSettle();expect(find.text('Change Style'),findsNothing);
    update(()=>board=true);await tester.pumpAndSettle();
    expect(tester.getCenter(style).dx,greaterThan(tester.getCenter(eraser).dx));
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox.shrink());await tester.pump();vault.dispose();dir.deleteSync(recursive:true);
  });

  testWidgets('unused pen popup controller disposes safely', (tester) async {
    final dir = Directory.systemTemp.createTempSync('notes58-unused-popup');
    final vault = Vault(File('${dir.path}/vault.json'))..blur = 0;
    try {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
        child: LunaPenTray(vault: vault, onChanged: (_, __, ___, ____) {},
          onMinimize: () {})))));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      vault.dispose();
      dir.deleteSync(recursive: true);
    }
  });

}
