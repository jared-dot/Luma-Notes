import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/easy_writing_pad.dart';
import 'package:notes/sync.dart';
import 'package:notes/spatial_editor.dart';

void main(){
  test('only two absent or deleted copies reconcile automatically',(){
    final deleted={'deleted':true}; final live={'deleted':false};
    expect(bothDeleted(deleted,deleted),isTrue);
    expect(bothDeleted(deleted,null),isTrue);
    expect(bothDeleted(null,deleted),isTrue);
    expect(bothDeleted(null,null),isTrue);
    expect(bothDeleted(deleted,live),isFalse);
    expect(bothDeleted(null,live),isFalse);
    expect(bothDeleted(live,deleted),isFalse);
    expect(bothDeleted(live,null),isFalse);
    expect(bothDeleted(deleted,{'rev':'unfetched'}),isFalse);
  });
  test('bounded writing window retains fixed aspect at high density',(){
    for(final dpr in [1.0,2.0,3.5]){
      final s=easyWritingAspectSize(1300,const Size(1000,400),dpr);
      expect(s.width/s.height,closeTo(3,1e-8));
      expect(s.width,lessThanOrEqualTo(1000));
      expect(s.height,lessThanOrEqualTo(400));
      expect(s.width*s.height*dpr*dpr,lessThanOrEqualTo(2000000.01));
    }
  });
  test('resizing target changes scale without resizing panel',(){
    const panel=Size(600,200),anchor=Offset(100,200);
    List<List<double>> sample(double targetWidth)=>easyWritingMapStroke(points:[panel.center(Offset.zero)],pressures:const [.5],anchor:anchor,magnification:panel.width/targetWidth,pageWidth:800,pageHeight:1000);
    final a=sample(150).single,b=sample(300).single;
    expect(a[0],closeTo(175/800,1e-9));
    expect(b[0],closeTo(250/800,1e-9));
    expect(a[2],b[2]);
  });
  test('document text metrics independent of theme color',(){
    final light=documentTextStyle(Colors.black),dark=documentTextStyle(Colors.white);
    expect(light.copyWith(color:Colors.white),dark);
    expect(light.fontSize,16);
  });
  testWidgets('pad eraser processes samples before pointer lift',(tester) async {
    final erased=<Offset>[];var committed=0;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Center(child:SizedBox(width:340,height:180,child:EasyWritingPad(
      color:Colors.black,width:4,magnification:3,anchor:Offset.zero,pageSize:const Size(600,1000),isEraser:true,allowFinger:true,
      onStroke:(_,__,___)=>committed++,onEraseSample:erased.add,onMoveWindow:(_){},onResizeWindow:(_){},onMoveTarget:(_){},
    ))))));
    final point=tester.getCenter(find.byKey(const ValueKey('easy-writing-pad-input')));
    final gesture=await tester.startGesture(point);
    await gesture.moveBy(const Offset(25,0));await tester.pump();
    expect(erased.length,greaterThanOrEqualTo(2));expect(committed,0);
    await gesture.up();await tester.pump();expect(committed,0);
  });
}
