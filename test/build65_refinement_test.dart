import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/main.dart';
import 'package:notes/editor.dart' show LunaChoiceMenu;
import 'package:notes/luna_glass.dart';
import 'package:notes/model.dart';
import 'package:notes/sync.dart';

void main() {
  testWidgets('shared glass surfaces retain material and blur across appearance settings', (tester) async {
    final dir = Directory.systemTemp.createTempSync('notes65-glass');
    final v = Vault(File('${dir.path}/vault.json'))..autoSync = false;
    try {
      for (final appearance in ['light', 'dark', 'amoled']) {
        for (final liquid in [false, true]) {
          for (final pair in [(0.0, 0.0), (50.0, 50.0), (100.0, 100.0)]) {
            for (final reduced in [false, true]) {
              v.preferences['amoledBlack'] = appearance == 'amoled';
              v.preferences['glassMode'] = liquid ? 'glass' : 'frosted';
              v.preferences['reduceTransparency'] = reduced;
              v.blur = lunaBlurRadius(pair.$1);
              v.opacity = lunaOpacity(pair.$2, liquid);
              final theme = themeFor(v, appearance != 'light');
              await tester.pumpWidget(MaterialApp(theme: theme, home: const Scaffold(body: Column(children: [
                SizedBox(width: 260, height: 100, child: LunaFloatingPane(key: ValueKey('pane'), child: Text('Library'))),
                SizedBox(width: 260, height: 100, child: LunaModalSurface(key: ValueKey('modal'), child: Text('Menu'))),
                SizedBox(width: 100, height: 50, child: Pill(key: ValueKey('tint'), tint: Colors.black, child: Text('Tint'))),
                SizedBox(width: 100, height: 50, child: Pill(key: ValueKey('accent'), tint: Colors.amber, emphasizedTint: true, child: Text('Accent'))),
              ]))));
              await tester.pumpAndSettle();
              for (final key in ['pane','modal','tint','accent']) {
                final root = find.byKey(ValueKey(key));
                final pillFinder = key == 'pane' || key == 'modal'
                    ? find.descendant(of: root, matching: find.byType(Pill)) : root;
                final pill = tester.widget<Pill>(pillFinder);
                final g = pill.settings ?? GlassSettings.of(tester.element(pillFinder));
                expect(g.liquid, liquid);
                expect(g.sigma, reduced ? 0.0 : lunaBlurRadius(pair.$1));
                final expected = reduced ? 1.0 : lunaOpacity(pair.$2, liquid);
                expect(g.alpha, closeTo(expected, 1e-8));
                final effective = key == 'accent' ? expected.clamp(.78,1.0) : expected;
                expect(pill.effectiveAlpha(g), closeTo(effective, 1e-8));
                final filters = find.descendant(of: pillFinder, matching: find.byType(BackdropFilter));
                expect(filters, g.sigma > 0 && effective < 1 ? findsOneWidget : findsNothing);
                final decorations = tester.widgetList<DecoratedBox>(find.descendant(of: pillFinder, matching: find.byType(DecoratedBox))).map((w)=>w.decoration).whereType<BoxDecoration>();
                expect(decorations.any((d)=>d.gradient != null), liquid && effective < 1);
                if (appearance == 'amoled' && key != 'accent') {
                  expect(theme.scaffoldBackgroundColor, Colors.black);
                  expect(pill.tint ?? theme.colorScheme.surfaceContainerHigh, Colors.black);
                }
              }
              expect(tester.takeException(), isNull);
            }
          }
        }
      }
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      v.dispose();
      dir.deleteSync(recursive:true);
    }
  });

  testWidgets('shared choice menu uses the glass route and preserves selection', (tester) async {
    String selected='Light';
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:StatefulBuilder(builder:(context,update)=>Center(
      child:LunaChoiceMenu<String>(value:selected,items:const [DropdownMenuItem(value:'Light',child:Text('Light')),DropdownMenuItem(value:'Dark',child:Text('Dark'))],onChanged:(value){if(value!=null)update(()=>selected=value);}),
    )))));
    await tester.tap(find.text('Light'));await tester.pumpAndSettle();
    expect(find.byType(LunaModalSurface),findsOneWidget);
    await tester.tap(find.text('Dark'));await tester.pumpAndSettle();
    expect(selected,'Dark');expect(find.byType(LunaModalSurface),findsNothing);
    expect(tester.takeException(),isNull);
  });

  testWidgets('tablet trailing controls remain anchored during search and sidebar transitions', (tester) async {
    final dir = Directory.systemTemp.createTempSync('notes65-tablet');
    final v = Vault(File('${dir.path}/vault.json'))..autoSync = false;
    final sync = SyncEngine(v);
    final overflow = find.byKey(const ValueKey('tablet-library-overflow'));
    final search = find.byTooltip('Search').hitTestable();
    final create = find.byType(LunaCreateButton);
    try {
      for (var i=0;i<20;i++) {
        v.save(newNote(folder:'',handwritten:false)..['title']='Notebook $i');
      }
      await tester.binding.setSurfaceSize(const Size(800, 1100));
      await tester.pumpWidget(MaterialApp(home:Library(vault:v,sync:sync)));
      await tester.pumpAndSettle();
      for (final size in [const Size(800,1100), const Size(1400,850), const Size(720,800)]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpAndSettle();
        final end = tester.getCenter(overflow);
        expect(size.width - end.dx, closeTo(36, 1));
        expect(tester.getCenter(search).dx, lessThan(end.dx));
        expect(tester.getCenter(search).dy, closeTo(end.dy, 3));
        expect(size.width-tester.getRect(create).right, closeTo(28,1));
        expect(size.height-tester.getRect(create).bottom, closeTo(28,1));
        final label = tester.widget<Text>(find.text('Uncategorized'));
        expect(label.maxLines,1);expect(label.overflow,TextOverflow.ellipsis);
        await tester.tap(search);
        await tester.pump();
        for (var i=0;i<20;i++) {
          await tester.pump(const Duration(milliseconds:16));
          expect(tester.getCenter(overflow).dx, closeTo(end.dx,1));
          expect(tester.takeException(),isNull);
        }
        final field = find.byType(TextField).hitTestable();
        expect(field,findsOneWidget);
        expect(tester.getRect(field).left,lessThan(end.dx-60));
        await tester.tap(find.byTooltip('Close search').hitTestable());
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Collapse Library').hitTestable());
        await tester.pumpAndSettle();
        expect(tester.getCenter(overflow).dx, closeTo(end.dx,1));
        await tester.tap(find.byTooltip('Expand Library').hitTestable());
        await tester.pumpAndSettle();
        expect(tester.getCenter(overflow).dx, closeTo(end.dx,1));
        expect(tester.takeException(),isNull);
      }
      await tester.binding.setSurfaceSize(const Size(400,800));
      await tester.pumpAndSettle();
      expect(overflow,findsNothing);
      expect(find.byTooltip('Create note or board').hitTestable(),findsOneWidget);
      expect(tester.takeException(),isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.binding.setSurfaceSize(null);
      sync.dispose();v.dispose();dir.deleteSync(recursive:true);
    }
  });
}
