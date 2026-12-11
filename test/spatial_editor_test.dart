import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:notes/spatial_editor.dart';

void main(){
  const right = Rect.fromLTWH(185, 0, 115, 100);
  const left = Rect.fromLTWH(0, 0, 115, 100);
  const style = TextStyle(fontSize:16);
  final words = List.filled(70,'words').join(' ');
  test('available text slots follow actual object rectangles',(){
    expect(spatialSlots(300,0,20,[right]).single.right,180);
    expect(spatialSlots(300,0,20,[left]).single.left,120);
    expect(spatialSlots(300,0,20,[left,right]).single.width,60);
    expect(spatialSlots(300,106,20,[left,right]).single.width,300);
    expect(spatialSlots(300,0,20,[const Rect.fromLTWH(0,0,300,100)]),isEmpty);
  });
  test('measured attachments share a row and avoid overlap',(){
    final a=spatialPlace(300,const Size(130,80),Offset.zero,[]);
    final b=spatialPlace(300,const Size(130,110),const Offset(170,0),[a]);
    final c=spatialPlace(300,const Size(300,50),Offset.zero,[a,b]);
    expect(a.top,b.top);expect(a.overlaps(b),false);
    expect(c.top,greaterThanOrEqualTo(b.bottom+5));
  });
  testWidgets('words flow next to attachments and reclaim freed space',(tester)async{
    final layout=SpatialTextLayout([{'insert':'$words\n'}],style,TextDirection.ltr);
    layout.layout(300,[right]);
    final upper=layout.fragments.where((f)=>f.origin.dy<100).toList();
    expect(upper,isNotEmpty);
    expect(upper.every((f)=>!f.bounds.overlaps(right)),true);
    expect(layout.fragments.any((f)=>f.origin.dy>105&&f.painter.width>180),true);
    final wrappedHeight=layout.height;
    layout.layout(300,[]);
    expect(layout.height,lessThan(wrappedHeight));
    layout.dispose();
  });
  testWidgets('very narrow gaps are skipped rather than splitting words',(tester)async{
    final layout=SpatialTextLayout([{'insert':'peace and prosperity\n'}],style,TextDirection.ltr);
    const table=Rect.fromLTWH(0,0,255,80);
    layout.layout(300,[table]);
    expect(layout.fragments, isNotEmpty);
    expect(layout.fragments.first.origin.dy,greaterThanOrEqualTo(85));
    expect(layout.fragments.first.start,0);
    layout.dispose();
  });
  testWidgets('anchor is invisible and spatial editor accepts IME text',(tester)async{
    final delta=[{'insert':{'custom':jsonEncode({'luna-element':'a'})}},{'insert':'\n$words\n'}];
    final page={'images':[{'id':'a','x':1.0,'spatialY':0.0}],'tables':[],'audio':[]};
    final key=GlobalKey();final controller=q.QuillController(document:q.Document.fromJson(delta),selection:const TextSelection.collapsed(offset:2));final focus=FocusNode();
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:SingleChildScrollView(child:SizedBox(width:300,child:SpatialPageEditor(surfaceKey:key,controller:controller,focus:focus,page:page,attachment:(_,__)=>const SizedBox(width:115,height:100),minHeight:300,editable:true,showCursor:true))))));
    final render=key.currentContext!.findRenderObject()! as SpatialRender;
    expect(render.rects['a']!.right,300);
    expect(render.flow!.fragments.first.start,2);
    expect(render.flow!.fragments.first.bounds.right,lessThanOrEqualTo(180));
    focus.requestFocus();await tester.pump();
    final editable=find.byType(EditableText);expect(editable,findsOneWidget);
    final input=tester.widget<EditableText>(editable).controller;
    input.value=TextEditingValue(text:'\uFFFC\nHello $words',selection:const TextSelection.collapsed(offset:8));
    await tester.pump();
    expect(controller.document.toPlainText(),contains('Hello words'));
    await tester.pumpWidget(const SizedBox());controller.dispose();focus.dispose();
  });
}
