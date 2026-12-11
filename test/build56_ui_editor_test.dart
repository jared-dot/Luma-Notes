import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:notes/editor.dart';
import 'package:notes/model.dart';
import 'package:notes/spatial_editor.dart';
import 'package:notes/page_flow.dart';

void main() {
  test('glass clamps extremes and preserves its mode', () {
    const g = GlassSettings(100, -.5, liquid: true);
    expect(g.sigma, 40);
    expect(g.alpha, .32);
    expect(g.copyWith(reduceMotion: true).liquid, isTrue);
    expect(const GlassSettings(0, .1).alpha, .45);
  });
  testWidgets('glass has bounded blur, opaque mode skips it and plus works', (tester) async {
    var taps = 0;
    Widget app(GlassSettings settings) => MaterialApp(
      theme: ThemeData(extensions: [settings]),
      home: Scaffold(body: Center(child: LunaCreateButton(
        color: const Color(0xffdcb12c), onPressed: () => taps++))));
    await tester.pumpWidget(app(const GlassSettings(12,.55,liquid:true)));
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(tester.getSize(find.byType(LunaCreateButton)), const Size(56,56));
    await tester.tap(find.descendant(of:find.byType(LunaCreateButton),matching:find.byType(InkWell)));
    expect(taps, 1);
    await tester.pumpWidget(app(const GlassSettings(0,1,liquid:true,reduceMotion:true)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(BackdropFilter), findsNothing);
  });
  test('Letter is device-independent and old pages are not silently shrunk', () {
    final note = newNote(folder:'',handwritten:true);
    final p = note['pages'][0] as Map;
    expect(p['paperMode'], 'letter');
    expect((p['height'] as num)/(p['paperWidth'] as num), closeTo(11/8.5, .00001));
    final legacy = newPage();
    expect(legacy['height'], 760.0);
    expect(canUseLetterPage(legacy), isTrue);
    legacy['ink']=[{'points':[[.1,700,1]]}];
    expect(canUseLetterPage(legacy), isFalse);
    expect(canUseLetterPage({...p,'pdfBackground':'pdf'}),isFalse);
  });
  test('paper overrides fall back to document defaults and survive undo', () {
    final n = newNote(folder:'',handwritten:false)..['pattern']='Lined';
    final a = n['pages'][0] as Map, b = newPage();
    final pages = [a,b];
    final h = DocumentTimeline(pages,0);
    a['paper']=0xffeaf4fb;a['pattern']='Grid';h.record(pages,0);
    expect(effectivePaperColor(n,a),0xffeaf4fb);
    expect(effectivePaperColor(n,b),n['paper']);
    expect(effectivePaperPattern(n,b),'Lined');
    expect(effectivePaperPattern(n,h.step(redo:false)!.$1[0]),'Lined');
  });
  testWidgets('flow photo follows numbered paragraphs instead of stale y', (tester) async {
    final p = {'images':[{'id':'a','anchorMode':'flow','spatialY':5.0,'x':.5}]};
    final marker = {'insert':{'custom':jsonEncode({'luna-element':'a'})}};
    final line = {'insert':'\n','attributes':{'list':'ordered'}};
    final before = [{'insert':'First'},line,marker,{'insert':'\n'}];
    final after = [{'insert':'Inserted'},line,...before];
    final a = spatialObjects(p,before).single, b = spatialObjects(p,after).single;
    expect(a.flowAnchored,isTrue);expect(b.y,isNull);
    const style = TextStyle(fontSize:16);
    Rect locate(List delta,int offset) => flowFrameRect(delta,offset,const Size(100,80),300,500,[],style,TextDirection.ltr);
    expect(locate(after,b.anchor).top,greaterThan(locate(before,a.anchor).top));
    final floating = spatialObjects({'images':[{'id':'a','anchorMode':'floating','spatialY':5.0}]},after).single;
    expect(floating.y,5);
  });
  test('small ink rectangles transfer as a group with pressure and metadata', () {
    final stroke = {'tool':'rectangle','width':2.0,'points':[[.1,30.0,.4],[.2,30.0,.8],[.2,50.0,.6],[.1,50.0,.4],[.1,30.0,.4]]};
    final original = jsonEncode(stroke);
    final moved = transferInkSelection([stroke],400,const Size(200,400),(p)=>p+const Offset(140,-20))!;
    final points = moved.single['points'] as List;
    expect(points.first[0],closeTo(.8,.0001));
    expect(points[1][0],closeTo(1,.0001));
    expect(points[2][1],30);
    expect(points[1][2],.8);
    expect(moved.single['tool'],'rectangle');
    expect(jsonEncode(stroke),original);
    expect(transferInkSelection([stroke],400,const Size(10,10),(p)=>p),isNull);
  });
  testWidgets('focused caret is visible and holding it displays a magnifier', (tester) async {
    final key = GlobalKey(), focus = FocusNode();
    final controller = q.QuillController(document:q.Document.fromJson([{'insert':'Hello world\n'}]),selection:const TextSelection.collapsed(offset:4));
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Padding(padding:const EdgeInsets.all(50),child:SizedBox(width:300,child:SpatialPageEditor(surfaceKey:key,controller:controller,focus:focus,page:const {},attachment:(_,__)=>const SizedBox.shrink(),minHeight:200,editable:true,showCursor:true))))));
    focus.requestFocus();await tester.pump();await tester.pump();
    final handle=find.byKey(const ValueKey('spatial-caret-handle'));
    expect(handle,findsOneWidget);
    final gesture=await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds:600));await tester.pump();
    expect(find.byType(RawMagnifier),findsOneWidget);
    await gesture.up();await tester.pump();
    expect(find.byType(RawMagnifier),findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());controller.dispose();focus.dispose();
  });
}
