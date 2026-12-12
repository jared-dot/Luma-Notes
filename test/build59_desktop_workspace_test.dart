import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/desktop_workspace.dart';
import 'package:notes/frame_diagnostics.dart';
import 'package:notes/editor.dart';
import 'package:notes/main.dart';
import 'package:notes/model.dart';
import 'package:notes/sync.dart';
import 'package:notes/stationery_cover.dart';

void main(){
  test('desktop pane widths reserve the editor and compact browsing keeps a live editor',(){
    for(final width in [400.0,705.0,706.0,900.0,1024.0,1360.0,1920.0]){
      for(final nav in [false,true]){
        for(final list in [false,true]){
          final p=DesktopPanePlan.resolve(width,navWidth:300,listWidth:440,showNav:nav,showList:list,focus:false,hasEditor:true,browse:false);
          expect(p.browserOverlay,isFalse);
          if(!p.compact)expect(width-p.nav-p.list-(p.nav>0?6:0)-(p.list>0?6:0),greaterThanOrEqualTo(480));
        }
      }
    }
    final narrow=DesktopPanePlan.resolve(600,navWidth:212,listWidth:280,showNav:true,showList:true,focus:false,hasEditor:true,browse:true);
    expect(narrow.browserOverlay,isTrue);
    final focus=DesktopPanePlan.resolve(1360,navWidth:212,listWidth:280,showNav:true,showList:true,focus:true,hasEditor:true,browse:false);
    expect(focus.nav+focus.list,0);
  });
  test('collapsed library retains its rail and focus does not change the pane plan',(){
    DesktopPanePlan plan(double width,{bool nav=true,bool list=true,bool focus=false,bool browse=false,bool editor=true})=>DesktopPanePlan.resolve(width,navWidth:212,listWidth:280,showNav:nav,showList:list,focus:focus,hasEditor:editor,browse:browse);
    expect(plan(1360,nav:false).nav,52);
    expect(plan(1360,nav:false,list:false).list,0);
    expect(plan(1360,nav:false,list:false,focus:true).nav,0);
    expect(plan(1360,nav:false,list:false,focus:true).list,0);
    expect(plan(1360,nav:false,list:false).nav,52);
    expect(plan(700,browse:true).browserOverlay,isTrue);
    expect(plan(700,browse:true,focus:true).browserOverlay,isFalse);
    expect(plan(700,editor:false).browserOverlay,isTrue);
    expect(plan(1360,list:false,editor:false).list,280);
  });
  test('editor lease releases close and save callbacks',(){
    var saved=0;
    final lease=DesktopEditorLease(()=>true);
    expect(lease.readyToClose,isFalse);
    lease.canClose=()=>true;lease.flush=()=>saved++;
    expect(lease.readyToClose,isTrue);lease.flush!();expect(saved,1);
    lease.release();expect(lease.readyToClose,isFalse);expect(lease.flush,isNull);
  });
  test('frame timestamps accept late batches and do not depend on frame numbers',(){
    ui.FrameTiming timing(int time)=>ui.FrameTiming(frameNumber:0,vsyncStart:time,buildStart:time+1,buildFinish:time+4,rasterStart:time+5,rasterFinish:time+9,rasterFinishWallTime:time+10);
    final w=FrameCaptureWindow();expect(w.accepts(timing(100)),isFalse);
    w.begin(100);expect(w.accepts(timing(99)),isFalse);expect(w.accepts(timing(100)),isTrue);
    w.end(200);expect(w.accepts(timing(150)),isTrue);expect(w.accepts(timing(201)),isFalse);
    w.reset();expect(w.accepts(timing(150)),isFalse);
  });
  test('document groups retain each document exactly once and excerpt work is bounded',(){
    final now=DateTime(2026,12,11,12);
    final a=<String,dynamic>{'id':'a','modified':now.toIso8601String(),'pages':[{'delta':[{'insert':List.filled(400,'a').join()}]}]};
    final b=<String,dynamic>{'id':'b','modified':now.subtract(const Duration(days:1)).toIso8601String()};
    final c=<String,dynamic>{'id':'c','modified':now.subtract(const Duration(days:2)).toIso8601String()};
    final groups=desktopDocumentGroups([a,b,c],{'pin-a':true},'all',now:now);
    expect(groups.map((g)=>g.$1),['Pinned','Yesterday','Previous 7 days']);
    expect(groups.expand((g)=>g.$2),[a,b,c]);expect(desktopExcerpt(a).length,160);
  });
  testWidgets('desktop workspace switches one live editor and retains it during focus mode',(tester)async{
    final dir=Directory.systemTemp.createTempSync('notes-desktop59');
    final v=Vault(File('${dir.path}/vault.json'))..autoSync=false;
    final sync=SyncEngine(v);
    tester.view.devicePixelRatio=1;tester.view.physicalSize=const Size(1360,860);
    try{
      final a=newNote(folder:'',handwritten:false,title:'First desktop note');a['pages'][0]['delta']=[{'insert':'First content\n'}];
      final b=newNote(folder:'',handwritten:false,title:'Second desktop note');b['pages'][0]['delta']=[{'insert':'Second content\n'}];
      v.save(a);v.save(b);
      await tester.pumpWidget(MaterialApp(localizationsDelegates:const [GlobalMaterialLocalizations.delegate,GlobalCupertinoLocalizations.delegate,GlobalWidgetsLocalizations.delegate,q.FlutterQuillLocalizations.delegate],home:Library(vault:v,sync:sync,desktopWorkspaceEnabled:true,desktopPrepare:(args)async=>prepareNoteOpeningForPage(args))));
      await tester.pumpAndSettle();
      // The list must be content-sized: its three text lines and padding can
      // exceed the compact minimum under different font metrics or scaling.
      expect(tester.takeException(),isNull);
      expect(tester.getSize(find.byKey(ValueKey('desktop-card-${a['id']}'))).height,greaterThanOrEqualTo(78));
      expect(find.descendant(of:find.byKey(ValueKey('desktop-card-${a['id']}')),matching:find.byType(StationeryCover)),findsOneWidget);
      await tester.tap(find.byKey(ValueKey('desktop-card-${a['id']}')));await tester.pumpAndSettle();
      expect(find.byType(NoteEditor),findsOneWidget);expect(v.activeId,a['id']);
      expect(find.byTooltip('Paragraph style'),findsOneWidget);
      expect(find.byTooltip('Bold (Ctrl+B)'),findsOneWidget);
      final state=tester.state(find.byType(NoteEditor));
      expect(find.byTooltip('New document'),findsOneWidget);
      expect(find.byTooltip('Previous page'),findsOneWidget);
      expect(find.byTooltip('Next page'),findsOneWidget);
      expect(find.byTooltip('Add page'),findsOneWidget);
      expect(tester.getCenter(find.byTooltip('Paragraph style')).dy,greaterThan(tester.getCenter(find.byTooltip('Close document')).dy));

      // Check intermediate frames as well as the settled pane geometry.
      Future<void> verifyPaneTransition()async{
        await tester.pump();expect(tester.takeException(),isNull);
        for(var i=0;i<20;i++){
          await tester.pump(const Duration(milliseconds:16));
          expect(tester.takeException(),isNull,reason:'Pane transition frame $i');
        }
        await tester.pumpAndSettle();expect(tester.takeException(),isNull);
      }
      await tester.tap(find.byTooltip('Editor focus'));await verifyPaneTransition();expect(tester.state(find.byType(NoteEditor)),same(state));
      await tester.tap(find.byTooltip('Exit editor focus'));await verifyPaneTransition();expect(tester.state(find.byType(NoteEditor)),same(state));
      Future<void> collapse(String tooltip)async{
        final control=find.byTooltip(tooltip);
        final title=find.ancestor(of:control,matching:find.byType(LunaPaneTitle));
        final mouse=await tester.createGesture(kind:ui.PointerDeviceKind.mouse);
        await mouse.addPointer(location:tester.getCenter(title));
        await mouse.moveTo(tester.getCenter(title));await tester.pumpAndSettle();
        expect(control.hitTestable(),findsOneWidget);
        await tester.tap(control.hitTestable());await verifyPaneTransition();
        await mouse.removePointer();await tester.pumpAndSettle();
      }
      // Collapse independently, leave focus mode with the same pane state,
      // and open Settings without replacing the live editor.
      await collapse('Collapse Library');
      expect(find.byTooltip('Expand Library').hitTestable(),findsOneWidget);
      await collapse('Collapse document list');
      expect(find.byTooltip('Restore document list').hitTestable(),findsNothing);
      expect(find.byTooltip('New document').hitTestable(),findsNothing);
      await tester.tap(find.byTooltip('Editor focus').hitTestable());await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Exit editor focus'));await tester.pumpAndSettle();
      expect(find.byTooltip('Expand Library').hitTestable(),findsOneWidget);
      expect(find.byTooltip('Restore document list').hitTestable(),findsNothing);
      expect(find.byTooltip('New document').hitTestable(),findsNothing);
      expect(tester.state(find.byType(NoteEditor)),same(state));
      await tester.tap(find.byTooltip('Home').hitTestable());await tester.pumpAndSettle();
      expect(find.byTooltip('New document').hitTestable(),findsOneWidget);
      await tester.tap(find.byTooltip('Settings').hitTestable());await tester.pumpAndSettle();
      expect(find.byType(Preferences),findsOneWidget);
      expect(v.activeId,a['id']);
      expect(tester.state(find.byType(NoteEditor,skipOffstage:false)),same(state));
      await tester.tap(find.byTooltip('Back'));await tester.pumpAndSettle();
      expect(tester.state(find.byType(NoteEditor)),same(state));
      expect(tester.takeException(),isNull);
      // A non-integral DPI and narrow logical viewport must keep the session.
      tester.view.devicePixelRatio=1.25;tester.view.physicalSize=const Size(900,975);
      await tester.pumpAndSettle();expect(tester.takeException(),isNull);
      expect(tester.state(find.byType(NoteEditor)),same(state));
      await collapse('Collapse document list');
      expect(find.byTooltip('Restore document list').hitTestable(),findsNothing);
      expect(find.byTooltip('New document').hitTestable(),findsNothing);
      tester.view.devicePixelRatio=1;tester.view.physicalSize=const Size(1360,860);
      await tester.pumpAndSettle();expect(tester.takeException(),isNull);
      await tester.tap(find.byTooltip('Home').hitTestable());await tester.pumpAndSettle();
      expect(find.byTooltip('New document').hitTestable(),findsOneWidget);
      expect(tester.state(find.byType(NoteEditor)),same(state));
      await tester.tap(find.byKey(ValueKey('desktop-card-${b['id']}')));await tester.pumpAndSettle();
      expect(find.byType(NoteEditor),findsOneWidget);expect(v.activeId,b['id']);expect(tester.state(find.byType(NoteEditor)),isNot(same(state)));
      expect(tester.takeException(),isNull);
    }finally{await tester.pumpWidget(const SizedBox.shrink());await tester.pump();tester.view.resetPhysicalSize();tester.view.resetDevicePixelRatio();sync.dispose();v.dispose();dir.deleteSync(recursive:true);}
  });
}
