import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:notes/spatial_editor.dart';
import 'package:notes/document_selection.dart';
import 'package:notes/attachment_layout.dart';
import 'package:notes/page_flow.dart';

void main(){
  test('reverse drag projects a range over every intermediate page',(){
    final r=DocumentTextRange((page:3,offset:2),(page:1,offset:4));
    expect(r.onPage(0,10),isNull);
    expect(r.onPage(1,10),const TextSelection(baseOffset:4,extentOffset:10));
    expect(r.onPage(2,5),const TextSelection(baseOffset:0,extentOffset:5));
    expect(r.onPage(3,7),const TextSelection(baseOffset:0,extentOffset:2));
    expect(r.onPage(4,10),isNull);
  });
  test('range offsets clamp to editable page length',(){
    final r=DocumentTextRange((page:0,offset:-2),(page:1,offset:50));
    expect(r.onPage(0,0),const TextSelection.collapsed(offset:0));
    expect(r.onPage(1,3),const TextSelection(baseOffset:0,extentOffset:3));
  });
  test('cut and replace preserve unselected formatting and terminal newline',(){
    final d=[{'insert':'before ','attributes':{'bold':true}},{'insert':'selected'},{'insert':' after','attributes':{'italic':true}},{'insert':'\n'}];
    const r=TextSelection(baseOffset:7,extentOffset:15);
    expect(documentSelectedText(d,r),'selected');
    final next=Delta.fromJson(d).compose(documentReplaceSelection(d,r,replacement:'new')).toJson();
    expect(deltaLayoutText(next),'before new after\n');
    expect(next.first['attributes'],{'bold':true});
    expect(next.any((e)=>e['attributes']?['italic']==true),true);
  });
  test('rich clipboard retains list newline and inline attributes',(){
    final d=[{'insert':'first','attributes':{'bold':true}},{'insert':'\n','attributes':{'list':'bullet'}},{'insert':'second'},{'insert':'\n','attributes':{'list':'bullet'}}];
    final copied=documentSelectedRichText(d,const TextSelection(baseOffset:0,extentOffset:12));
    expect(copied.toJson(),d);
    final dest=[{'insert':'\n'}];
    final pasted=Delta.fromJson(dest).compose(documentReplaceSelection(dest,const TextSelection.collapsed(offset:0),richReplacement:copied));
    expect(pasted.toJson().where((e)=>e['attributes']?['list']=='bullet').length,2);
  });
  test('text-only selection preserves floating object anchors and private newlines',(){
    final anchor={'custom':jsonEncode({'luna-element':'keep-image'})};
    final d=[{'insert':anchor},{'insert':'\nhello\n'}];
    const r=TextSelection(baseOffset:0,extentOffset:7);
    expect(documentSelectedText(d,r),'hello');
    final next=Delta.fromJson(d).compose(documentReplaceSelection(d,r)).toJson();
    expect(lunaAnchorOffset(next,'keep-image'),0);
    expect(deltaLayoutText(next),'\uFFFC\n\n');
  });
  test('selected fragments across split paragraphs retain their original text',(){
    final first=[{'insert':'first part\n'}],last=[{'insert':'second part\n'}];
    final r=DocumentTextRange((page:0,offset:6),(page:1,offset:6));
    expect(documentSelectedText(first,r.onPage(0,10)!)+documentSelectedText(last,r.onPage(1,11)!),'partsecond');
    final a=Delta.fromJson(first).compose(documentReplaceSelection(first,r.onPage(0,10)!)).toJson();
    final b=Delta.fromJson(last).compose(documentReplaceSelection(last,r.onPage(1,11)!)).toJson();
    expect(deltaLayoutText([...flowParts(a,joined:true).text,...flowParts(b).text]),'first  part\n');
  });
  testWidgets('shared range highlights both actual spatial render objects',(tester)async{
    final range=DocumentTextRange((page:0,offset:2),(page:1,offset:3));
    final keys=[GlobalKey(),GlobalKey()];
    final focus=[FocusNode(),FocusNode()];
    final controllers=[for(final text in ['hello','world'])q.QuillController(document:q.Document.fromJson([{'insert':'$text\n'}]),selection:const TextSelection.collapsed(offset:0))];
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Column(children:[for(var i=0;i<2;i++)SizedBox(width:300,height:100,child:SpatialPageEditor(surfaceKey:keys[i],controller:controllers[i],focus:focus[i],page:const {},attachment:(_,__)=>const SizedBox.shrink(),minHeight:100,editable:true,showCursor:true,documentSelection:range.onPage(i,5)))]))));
    final a=keys[0].currentContext!.findRenderObject()! as SpatialRender;
    final b=keys[1].currentContext!.findRenderObject()! as SpatialRender;
    expect(a.selection,const TextSelection(baseOffset:2,extentOffset:5));
    expect(b.selection,const TextSelection(baseOffset:0,extentOffset:3));
    expect(a.selectionBounds(a.selection),isNotNull);
    expect(b.selectionBounds(b.selection),isNotNull);
    await tester.pumpWidget(const SizedBox.shrink());
    for(final f in focus){f.dispose();}for(final c in controllers){c.dispose();}
  });
}
