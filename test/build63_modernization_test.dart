import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/luna_glass.dart';
import 'package:notes/main.dart';
import 'package:notes/model.dart';
import 'package:notes/paper_resize.dart';

void main(){
  test('appearance percentages round trip existing blur and effective opacity',(){
    for(final sigma in [0.0,8.0,18.0,40.0]){
      expect(lunaBlurRadius(lunaBlurPercent(sigma)),closeTo(sigma,1e-8));
    }
    for(final liquid in [false,true]){
      final minimum=liquid ? .32 : .45;
      for(final opacity in [minimum,.55,.78,1.0]){
        expect(lunaOpacity(lunaTransparencyPercent(opacity,liquid),liquid),closeTo(opacity,1e-8));
      }
      expect(lunaTransparencyPercent(1,liquid),0);
      expect(lunaTransparencyPercent(minimum,liquid),closeTo(100,1e-8));
    }
  });
  test('gallery density uses stable expanded capacity and handles tiny viewports',(){
    expect(lunaGalleryColumns(0,210,8),1);
    expect(lunaGalleryColumns(600,210,8),3);
    expect(lunaGalleryColumns(810,210,8),4);
    expect(lunaGalleryColumns(100000,210,8),12);
  });
  test('Long paper edge speed is bounded and proportional',(){
    expect(paperResizeEdgeVelocity(300,0,600),0);
    expect(paperResizeEdgeVelocity(32,0,600),-360);
    expect(paperResizeEdgeVelocity(568,0,600),360);
    expect(paperResizeEdgeVelocity(-100,0,600),-720);
    expect(paperResizeEdgeVelocity(700,0,600),720);
    expect(paperResizeEdgeVelocity(0,0,0),0);
  });
  test('AMOLED navigation surfaces are black without changing document data',(){
    final dir=Directory.systemTemp.createTempSync('notes-amoled63');
    final v=Vault(File('${dir.path}/vault.json'))..autoSync=false;
    try{
      v.preferences['amoledBlack']=true;
      final theme=themeFor(v,true);
      expect(theme.scaffoldBackgroundColor,Colors.black);
      expect(theme.colorScheme.surfaceContainerHighest,Colors.black);
      expect(themeFor(v,false).colorScheme.surfaceContainerHighest,isNot(Colors.black));
    }finally{v.dispose();dir.deleteSync(recursive:true);}
  });
  testWidgets('desktop switch toggles on clicking its graphic without dragging',(tester)async{
    bool value=false;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:StatefulBuilder(builder:(context,update)=>LunaSettingSwitch(title:const Text('Example setting'),value:value,desktop:true,onChanged:(next)=>update(()=>value=next))))));
    await tester.tapAt(tester.getCenter(find.byType(Switch)));await tester.pumpAndSettle();
    expect(value,isTrue);
    await tester.tap(find.text('Example setting'));await tester.pumpAndSettle();
    expect(value,isFalse);
    expect(tester.takeException(),isNull);
  });
}
