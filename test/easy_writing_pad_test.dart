import 'dart:ui';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:notes/easy_writing_pad.dart';

void main() {
  test('precision window is bounded by viewport and physical pixel budget', () {
    final size=easyWritingBoundedSize(const Size(1200,900),const Size(800,400),3);
    expect(size.width,lessThanOrEqualTo(800));
    expect(size.height,lessThanOrEqualTo(400));
    expect(size.width*size.height*9,lessThanOrEqualTo(2000000.001));
    expect(easyWritingBoundedSize(const Size(20,10),const Size(800,400),1),const Size(160,80));
  });
  test('fixed four-times fit-width mapping preserves document geometry', () {
    const fittedScale=.5;
    final mapped=easyWritingMapStroke(points:const [Offset(40,20)],pressures:const [.6],anchor:const Offset(20,40),magnification:4*fittedScale,pageWidth:720,pageHeight:1000);
    expect(mapped.single[0],closeTo(40/720,1e-9));
    expect(mapped.single[1],closeTo(50,1e-9));
    expect(mapped.single[2],closeTo(.6,1e-9));
  });
  test('magnified input maps to document vector coordinates', () {
    final samples=easyWritingMapStroke(
      points:const [Offset(0,0), Offset(100,50), Offset(200,80)],
      pressures:const [.25,.7,1],
      anchor:const Offset(90,120), magnification:2.5,
      pageWidth:500,pageHeight:1000);
    expect(samples,hasLength(3));
    expect(samples[0][0],closeTo(.18,1e-9));
    expect(samples[0][1],closeTo(120,1e-9));
    expect(samples[0][2],closeTo(.25,1e-9));
    expect(samples[1][0],closeTo(.26,1e-9));
    expect(samples[1][1],closeTo(140,1e-9));
    expect(samples[1][2],closeTo(.7,1e-9));
    expect(samples[2][0],closeTo(.34,1e-9));
    expect(samples[2][1],closeTo(152,1e-9));
  });

  test('target movement changes coordinates without changing stored pressure', () {
    final before=easyWritingMapStroke(
      points:const [Offset(40,20)],pressures:const [.4],
      anchor:const Offset(10,10),magnification:2,
      pageWidth:200,pageHeight:400);
    final after=easyWritingMapStroke(
      points:const [Offset(40,20)],pressures:const [.4],
      anchor:const Offset(50,30),magnification:2,
      pageWidth:200,pageHeight:400);
    expect(after.single[0]-before.single[0],closeTo(.2,1e-9));
    expect(after.single[1]-before.single[1],closeTo(20,1e-9));
    expect(after.single[2],before.single[2]);
  });

  test('page edges and pressure input are bounded safely', () {
    final mapped=easyWritingMapStroke(
      points:const [Offset(-900,-900),Offset(1000,500)],
      pressures:const [-2,double.infinity],
      anchor:const Offset(20,20),magnification:4,
      pageWidth:200,pageHeight:120);
    expect(mapped.first[0],0);
    expect(mapped.first[1],0);
    expect(mapped.first[2],closeTo(.08,1e-9));
    expect(mapped.last[0],1);
    expect(mapped.last[1],120);
    expect(mapped.last[2],1);
    expect(easyWritingMapStroke(points:const [Offset(1,1)],pressures:const [],
      anchor:Offset.zero,magnification:0,pageWidth:200,pageHeight:120),isEmpty);
  });
  testWidgets('stylus writes in pad while finger remains navigation-only', (tester) async {
    final writes=<List<Offset>>[];
    var target=Offset.zero;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Center(
      child:SizedBox(width:340,height:275,child:EasyWritingPad(
        color:Colors.black,width:2.5,magnification:2.5,
        anchor:const Offset(30,80),pageSize:const Size(600,1300),
        onStroke:(points,pressure,size)=>writes.add(points),
        onClose:(){},onMoveWindow:(_){},onResizeWindow:(_){},
        onMoveTarget:(delta)=>target+=delta,onMagnificationChanged:(_){},
      ))))));
    final field=find.byKey(const ValueKey('easy-writing-pad-input'));
    expect(field,findsOneWidget);
    final center=tester.getCenter(field);
    final finger=await tester.startGesture(center, pointer:3);
    await finger.moveBy(const Offset(25,3));await tester.pump();
    await finger.up();await tester.pump();
    expect(writes,isEmpty);
    expect(target.dx,closeTo(-10,1e-5));
    expect(target.dy,closeTo(-1.2,1e-5));
    final afterFingerPan=target;
    final pen=await tester.startGesture(center,pointer:4,kind:PointerDeviceKind.stylus);
    await pen.moveBy(const Offset(35,4));await tester.pump();
    await pen.up();await tester.pump();
    expect(writes,hasLength(1));
    expect(writes.single.length,greaterThanOrEqualTo(2));
    expect(target,afterFingerPan); // Stylus input must not pan the target.
    await tester.tap(find.byTooltip('Move writing area right'));
    await tester.pump();
    expect(target-afterFingerPan,const Offset(32,0));
    expect(target.dx,closeTo(22,1e-5));
  });
  testWidgets('both writing windows can be positioned without creating ink', (tester) async {
    var windowShift=Offset.zero;
    var resizeChange=Offset.zero;
    final writes=<List<Offset>>[];
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Center(
      child:SizedBox(width:340,height:275,child:EasyWritingPad(
        color:Colors.black,width:3,magnification:2.5,
        anchor:const Offset(30,80),pageSize:const Size(600,1300),
        onStroke:(points,pressure,size)=>writes.add(points),
        onClose:(){},
        onMoveWindow:(delta)=>windowShift+=delta,
        onResizeWindow:(delta)=>resizeChange+=delta,
        onMoveTarget:(_){},onMagnificationChanged:(_){},
      ))))));
    await tester.drag(find.byTooltip('Move writing pad'),const Offset(32,12));
    await tester.pump();
    expect(windowShift.dx,greaterThan(0));
    await tester.drag(find.byTooltip('Drag to resize the writing window'),
      const Offset(26,15));
    await tester.pump();
    expect(resizeChange.dx,greaterThan(0));
    expect(writes,isEmpty);
  });

  testWidgets('finger pans magnified page while stylus still writes', (tester) async {
    final writes=<List<Offset>>[];
    var move=Offset.zero;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Center(
      child:SizedBox(width:340,height:275,child:EasyWritingPad(
        color:Colors.black,width:3,magnification:2.5,
        anchor:const Offset(30,80),pageSize:const Size(600,1300),
        onStroke:(points,pressure,size)=>writes.add(points),
        onClose:(){},onMoveWindow:(_){},onResizeWindow:(_){},
        onMoveTarget:(delta)=>move+=delta,onMagnificationChanged:(_){},
      ))))));
    final center=tester.getCenter(find.byKey(const ValueKey('easy-writing-pad-input')));
    final touch=await tester.startGesture(center,pointer:71,kind:PointerDeviceKind.touch);
    await touch.moveBy(const Offset(50,10));await tester.pump();
    await touch.up();await tester.pump();
    expect(writes,isEmpty);
    expect(move.dx,closeTo(-20,1e-5));
    expect(move.dy,closeTo(-4,1e-5));
    final stylus=await tester.startGesture(center,pointer:72,kind:PointerDeviceKind.stylus);
    await stylus.moveBy(const Offset(18,3));await tester.pump();
    await stylus.up();await tester.pump();
    expect(writes,hasLength(1));
  });

  testWidgets('magnified view accepts rendered document and detail captures', (tester) async {
    final recorder=ui.PictureRecorder();
    final canvas=ui.Canvas(recorder);
    canvas.drawRect(const Rect.fromLTWH(0,0,220,120),ui.Paint()..color=Colors.white);
    canvas.drawRect(const Rect.fromLTWH(10,12,90,24),ui.Paint()..color=Colors.blue);
    canvas.drawRect(const Rect.fromLTWH(25,62,125,32),ui.Paint()..color=Colors.amber);
    final picture=recorder.endRecording();
    final img=await tester.runAsync(()=>picture.toImage(220,120));
    picture.dispose();
    expect(img,isNotNull);
    addTearDown(img!.dispose);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Center(
      child:SizedBox(width:320,height:260,child:EasyWritingPad(
        color:Colors.black,width:3,magnification:2.5,
        anchor:Offset.zero,pageSize:const Size(220,120),
        documentImage:img,detailImage:img,
        detailAnchor:Offset.zero,detailSourceSize:const Size(220,120),
        onStroke:(_,__,___){},onClose:(){},
        onMoveWindow:(_){},onResizeWindow:(_){},
        onMoveTarget:(_){},onMagnificationChanged:(_){},
      ))))));
    expect(find.byKey(const ValueKey('easy-writing-pad-input')),findsOneWidget);
    expect(tester.takeException(),isNull);
  });

}
