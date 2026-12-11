import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/editor.dart';

void main(){
  testWidgets('anchored menu zoom controls stay open and normal actions close it',(tester) async{
    var zoom=1.0;String? chosen;
    await tester.pumpWidget(MaterialApp(theme:ThemeData(extensions:const [GlassSettings(0,1,reduceMotion:true)]),home:Scaffold(body:Align(alignment:Alignment.topRight,child:LunaMenuButton<String>(tooltip:'Test menu',onSelected:(v)=>chosen=v,itemBuilder:(_)=>const [PopupMenuItem<String>(value:'done',child:Text('Normal action'))],controls:(ctx,update)=>lunaZoomControls(ctx,zoom:zoom,out:()=>update(()=>zoom*=.8),fit:()=>update(()=>zoom=1),inside:()=>update(()=>zoom*=1.25)))))));
    await tester.tap(find.byTooltip('Test menu'));await tester.pumpAndSettle();
    expect(find.text('100%'),findsOneWidget);
    await tester.tap(find.text('Zoom in'));await tester.pumpAndSettle();
    expect(find.text('125%'),findsOneWidget);expect(chosen,isNull);
    await tester.tap(find.text('Fit page'));await tester.pumpAndSettle();expect(find.text('100%'),findsOneWidget);
    await tester.tap(find.text('Normal action'));await tester.pumpAndSettle();expect(chosen,'done');expect(find.text('Fit page'),findsNothing);
  });
  testWidgets('font size list highlights current item and can select another',(tester) async{
    int? chosen;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Center(child:SizedBox(width:180,height:220,child:LunaFontSizeList(options:const [8,10,12,14,16,18,20,22,24,26,28,32,36,48,64,72],current:16,onSelected:(n)=>chosen=n))))));
    await tester.pumpAndSettle();expect(find.byIcon(Icons.check),findsOneWidget);
    await tester.tap(find.text('18'));expect(chosen,18);
    final position=tester.state<ScrollableState>(find.byType(Scrollable)).position;final before=position.pixels;await tester.drag(find.byType(ListView),const Offset(0,-300));await tester.pumpAndSettle();expect(position.pixels,greaterThan(before));
  });
  testWidgets('gradient leaves top content interactive and does not blur',(tester) async{
    var taps=0;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:LunaHeaderFade(child:Align(alignment:Alignment.topCenter,child:GestureDetector(behavior:HitTestBehavior.opaque,onTap:()=>taps++,child:const SizedBox(width:100,height:40,key:ValueKey('under-header'))))))));
    await tester.tapAt(tester.getTopLeft(find.byKey(const ValueKey('under-header')))+const Offset(10,10));expect(taps,1);expect(find.byType(BackdropFilter),findsNothing);
  });
}
