import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:notes/model.dart';
import 'package:notes/attachment_layout.dart';
import 'package:notes/page_flow.dart';
import 'package:notes/shared_pen_toolbar.dart';
import 'package:notes/spatial_editor.dart';

void main(){
  test('typing a numeric marker and space immediately creates an ordered item',(){
    final c=SpatialQuillController(document:q.Document.fromJson([{'insert':'1.\n'}]),selection:const TextSelection.collapsed(offset:2));
    addTearDown(c.dispose);
    expect(spatialAutoOrderedList(c,'1.',const TextEditingValue(text:'1. ',selection:TextSelection.collapsed(offset:3))),isTrue);
    expect(c.document.toPlainText(),'\n');
    expect(c.selection.extentOffset,0);
    expect(spatialListAt(c,0),'ordered');
  });
  test('ordinary numbers and page continuation text do not trigger auto-list',(){
    for(final text in ['2026','3.14','Room 1.']){
      final c=SpatialQuillController(document:q.Document.fromJson([{'insert':'$text\n'}]),selection:TextSelection.collapsed(offset:text.length));
      expect(spatialAutoOrderedList(c,text,TextEditingValue(text:'$text ',selection:TextSelection.collapsed(offset:text.length+1))),isFalse);
      c.dispose();
    }
    final c=SpatialQuillController(document:q.Document.fromJson([{'insert':'1.\n'}]),selection:const TextSelection.collapsed(offset:2));
    addTearDown(c.dispose);
    expect(spatialAutoOrderedList(c,'1.',const TextEditingValue(text:'1. ',selection:TextSelection.collapsed(offset:3)),continuesParagraph:true),isFalse);
  });
  for(final kind in ['ordered','bullet','checked','unchecked']){
    test('$kind: continued paragraph keeps indentation without duplicating marker',(){
      final delta=[{'insert':'Continued text'},{'insert':'\n','attributes':{'list':kind}},{'insert':'Next item'},{'insert':'\n','attributes':{'list':kind}}];
      final layout=SpatialTextLayout(delta,const TextStyle(fontSize:16),TextDirection.ltr,orderedSeed:kind=='ordered'?9:0,continuesParagraph:true)..layout(400,[]);
      final ordinary=SpatialTextLayout(delta,const TextStyle(fontSize:16),TextDirection.ltr,orderedSeed:kind=='ordered'?9:0)..layout(400,[]);
      addTearDown(layout.dispose);addTearDown(ordinary.dispose);
      expect(layout.markers.length,1);
      expect(ordinary.markers.length,2);
      expect(layout.fragments.first.origin.dx,ordinary.fragments.first.origin.dx);
      if(kind=='ordered'){
        expect(layout.markers.single.$2.text!.toPlainText(),'11.');
        expect(layout.trailingOrdered,11);
      }
    });
  }
  test('split list item reconstructs without a synthetic Enter',(){
    final first=[{'insert':'First half '},{'insert':'\n','attributes':{'list':'ordered'}}];
    final second=[{'insert':'second half'},{'insert':'\n','attributes':{'list':'ordered'}}];
    final joined=canonicalFlow([...flowParts(first,joined:true).text,...flowParts(second).text]);
    expect(deltaLayoutText(joined),'First half second half\n');
    final layout=SpatialTextLayout(joined,const TextStyle(fontSize:16),TextDirection.ltr)..layout(400,[]);
    addTearDown(layout.dispose);expect(layout.markers.length,1);
  });
  testWidgets('selected pen single tap opens settings; tray and circle drag and animate',(tester)async{
    final dir=Directory.systemTemp.createTempSync('notes38-toolbar');
    final vault=Vault(File('${dir.path}/vault.json'))..blur=0;
    tester.view.physicalSize=const Size(400,720);tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
    var active='pen',minimized=false;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:StatefulBuilder(builder:(context,setState)=>FloatingLunaPenTray(builder:(move)=>LunaPenTray(vault:vault,activeTool:active,minimized:minimized,onMove:move,onChanged:(tool,_,__,___)=>setState(()=>active=tool),onMinimize:()=>setState(()=>minimized=true),onExpand:()=>setState(()=>minimized=false),trailingTools:const SizedBox(width:120,height:76)))))));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Pencil'));await tester.pumpAndSettle();
    expect(active,'pencil');expect(find.text('Pencil'),findsNothing);
    await tester.tap(find.byTooltip('Pencil'));await tester.pumpAndSettle();
    expect(find.text('Pencil'),findsOneWidget);
    final handle=find.byKey(const ValueKey('pen-tray-handle'));
    final settingsAnchor=tester.getCenter(handle);
    expect(find.byTooltip('Pencil').hitTestable(),findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pen-color-picker-button')));await tester.pumpAndSettle();
    expect(find.text('Colour picker'),findsOneWidget);
    expect(tester.getCenter(handle),settingsAnchor);
    expect(find.byTooltip('Pencil').hitTestable(),findsOneWidget);
    await tester.tap(find.byTooltip('Pencil'));await tester.pumpAndSettle();
    expect(find.text('Colour picker'),findsNothing);
    final before=tester.getCenter(handle);
    await tester.drag(handle,const Offset(0,-160));await tester.pumpAndSettle();
    expect(tester.getCenter(handle).dy,lessThan(before.dy-50));
    await tester.tap(handle);await tester.pump(const Duration(milliseconds:100));
    expect(find.byType(AnimatedSwitcher),findsOneWidget);
    await tester.pumpAndSettle();
    final circle=find.byKey(const ValueKey('pen-tray-collapsed'));
    final old=tester.getCenter(circle);
    await tester.drag(circle,const Offset(80,-50));await tester.pumpAndSettle();
    expect(tester.getCenter(circle).dx,greaterThan(old.dx+30));
    await tester.tap(circle);await tester.pumpAndSettle();expect(handle,findsOneWidget);
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox.shrink());await tester.pump();vault.dispose();dir.deleteSync(recursive:true);
  });
}
