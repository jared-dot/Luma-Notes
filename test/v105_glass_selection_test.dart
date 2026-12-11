import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:notes/editor.dart';
import 'package:notes/spatial_editor.dart';

void main(){
  testWidgets('spatial range exposes caret and selection geometry across lines',(tester)async{
    final key=GlobalKey();final focus=FocusNode();final controller=q.QuillController(document:q.Document.fromJson([{'insert':'Trust in the Lord with all your heart and lean not on your own understanding.\n'}]),selection:const TextSelection.collapsed(offset:0));
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Align(alignment:Alignment.topLeft,child:SizedBox(width:250,child:SpatialPageEditor(surfaceKey:key,controller:controller,focus:focus,page:const {},attachment:(_,__)=>const SizedBox.shrink(),minHeight:240,editable:true,showCursor:true))))));
    final render=key.currentContext!.findRenderObject()! as SpatialRender;
    final start=render.caretBounds(0);final end=render.caretBounds(45,trailing:true);final range=render.selectionBounds(const TextSelection(baseOffset:0,extentOffset:45));
    expect(start,isNotNull);expect(end,isNotNull);expect(range,isNotNull);expect(end!.top,greaterThan(start!.top));
    await tester.pumpWidget(const SizedBox.shrink());focus.dispose();controller.dispose();
  });
  testWidgets('opacity gradients are visual only and leave document controls interactive',(tester)async{
    var count=0;await tester.pumpWidget(MaterialApp(home:Scaffold(body:Stack(children:[Positioned.fill(child:GestureDetector(behavior:HitTestBehavior.opaque,onTap:()=>count++)),const Positioned(top:0,left:0,right:0,child:LunaGlassEdge(height:112)),const Positioned(bottom:0,left:0,right:0,child:LunaGlassEdge(height:154,bottom:true))]))));
    await tester.tapAt(const Offset(100,50));expect(count,1);
    await tester.tapAt(const Offset(100,550));expect(count,2);
    expect(find.byType(BackdropFilter),findsNothing);
    final edges=find.byType(LunaGlassEdge);
    expect(edges,findsNWidgets(2));
    for(var i=0;i<2;i++){
      final box=tester.widget<DecoratedBox>(find.descendant(of:edges.at(i),matching:find.byType(DecoratedBox)));
      final gradient=(box.decoration as BoxDecoration).gradient! as LinearGradient;
      expect(gradient.colors.first.a,closeTo(i == 0 ? .95 : .9,.001));
      expect(gradient.colors.last.a,0);
      expect(gradient.begin,i==0?Alignment.topCenter:Alignment.bottomCenter);
      expect(gradient.end,i==0?Alignment.bottomCenter:Alignment.topCenter);
    }
  });
}
