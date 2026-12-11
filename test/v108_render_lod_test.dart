import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:notes/editor.dart' show CompletedInkLayer, InkPainter;
import 'package:notes/render_lod.dart';

void main(){
  test('full resolution is preserved at writing and high zoom',(){
    final pts=List.generate(200,(i)=>Offset(i*.2,10));
    for(final scale in [1.0,2.0,4.0,6.0]){
      expect(RenderLod.tier(scale),0);
      expect(RenderLod.samples(pts,const [],4,RenderLod.tier(scale),3),List.generate(200,(i)=>i));
    }
  });
  test('overview removes redundant samples but retains endpoints and pressure peaks',(){
    final pts=List.generate(129,(i)=>Offset(i.toDouble(),0));
    final pressure=List<double>.filled(129,.1)..[17]=1;
    final selected=RenderLod.samples(pts,pressure,4,3,3);
    expect(selected.first,0);expect(selected.last,128);
    expect(selected,contains(17));expect(selected.length,lessThan(40));
    expect(pressure[17],1);expect(pts.length,129);
  });
  test('overview preserves a sharp change in direction',(){
    final pts=[const Offset(0,0),const Offset(10,0),const Offset(10,10)];
    expect(RenderLod.samples(pts,const [],2,3,3),[0,1,2]);
  });
  testWidgets('dense pencil page retains its layers at high zoom and after appending ink',(tester)async{
    final strokes=<Map<String,dynamic>>[for(var n=0;n<32;n++){
      'tool':'pencil','color':0xff202020,'width':3.0,'pressureWidth':true,
      'points':[for(var i=0;i<20;i++)[.05+i*.045,25.0+n*6,(i%9+1)/10]],
    }];
    Widget page(List<dynamic> ink,double scale)=>MaterialApp(home:Center(child:SizedBox(width:320,height:256,
      child:CompletedInkLayer(strokes:ink,dark:false,scale:scale))));
    await tester.pumpWidget(page(strokes,4));
    expect(tester.takeException(),isNull);
    expect(find.byWidgetPredicate((w)=>w is CustomPaint&&w.painter!=null),findsWidgets);
    await tester.pumpWidget(page([...strokes,{...strokes.first,'points':[[.1,230.0,.2],[.8,240.0,.9]]}],4));
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(page(strokes,.3));
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox());
    InkPainter.clearCache();
  });
}
