import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/page_flow.dart';
import 'package:notes/settled_tiles.dart';

Map<String,dynamic> stroke(double y)=>{'tool':'pen','width':2.0,'points':[[.1,y,.5],[.2,y+4,.5]]};
Map<String,dynamic> page()=>{'height':760.0,'ink':<dynamic>[],'delta':[{'insert':'\n'}]};
void main(){
  test('rapid appended ink and erase undo and redo retain all intermediate states',(){
    final p=page(),pages=[p];final timeline=DocumentTimeline(pages,0);
    final ink=p['ink'] as List;
    ink.add(stroke(10));timeline.recordInkAppend(pages,0);
    ink.add(stroke(20));timeline.recordInkAppend(pages,0);
    ink.removeAt(0);timeline.record(pages,0);
    timeline.record(pages,0); // identical document is not a new transaction
    List entries(bool redo)=>(timeline.step(redo:redo)!.$1.single as Map)['ink'] as List;
    expect(entries(false),[stroke(10),stroke(20)]);
    expect(entries(false),[stroke(10)]);
    expect(entries(false),isEmpty);expect(timeline.canUndo,isFalse);
    expect(entries(true),[stroke(10)]);
    expect(entries(true),[stroke(10),stroke(20)]);
    expect(entries(true),[stroke(20)]);expect(timeline.canRedo,isFalse);
  });
  test('append transaction does not discard changed non-ink page metadata',(){
    final p=page(),pages=[p];final timeline=DocumentTimeline(pages,0);
    (p['ink'] as List).add(stroke(10));p['height']=800.0;timeline.recordInkAppend(pages,0);
    expect((timeline.step(redo:false)!.$1.single as Map)['height'],760.0);
    expect((timeline.step(redo:true)!.$1.single as Map)['height'],800.0);
  });
  test('physical-pixel texture budgets remain bounded',(){
    expect(SettledTiles.memoryBudgetFor(const Size(200,200)),32*1024*1024);
    expect(SettledTiles.memoryBudgetFor(const Size(2000,2000)),64000000);
    expect(SettledTiles.memoryBudgetFor(const Size(10000,10000)),96*1024*1024);
  });
  testWidgets('cached parent and cropped child retain appended vector delta',(tester) async {
    await tester.runAsync(() async {
      final scene=Object();const world=Rect.fromLTWH(0,0,32,32);
      final rec=ui.PictureRecorder();Canvas(rec).drawRect(const Rect.fromLTWH(4,4,8,8),Paint()..color=Colors.black);
      final picture=rec.endRecording(),image=await picture.toImage(36,36);picture.dispose();
      try{
        SettledTiles.debugRegisterPreview(image,scene,world);
        SettledTiles.appendPreviewRegion(scene,const Rect.fromLTWH(20,4,6,6),(c)=>c.drawRect(const Rect.fromLTWH(20,4,6,6),Paint()..color=const Color(0x80ff0000)));
        Future<List<int>> pixel(Rect view,int x,int y) async {
          final r=ui.PictureRecorder();SettledTiles.debugPaintHierarchy(Canvas(r),scene,view);
          final pic=r.endRecording(),out=await pic.toImage(view.width.toInt(),view.height.toInt());pic.dispose();
          try{final data=(await out.toByteData(format:ui.ImageByteFormat.rawRgba))!;final i=(y*out.width+x)*4;return [for(var j=0;j<4;j++)data.getUint8(i+j)];}finally{out.dispose();}
        }
        expect(await pixel(world,5,5),[0,0,0,255]);
        expect((await pixel(world,22,6))[3],128);
        expect((await pixel(const Rect.fromLTWH(16,0,16,16),6,6))[3],128);
      }finally{SettledTiles.debugForgetPreview(image);image.dispose();}
    });
  });
}
