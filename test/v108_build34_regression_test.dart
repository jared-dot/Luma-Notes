import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:notes/spatial_editor.dart';
import 'package:notes/render_lod.dart';
import 'package:notes/settled_tiles.dart';

void main(){
  for(final kind in ['ordered','bullet','unchecked']){
    test('$kind: toolbar toggle makes a marker before typing and cursor reactivates actual list',(){
      final c=SpatialQuillController(document:q.Document(),selection:const TextSelection.collapsed(offset:0));
      addTearDown(c.dispose);
      c.formatSelection(q.Attribute.fromKeyValue('list',kind));
      expect(c.document.toPlainText(),'\n');
      expect(spatialListAt(c,0),kind);
      expect(c.getSelectionStyle().attributes['list']?.value,kind);
      c.replaceText(0,0,'First',const TextSelection.collapsed(offset:5));
      expect(spatialListKey(c,'First',const TextEditingValue(text:'First\n',selection:TextSelection.collapsed(offset:6))),isTrue);
      expect(spatialListAt(c,6),kind);
      expect(spatialListKey(c,'First\n',const TextEditingValue(text:'First',selection:TextSelection.collapsed(offset:5))),isTrue);
      expect(spatialListAt(c,6),isNull);
      expect(c.getSelectionStyle().attributes['list']?.value,isNull);
      c.updateSelection(const TextSelection.collapsed(offset:5),q.ChangeSource.local);
      expect(c.getSelectionStyle().attributes['list']?.value,kind);
      c.updateSelection(const TextSelection.collapsed(offset:6),q.ChangeSource.local);
      expect(c.getSelectionStyle().attributes['list']?.value,isNull);
      c.updateSelection(const TextSelection.collapsed(offset:5),q.ChangeSource.local);
      expect(spatialListKey(c,'First\n',const TextEditingValue(text:'First\n\n',selection:TextSelection.collapsed(offset:6))),isTrue);
      expect(spatialListAt(c,6),kind);
    });
    testWidgets('$kind: first empty marker can be removed by IME Backspace without saving guard', (tester) async {
      final c=SpatialQuillController(document:q.Document.fromJson([{'insert':'\n','attributes':{'list':kind}}]),selection:const TextSelection.collapsed(offset:0));
      final focus=FocusNode();
      await tester.pumpWidget(MaterialApp(home:Scaffold(body:SpatialPageEditor(surfaceKey:GlobalKey(),controller:c,focus:focus,page:const {'images':[],'tables':[],'audio':[]},attachment:(_,__)=>const SizedBox(),minHeight:300,editable:true,showCursor:true))));
      final input=tester.widget<EditableText>(find.byType(EditableText)).controller;
      expect(input.text,spatialImeListGuard);
      expect(input.selection.extentOffset,1);
      input.value=const TextEditingValue(text:'',selection:TextSelection.collapsed(offset:0));
      await tester.pump();
      expect(c.document.toPlainText(),'\n');
      expect(spatialListAt(c,0),isNull);
      expect(c.getSelectionStyle().attributes['list']?.value,isNull);
      expect(input.text,'');
      await tester.pumpWidget(const SizedBox());c.dispose();focus.dispose();
    });
  }
  test('checked item Enter creates a new unchecked item',(){
    final c=SpatialQuillController(document:q.Document.fromJson([{'insert':'Done'},{'insert':'\n','attributes':{'list':'checked'}}]),selection:const TextSelection.collapsed(offset:4));
    addTearDown(c.dispose);
    expect(spatialAttributeActive(c.getSelectionStyle().attributes,q.Attribute.unchecked),isTrue);
    expect(spatialListKey(c,'Done',const TextEditingValue(text:'Done\n',selection:TextSelection.collapsed(offset:5))),isTrue);
    expect(spatialListAt(c,4),'checked');
    expect(spatialListAt(c,5),'unchecked');
    expect(c.getSelectionStyle().attributes['list']?.value,'unchecked');
    expect(spatialAttributeActive(c.getSelectionStyle().attributes,q.Attribute.unchecked),isTrue);
  });
  test('fit-width overview follows phone and tablet scale, physical pixels and original page width',(){
    final phone=RenderLod.fitWidthScale(1,360,720);
    final tablet=RenderLod.fitWidthScale(1.5,720,720);
    final localPhone=RenderLod.fitWidthScale(1,360,360);
    expect(phone,.5);
    expect(tablet,1.5);
    expect(localPhone,1);
    expect(RenderLod.tier(phone),1);
    expect(RenderLod.tier(tablet),0);
    expect(SettledTiles.resolution(phone*3),greaterThanOrEqualTo(phone*3));
    expect(SettledTiles.resolution(tablet*2),greaterThanOrEqualTo(tablet*2));
    expect(SettledTiles.settledSpan(tablet*2),lessThanOrEqualTo(SettledTiles.settledSpan(phone*3)));
    expect(RenderLod.fitWidthScale(1,360,0),1);
  });
}
