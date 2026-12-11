import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/attachment_layout.dart';
import 'package:notes/model.dart';
import 'package:notes/page_flow.dart';

void main(){
  test('split and rejoin preserves text, formatting and floating anchors',(){
    final anchor={'insert':{'custom':jsonEncode({'luna-element':'image-a'})}};
    final text=[{'insert':'hello world','attributes':{'bold':true}},{'insert':'\n','attributes':{'header':2}}];
    final source=[anchor,{'insert':'\n'},...text];
    final parts=flowParts(source,caret:7);
    expect(parts.anchors.length,2);expect(parts.textOffset,5);
    final first=flowSlice(parts.text,0,6),second=flowSlice(parts.text,6,flowLength(parts.text));
    final a=terminateFlow([...parts.anchors,...first],paragraph:paragraphAt(parts.text,6));
    final restored=[...flowParts(a,joined:true).text,...flowParts(second).text];
    expect(canonicalFlow(restored),canonicalFlow(text));
    expect(deltaLayoutText(restored),'hello world\n');
  });
  testWidgets('fixed-height text capacity changes with occupied rectangles',(tester)async{
    final delta=[{'insert':'${List.filled(100,'word').join(' ')}\n'}];
    const style=TextStyle(fontSize:16);
    final full=fitFlowText(delta,300,150,[],style,TextDirection.ltr);
    final wrapped=fitFlowText(delta,300,150,[const Rect.fromLTWH(160,0,140,145)],style,TextDirection.ltr);
    expect(full,greaterThan(wrapped));expect(wrapped,greaterThan(0));expect(full,lessThan(flowLength(delta)));
    final completelyBlocked=fitFlowText(delta,300,150,[const Rect.fromLTWH(0,0,300,150)],style,TextDirection.ltr);
    expect(completelyBlocked,0);
  });
  test('one timeline reverses mixed text, objects, ink and generated pages',(){
    final p=newPage();final pages=<dynamic>[p];final history=DocumentTimeline(pages,0);
    p['delta']=[{'insert':'Hello\n'}];history.record(pages,0);
    (p['images'] as List).add({'id':'a','w':.4});history.record(pages,0);
    (p['ink'] as List).add({'points':[[.2,20,1]]});history.record(pages,0);
    p['images'][0]['w']=.8;pages.add({...newPage(),'flowContinuation':true});history.record(pages,1);
    final previous=history.step(redo:false)!.$1;
    expect(previous.length,1);expect(previous[0]['images'][0]['w'],.4);expect(previous[0]['ink'],isNotEmpty);
    expect(history.step(redo:false)!.$1[0]['ink'],isEmpty);
    expect(history.step(redo:false)!.$1[0]['images'],isEmpty);
    expect(history.step(redo:true)!.$1[0]['images'],isNotEmpty);
    history.record([newPage()],0);expect(history.canRedo,false);
  });
  test('attachment estimates exclude hidden control margins',(){
    final image=estimatedFrame({'w':.5,'h':100},'images',300);
    final table=estimatedFrame({'w':.5,'h':120,'rows':[[0],[0],[0]]},'tables',300);
    expect(image,const Size(134,102));
    expect(table,const Size(134,122));
  });
  test('large frames fit a single page without changing aspect ratio',(){
    final result=fitFrame(const Size(300,1200),300,600);
    expect(result,const Size(150,600));
  });
}
