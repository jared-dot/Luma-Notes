import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/editor.dart';
import 'package:notes/easy_writing_pad.dart';
import 'package:notes/model.dart';

void main(){
  test('logical viewport zoom preserves focal point with negative document offsets',(){
    const start=Offset(130,-420), focal=Offset(180,300), moved=Offset(200,320);
    final next=anchoredDocumentOffset(start,focal,moved,1.5,2.5,400,400);
    expect(next.dx+moved.dx/2.5,closeTo(start.dx+focal.dx/1.5,1e-9));
    expect(next.dy+moved.dy/2.5,closeTo(start.dy+focal.dy/1.5,1e-9));
    final back=anchoredDocumentOffset(next,moved,focal,2.5,1.5,400,400);
    expect(back.dx,closeTo(start.dx,1e-9));expect(back.dy,closeTo(start.dy,1e-9));
  });
  test('centered narrow document stays centered when crossing 100 percent',(){
    final next=anchoredDocumentOffset(Offset.zero,const Offset(200,300),const Offset(200,300),.5,2,400,400);
    expect(next.dx,closeTo(100,1e-9));
    expect(next.dy,closeTo(450,1e-9));
  });
  testWidgets('open writing pad follows portrait and landscape without changing selected precision zoom',(tester)async{
    final dir=Directory.systemTemp.createTempSync('luna-pad-rotation');
    final v=Vault(File('${dir.path}/vault.json'));
    tester.view.devicePixelRatio=1;
    tester.view.physicalSize=const Size(480,720);
    try{
      final note=newNote(folder:'',handwritten:true,title:'Rotation notebook');
      note['pages'][0]['delta']=[{'insert':'Existing note\n'}];
      await tester.pumpWidget(MaterialApp(localizationsDelegates:const [GlobalMaterialLocalizations.delegate,GlobalCupertinoLocalizations.delegate,GlobalWidgetsLocalizations.delegate,q.FlutterQuillLocalizations.delegate],home:NoteEditor(vault:v,record:note)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Drawing mode'));await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Fit / View').hitTestable());await tester.pumpAndSettle();
      await tester.tap(find.text('Easy Writing Pad').hitTestable());await tester.pumpAndSettle();
      final page=find.byKey(const ValueKey('document-page-0')),pad=find.byType(EasyWritingPad);
      expect(pad,findsOneWidget);
      double ratio(double width)=>tester.getRect(page).width/width;
      double precision()=>double.parse(tester.widget<EasyWritingPad>(pad).zoomLabel!.replaceAll('×',''));
      final originalPrecision=precision();
      expect(ratio(480),closeTo(464/480,.025));
      tester.view.physicalSize=const Size(720,480);await tester.pumpAndSettle();
      expect(pad,findsOneWidget);expect(ratio(720),closeTo(.65*704/720,.025));
      expect(precision(),closeTo(originalPrecision,.15));
      tester.view.physicalSize=const Size(480,720);await tester.pumpAndSettle();
      expect(ratio(480),closeTo(464/480,.025));expect(precision(),closeTo(originalPrecision,.15));
      expect(tester.takeException(),isNull);
    }finally{await tester.pumpWidget(const SizedBox.shrink());await tester.pump();tester.view.resetPhysicalSize();tester.view.resetDevicePixelRatio();v.dispose();dir.deleteSync(recursive:true);}
  });
  testWidgets('continuous editor opens page 40 directly and pinches around the same page point',(tester)async{
    final dir=Directory.systemTemp.createTempSync('luna-viewport');
    try{
      await tester.binding.setSurfaceSize(const Size(400,800));
      final v=Vault(File('${dir.path}/vault.json'));
      final note=newNote(folder:'',handwritten:false,title:'Long notebook');
      note['pages']=List.generate(40,(i)=>{...newPage(),'paperWidth':384.0,'height':i.isEven?980.0:760.0,'delta':[{'insert':'Page ${i+1}\n'}]});
      final id=note['id'] as String;v.lastPages[id]=39;v.zooms[id]=1.4;v.preferences['continuous-$id']=true;
      await tester.pumpWidget(MaterialApp(localizationsDelegates:const [GlobalMaterialLocalizations.delegate,GlobalCupertinoLocalizations.delegate,GlobalWidgetsLocalizations.delegate,q.FlutterQuillLocalizations.delegate],home:NoteEditor(vault:v,record:note)));
      await tester.pumpAndSettle();
      // Scroll / View moved from the header to the three-dot menu in v1.0.8.
      // Exercise the real menu instead of the removed header button, and
      // verify the same last-page position before testing pinch-zoom.
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      expect(find.text('Page 40 / 40'),findsOneWidget);
      final scrollMode=find.text('Scroll / View');
      expect(scrollMode,findsOneWidget);
      await tester.ensureVisible(scrollMode);
      await tester.pumpAndSettle();
      await tester.tap(scrollMode);
      await tester.pumpAndSettle();
      final target=find.byKey(const ValueKey('document-page-39'));
      expect(target,findsOneWidget);
      const center=Offset(200,320);
      final original=tester.getRect(target);
      final fraction=(center.dy-original.top)/original.height;
      expect(fraction,inInclusiveRange(0.0,1.0));
      final a=await tester.startGesture(center-const Offset(40,0),pointer:11);
      final b=await tester.startGesture(center+const Offset(40,0),pointer:12);
      await tester.pump();
      for(final distance in [80.0,20.0,40.0]){
        await a.moveTo(center-Offset(distance,0));await b.moveTo(center+Offset(distance,0));await tester.pump();await tester.pump();
        expect(target,findsOneWidget);
        final rect=tester.getRect(target);
        expect((center.dy-rect.top)/rect.height,closeTo(fraction,.035));
        expect(tester.takeException(),isNull);
      }
      await a.up();await b.up();await tester.pumpAndSettle();
      expect(v.zooms[id],closeTo(1.4,.02));
      await tester.pumpWidget(const SizedBox.shrink());await tester.pump();
      expect(tester.takeException(),isNull);
    }finally{await tester.binding.setSurfaceSize(null);dir.deleteSync(recursive:true);}
  });
}
