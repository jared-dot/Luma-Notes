import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:notes/editor.dart';
import 'package:notes/page_flow.dart';
import 'package:notes/spatial_editor.dart';
import 'package:notes/settled_tiles.dart';

void main(){
  testWidgets('empty numbered and bullet paragraphs show markers immediately',(tester) async {
    for(final type in ['ordered','bullet','unchecked','checked']){
      final delta=[{'insert':'\n','attributes':{'list':type}}];
      final layout=SpatialTextLayout(delta,const TextStyle(fontSize:16),TextDirection.ltr);
      layout.layout(320,[]);
      expect(layout.markers,hasLength(1));
      expect(layout.markers.single.$2.text!.toPlainText(),switch(type){'ordered'=>'1.','unchecked'=>'☐','checked'=>'☑',_=>'•'});
      expect(flowParts(delta).text,delta);
      layout.dispose();
    }
  });
  testWidgets('long ordered lists retain markers at double-digit numbers',(tester) async {
    final layout=SpatialTextLayout([{'insert':List.filled(12,'\n').join(),'attributes':{'list':'ordered'}}],const TextStyle(fontSize:16),TextDirection.ltr);
    layout.layout(320,[]);
    expect(layout.markers,hasLength(12));
    expect(layout.markers.last.$2.text!.toPlainText(),'12.');
    layout.dispose();
  });
  for(final kind in ['ordered','bullet','unchecked']){
    test('$kind: Enter continues, empty Enter exits, Backspace rejoins previous item',(){
      final c=SpatialQuillController(document:q.Document.fromJson([{'insert':'First'},{'insert':'\n','attributes':{'list':kind}}]),selection:const TextSelection.collapsed(offset:5));
      addTearDown(c.dispose);
      expect(spatialListKey(c,'First',const TextEditingValue(text:'First\n',selection:TextSelection.collapsed(offset:6))),isTrue);
      expect(c.document.toPlainText(),'First\n\n');
      expect(c.selection.extentOffset,6);
      expect(c.getSelectionStyle().attributes['list']?.value,kind);
      expect(spatialListKey(c,'First\n',const TextEditingValue(text:'First\n\n',selection:TextSelection.collapsed(offset:7))),isTrue);
      expect(c.document.toPlainText(),'First\n\n');
      expect(c.getSelectionStyle().attributes['list']?.value,isNull);
      expect(spatialListAt(c,c.selection.extentOffset),isNull);
      expect(spatialListKey(c,'First\n',const TextEditingValue(text:'First',selection:TextSelection.collapsed(offset:5))),isTrue);
      expect(c.document.toPlainText(),'First\n');
      expect(c.getSelectionStyle().attributes['list']?.value,kind);
      expect(spatialListKey(c,'First',const TextEditingValue(text:'First\n',selection:TextSelection.collapsed(offset:6))),isTrue);
      expect(c.getSelectionStyle().attributes['list']?.value,kind);
    });
    test('$kind: Backspace on an empty second item removes its marker first',(){
      final c=SpatialQuillController(document:q.Document.fromJson([{'insert':'First'},{'insert':'\n\n','attributes':{'list':kind}}]),selection:const TextSelection.collapsed(offset:6));
      addTearDown(c.dispose);
      expect(spatialListKey(c,'First\n',const TextEditingValue(text:'First',selection:TextSelection.collapsed(offset:5))),isTrue);
      expect(c.document.toPlainText(),'First\n\n');
      expect(c.selection.extentOffset,6);
      expect(c.getSelectionStyle().attributes['list']?.value,isNull);
      expect(spatialListAt(c,c.selection.extentOffset),isNull);
    });
  }
  test('regional ink changes keep hierarchy identity; theme change replaces it',(){
    final scene=InkHierarchyScene();
    final first={'points':[[.1,20.0,1.0],[.2,40.0,1.0]],'width':2.0};
    final second={'points':[[.4,80.0,1.0],[.6,100.0,1.0]],'width':2.0};
    const size=Size(400,800);
    final original=scene.update([first],size,false,2);
    expect(identical(scene.update([first,second],size,false,2),original),isTrue);
    final erased=scene.update([second],size,false,2);
    expect(identical(erased,original),isTrue);
    expect(identical(scene.update([second],size,true,2),erased),isFalse);
  });
  test('dirty rectangle preserves clean parts of coarse cached tile',(){
    const world=Rect.fromLTWH(0,0,512,512),dirty=Rect.fromLTWH(200,200,40,40);
    final clean=SettledTiles.uncoveredRegions(world,[dirty]);
    expect(clean,hasLength(4));
    expect(clean.every((r)=>!r.overlaps(dirty)),isTrue);
    expect(clean.fold<double>(0,(n,r)=>n+r.width*r.height),512*512-40*40);
    expect(SettledTiles.uncoveredRegions(world,clean),[dirty]);
  });
}
