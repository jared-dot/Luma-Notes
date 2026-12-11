import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:notes/board_history.dart';
import 'package:notes/creative_board_model.dart';
import 'package:notes/render_bins.dart';
import 'package:notes/brush_math.dart';
import 'package:notes/page_flow.dart';
import 'package:notes/spatial_editor.dart';

CreativeCard ink(String id)=>CreativeCard(id,'Ink','Ink',const Rect.fromLTWH(10,10,20,20),points:[const Offset(.1,.1),const Offset(.9,.9)]);
void main(){
  test('board append erase and redo are atomic and scoped to the active board',(){
    final store=CreativeStore(),history=BoardHistory();
    final a=store.create('A'),b=store.create('B');
    final first=ink('first'),second=ink('second');
    a.cards.add(first);history.recordAppend(a.id,first);
    b.cards.add(second);history.recordAppend(b.id,second);
    final before=store.encode();a.remove({'first'});history.recordChange(a.id,before,store);
    expect(history.step(a.id,store,redo:false),isTrue);
    expect(store.board(a.id)!.cards.single.id,'first');
    expect(store.board(b.id)!.cards.single.id,'second');
    expect(history.step(a.id,store,redo:false),isTrue);
    expect(store.board(a.id)!.cards,isEmpty);
    expect(history.canUndo(a.id),isFalse);expect(history.canUndo(b.id),isTrue);
    expect(history.step(a.id,store,redo:true),isTrue);
    expect(history.step(a.id,store,redo:true),isTrue);
    expect(store.board(a.id)!.cards,isEmpty);
  });
  test('board no-op does not clear redo and a new edit does',(){
    final store=CreativeStore(),history=BoardHistory(),a=store.create('A');
    final c=ink('a');a.cards.add(c);history.recordAppend(a.id,c);
    expect(history.step(a.id,store,redo:false),isTrue);
    history.recordChange(a.id,store.encode(),store);
    expect(history.canRedo(a.id),isTrue);expect(history.canUndo(a.id),isFalse);
    final d=ink('b');a.cards.add(d);history.recordAppend(a.id,d);
    expect(history.canRedo(a.id),isFalse);
  });
  test('cross-board inverse refuses to destroy later edits',(){
    final store=CreativeStore(),history=BoardHistory(),a=store.create('A'),b=store.create('B');
    final before=store.encode();b.name='Moved';history.recordChange(a.id,before,store);
    b.name='Later edit';expect(history.step(a.id,store,redo:false),isFalse);
    expect(b.name,'Later edit');expect(history.canUndo(a.id),isTrue);
  });
  test('world bins retain unaffected cells across LOD and invalidate empty cells too',(){
    final bins=RenderBinCache<String>();const left=Rect.fromLTWH(0,0,64,64),right=Rect.fromLTWH(64,0,64,64),parent=Rect.fromLTWH(0,0,128,128);
    final a=bins.obtain(left,()=>['old']);final empty=bins.obtain(right,()=>[]);bins.obtain(parent,()=>['old']);
    expect(identical(a,bins.obtain(left,()=>throw StateError('unnecessary rebuild'))),isTrue);
    bins.invalidate(const Rect.fromLTWH(80,10,4,4));
    expect(identical(a,bins.obtain(left,()=>throw StateError('unnecessary rebuild'))),isTrue);
    expect(bins.obtain(right,()=>['new']),['new']);expect(empty,isEmpty);
    expect(bins.obtain(parent,()=>['old','new']),['old','new']);
  });
  test('Quill undo and redo delegate to the document transaction timeline',(){
    final page=<String,dynamic>{'height':760.0,'ink':<dynamic>[],'delta':[{'insert':'\n'}]};
    final pages=[page],timeline=DocumentTimeline(pages,0);
    final controller=SpatialQuillController(document:q.Document(),selection:const TextSelection.collapsed(offset:0));
    addTearDown(controller.dispose);
    page['delta']=[{'insert':'Typed\n'}];timeline.record(pages,0);
    (page['ink'] as List).add({'tool':'pen','points':[[.1,10,.5],[.2,20,.5]]});timeline.recordInkAppend(pages,0);
    List? restored;
    controller.documentCanUndo=()=>timeline.canUndo;controller.documentCanRedo=()=>timeline.canRedo;
    controller.documentUndo=(){restored=timeline.step(redo:false)!.$1;};
    controller.documentRedo=(){restored=timeline.step(redo:true)!.$1;};
    expect(controller.hasUndo,isTrue);controller.undo();expect((restored!.single as Map)['ink'],isEmpty);
    controller.undo();expect((restored!.single as Map)['delta'],[{'insert':'\n'}]);expect(controller.hasUndo,isFalse);
    controller.redo();expect((restored!.single as Map)['delta'],[{'insert':'Typed\n'}]);
    controller.redo();expect((restored!.single as Map)['ink'],hasLength(1));expect(controller.hasRedo,isFalse);
  });
  test('brush scalar contract matches native fixtures and handles missing pressure',(){
    expect(BrushMath.normalizedPressure(1,0,2),.5);
    expect(BrushMath.normalizedPressure(1,1,1),.5);
    expect(BrushMath.normalizedPressure(double.nan,0,1),.5);
    expect(BrushMath.normalizedPressure(1,0,1,enabled:false),.5);
    expect(BrushMath.normalizedPressure(0,0,1),.08);
    expect(BrushMath.widthFactor(.5),.625);
    expect(BrushMath.pencilWidth(10,.5,true),closeTo(3.25,1e-6));
    expect(BrushMath.highlightAlpha(.4),closeTo(.14,1e-6));
  });
}
