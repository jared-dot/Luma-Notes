import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/attachment_layout.dart';

Map<String,dynamic> anchor(String id)=>{'insert':{'custom':jsonEncode({'luna-element':id})}};
void main(){
  test('consecutive embeds share a band but paragraphs remain untouched',(){
    final delta=[{'insert':'Title\n','attributes':{'bold':true}},anchor('a'),{'insert':'\n'},anchor('b'),{'insert':'\nA paragraph\n'},anchor('c'),{'insert':'\n\n'},anchor('d'),{'insert':'\n'}];
    final original=jsonEncode(delta);
    expect(attachmentBands(delta),[['a','b'],['c'],['d']]);
    expect(attachmentBandFor(delta,'b'),['a','b']);
    expect(jsonEncode(delta),original);
    expect(attachmentBands(removeAttachmentBlock(delta,'a')), [['b'],['c'],['d']]);
  });
  test('two centered elements fit in the same row',(){
    final rects=packAttachmentBand(300,[const Size(140,90),const Size(140,120)],[.5,.5]);
    expect(rects[0].top,0);expect(rects[1].top,0);expect(rects[0].overlaps(rects[1]),false);
  });
  test('preferred edges and actual rotated heights are respected',(){
    final rects=packAttachmentBand(400,[rotatedAttachmentSize(const Size(150,100),math.pi/2),const Size(160,90),const Size(400,60)],[1,0,.5]);
    expect(rects.first.right,400);expect(rects[1].left,0);expect(rects[1].top,0);
    expect(rects[2].top,greaterThanOrEqualTo(150));
  });
  test('multiple dimensions always fit without collision',(){
    final rng=math.Random(42);
    for(var run=0;run<80;run++){
      final sizes=List.generate(12,(_)=>Size(20+rng.nextDouble()*280,20+rng.nextDouble()*220));
      final rects=packAttachmentBand(300,sizes,List.generate(sizes.length,(_)=>rng.nextDouble()));
      for(var i=0;i<rects.length;i++){
        final r=rects[i];expect(r.left,greaterThanOrEqualTo(-.00001));expect(r.right,lessThanOrEqualTo(300.00001));
        for(var j=0;j<i;j++){expect(r.overlaps(rects[j]),false);}
      }
    }
  });
  testWidgets('real children reflow side by side, then below on resize',(tester)async{
    var width=110.0;var taps=0;late StateSetter change;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Align(alignment:Alignment.topLeft,child:SizedBox(width:300,child:StatefulBuilder(builder:(_,set){change=set;return Column(children:[AttachmentBand(preferred:const [0,1],children:[SizedBox(key:const ValueKey('a'),width:width,height:80,child:GestureDetector(behavior:HitTestBehavior.opaque,onTap:()=>taps++)),const SizedBox(key:ValueKey('b'),width:130,height:120)]),const Text('After',key:ValueKey('after'))]);}))))));
    final a=find.byKey(const ValueKey('a')),b=find.byKey(const ValueKey('b')),after=find.byKey(const ValueKey('after'));
    expect(tester.getTopLeft(a).dy,tester.getTopLeft(b).dy);
    await tester.tap(a);expect(taps,1);
    change(()=>width=200);await tester.pump();
    expect(tester.getTopLeft(b).dy,greaterThanOrEqualTo(tester.getBottomLeft(a).dy));
    expect(tester.getTopLeft(after).dy,greaterThanOrEqualTo(tester.getBottomLeft(b).dy));
  });
}
