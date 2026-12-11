import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/editor.dart';

Future<List<int>> renderInk(Map<String,dynamic> stroke, {required bool live}) async {
  final recorder=ui.PictureRecorder();
  final canvas=Canvas(recorder, const Rect.fromLTWH(0,0,240,160));
  final cache=LiveInkCache();
  if(live){cache.paint(canvas,const Size(240,160),stroke,false);}
  else{InkPainter([stroke],dark:false).paint(canvas,const Size(240,160));}
  final picture=recorder.endRecording();
  final image=await picture.toImage(240,160);
  final bytes=(await image.toByteData())!.buffer.asUint8List().toList();
  image.dispose();picture.dispose();cache.clear();InkPainter.clearCache();
  return bytes;
}
void main(){
  test('pressure width remains monotonic and bounded',(){
    expect(pressureWidth(.08),closeTo(.31,.0001));
    expect(pressureWidth(1),1);
    expect(pressureWidth(.2),lessThan(pressureWidth(.8)));
  });
  for(final tool in ['pen','fountain','calligraphy','pencil']){
    testWidgets('$tool live and completed Flutter stroke agree',(tester) async {
      final stroke=<String,dynamic>{'tool':tool,'width':4.0,'color':0xff202020,
        'pressureWidth':true,'opacity':1.0,'smooth':.65,
        'points':[for(int i=0;i<35;i++)[.1+i*.02,30.0+i%7,(i%9+1)/10]]};
      await tester.runAsync(() async {
        final live=await renderInk(stroke,live:true);
        final dry=await renderInk(stroke,live:false);
        expect(live,orderedEquals(dry));
      });
    });
  }
}
