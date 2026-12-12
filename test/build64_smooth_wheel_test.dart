import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/smooth_wheel.dart';
import 'package:notes/editor.dart' show DocumentScrollController,anchoredDocumentOffset;

PointerScrollEvent wheel(Offset at,Offset delta,{PointerDeviceKind kind=PointerDeviceKind.mouse})=>PointerScrollEvent(position:at,scrollDelta:delta,kind:kind);
VoidCallback? route(WidgetTester tester,Offset at,Offset delta){
  final hits=HitTestResult();tester.binding.hitTestInView(hits,at,tester.view.viewId);
  return LunaWheelRouter.action(PointerScrollEvent(viewId:tester.view.viewId,position:at,scrollDelta:delta,kind:PointerDeviceKind.mouse),hits);
}
void main(){
  setUp(()=>LunaWheelInput.physicalNotch=100);
  tearDown(()=>LunaWheelInput.physicalNotch=null);
  test('discrete signals exclude trackpad, small and diagonal movement',(){
    expect(discreteWheel(wheel(Offset.zero,const Offset(0,100)),physicalNotch:100,devicePixelRatio:1),isTrue);
    expect(discreteWheel(wheel(Offset.zero,const Offset(100,0)),physicalNotch:100,devicePixelRatio:1),isTrue);
    expect(discreteWheel(wheel(Offset.zero,const Offset(0,100),kind:PointerDeviceKind.trackpad)),isFalse);
    expect(discreteWheel(wheel(Offset.zero,const Offset(0,8)),physicalNotch:100,devicePixelRatio:1),isFalse);
    expect(discreteWheel(wheel(Offset.zero,const Offset(0,25)),physicalNotch:100,devicePixelRatio:1),isFalse);
    expect(discreteWheel(wheel(Offset.zero,const Offset(0,50)),physicalNotch:100,devicePixelRatio:2),isTrue);
    expect(discreteWheel(wheel(Offset.zero,const Offset(32,60))),isFalse);
  });
  test('target accumulates, bounds backlog and reverses from the visible position',(){
    final axis=WheelAxisTarget(0);axis.add(0,100,0,500,300);axis.add(0,100,0,500,300);
    expect(axis.target,200);axis.add(0,1000,0,500,300);expect(axis.target,300);
    final mid=axis.advance(0,.05,0,500);expect(mid,inExclusiveRange(0,300));
    axis.add(mid,-50,0,500,300);expect(axis.target,closeTo(mid-50,.001));expect(axis.velocity,0);
    final next=axis.advance(mid,.01,0,500);expect(next,lessThan(mid));
    axis.add(next,-1000,0,500,300);expect(axis.target,0);
  });
  test('elapsed-time integration is consistent across display cadences',(){
    double simulate(int rate){final t=WheelAxisTarget(0)..add(0,200,0,1000,500);var x=0.0;for(var i=0;i<rate~/6;i++){x=t.advance(x,1/rate,0,1000);}return x;}
    expect(simulate(60),closeTo(simulate(180),.01));
    final t=WheelAxisTarget(90)..add(90,200,0,100,500);var x=90.0;
    for(var i=0;i<90;i++){final next=t.advance(x,1/180,0,100);expect(next,inInclusiveRange(x,100));x=next;}
    expect(x,100);
  });
  testWidgets('one activity accumulates signals and a direct correction cancels it',(tester)async{
    final c=DocumentScrollController();
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:ListView(controller:c,children:[for(var i=0;i<40;i++)const SizedBox(height:100)]))));
    LunaWheelMotion.controller(c,100,smooth:true);LunaWheelMotion.controller(c,100,smooth:true);
    expect(c.offset,0);await tester.pump();await tester.pump(const Duration(milliseconds:50));expect(c.offset,inExclusiveRange(0,200));
    await tester.pumpAndSettle();expect(c.offset,closeTo(200,.2));
    LunaWheelMotion.controller(c,200,smooth:true);await tester.pump();await tester.pump(const Duration(milliseconds:40));
    c.moveTo(30);await tester.pumpAndSettle();expect(c.offset,30);
    LunaWheelMotion.controller(c,200,smooth:true);await tester.pump();await tester.pump(const Duration(milliseconds:30));
    LunaWheelMotion.cancelAll();final held=c.offset;await tester.pumpAndSettle();expect(c.offset,held);
    await tester.pumpWidget(const SizedBox.shrink());c.dispose();
  });
  testWidgets('nested hit-test routing selects inner list then outer at boundary',(tester)async{
    tester.view.devicePixelRatio=1;addTearDown(tester.view.resetDevicePixelRatio);
    final inner=ScrollController(),outer=ScrollController();
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:LunaWheelRegion(controller:outer,child:ListView(controller:outer,children:[
      SizedBox(height:200,child:LunaWheelRegion(controller:inner,child:ListView(controller:inner,primary:false,children:[for(var i=0;i<10;i++)const SizedBox(height:100)]))),
      const SizedBox(height:1800),
    ])))));
    final at=const Offset(100,100);final callback=route(tester,at,const Offset(0,100));expect(callback,isNotNull);callback!();await tester.pumpAndSettle();expect(inner.offset,closeTo(100,.2));expect(outer.offset,0);
    inner.jumpTo(inner.position.maxScrollExtent);await tester.pump();final parent=route(tester,at,const Offset(0,100));expect(parent,isNotNull);parent!();await tester.pumpAndSettle();expect(outer.offset,closeTo(100,.2));
    await tester.pumpWidget(const SizedBox.shrink());inner.dispose();outer.dispose();
  });
  testWidgets('explicit editor handler takes priority over nested scroll and locked tools bypass smoothing',(tester)async{
    tester.view.devicePixelRatio=1;addTearDown(tester.view.resetDevicePixelRatio);
    final c=ScrollController();var calls=0;bool blocked=false;
    Widget tree()=>MaterialApp(home:Scaffold(body:LunaWheelRegion(blockSmooth:blocked,onWheel:blocked?null:(_)=>()=>calls++,child:LunaWheelRegion(controller:c,child:ListView(controller:c,children:[const SizedBox(height:2000)])))));
    await tester.pumpWidget(tree());final at=const Offset(100,100);route(tester,at,const Offset(0,100))!();expect(calls,1);expect(c.offset,0);
    blocked=true;await tester.pumpWidget(tree());expect(route(tester,at,const Offset(0,100)),isNull);
    await tester.pumpWidget(const SizedBox.shrink());c.dispose();
  });
  testWidgets('board camera shares damped target and stops on cancellation',(tester)async{
    var origin=Offset.zero,settles=0;var allowed=true;
    final camera=LunaWheelCamera(read:()=>origin,write:(v)=>origin=v,allowed:()=>allowed,onSettled:()=>settles++);
    camera.add(const Offset(100,0));camera.add(const Offset(100,0));
    await tester.pump();await tester.pump(const Duration(milliseconds:30));expect(origin.dx,inExclusiveRange(0,200));
    await tester.pumpAndSettle();expect(origin,const Offset(200,0));expect(settles,1);
    camera.add(const Offset(-100,100));await tester.pump();await tester.pump(const Duration(milliseconds:30));allowed=false;
    await tester.pump();final held=origin;await tester.pumpAndSettle();expect(origin,held);camera.dispose();
  });
  test('zoom uses existing cursor anchored coordinate correction',(){
    const offset=Offset(40,120),focal=Offset(150,250);
    final corrected=anchoredDocumentOffset(offset,focal,focal,1,2,400,400);
    expect(corrected,offset+focal/2);
  });
}
