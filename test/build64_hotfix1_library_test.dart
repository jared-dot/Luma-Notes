import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/editor.dart';
import 'package:notes/main.dart';
import 'package:notes/model.dart';
import 'package:notes/stationery_cover.dart';
import 'package:notes/sync.dart';

void main() {
  testWidgets('library keeps tablet and phone header fixed over a scrolling collection', (tester) async {
    final dir = Directory.systemTemp.createTempSync('notes64-header');
    final vault = Vault(File('${dir.path}/vault.json'))..autoSync = false;
    final sync = SyncEngine(vault);
    final collection = find.byKey(const ValueKey(('library', 'home', false)));
    ScrollPosition position() => tester.state<ScrollableState>(
      find.descendant(of: collection, matching: find.byType(Scrollable)).first,
    ).position;
    final search = find.byTooltip('Search').hitTestable();
    int columns() => tester.widget<SliverGrid>(
      find.descendant(of: collection, matching: find.byType(SliverGrid)).first,
    ).gridDelegate is SliverGridDelegateWithFixedCrossAxisCount
        ? (tester.widget<SliverGrid>(find.descendant(of: collection, matching: find.byType(SliverGrid)).first)
            .gridDelegate as SliverGridDelegateWithFixedCrossAxisCount).crossAxisCount
        : throw StateError('Tablet gallery must use fixed columns');
    Future<void> checkScroll() async {
      expect(search, findsOneWidget);
      final before = tester.getCenter(search);
      final p = position();
      p.jumpTo(p.minScrollExtent);
      await tester.pumpAndSettle();
      expect(p.maxScrollExtent - p.minScrollExtent, greaterThan(220));
      p.jumpTo(p.minScrollExtent + 220);
      await tester.pumpAndSettle();
      expect(position().pixels, greaterThan(p.minScrollExtent + 100));
      expect(tester.getCenter(search).dx, closeTo(before.dx, 1));
      expect(tester.getCenter(search).dy, closeTo(before.dy, 1));
      expect(find.byType(StationeryCover), findsWidgets);
      expect(find.byType(Card), findsNothing);
      expect(tester.takeException(), isNull);
    }
    try {
      for (var i = 0; i < 24; i++) {
        vault.save(newNote(folder: '', handwritten: false)..['title'] = 'Sample ${i + 1}');
      }
      await tester.binding.setSurfaceSize(const Size(900, 800));
      await tester.pumpWidget(MaterialApp(home: Library(vault: vault, sync: sync)));
      await tester.pumpAndSettle();
      final gradient = tester.getRect(find.byType(LunaGlassEdge));
      final viewport = tester.getRect(find.byType(Scaffold));
      expect(gradient.left, closeTo(viewport.left, 1));
      expect(gradient.right, closeTo(viewport.right, 1));
      expect(gradient.left, lessThan(tester.getRect(collection).left));
      expect(gradient.right, greaterThanOrEqualTo(tester.getRect(collection).right - 1));
      await checkScroll();
      position().jumpTo(position().minScrollExtent);
      await tester.pumpAndSettle();
      final fixed = columns();
      await tester.tap(find.byTooltip('Collapse Library').hitTestable());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(columns(), fixed);
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(columns(), fixed);
      await tester.tap(find.byTooltip('Expand Library').hitTestable());
      await tester.pumpAndSettle();
      expect(columns(), fixed);
      expect(tester.takeException(), isNull);
      await tester.binding.setSurfaceSize(const Size(400, 800));
      await tester.pumpAndSettle();
      expect(find.byType(PinnedHeaderSliver), findsOneWidget);
      await checkScroll();
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.binding.setSurfaceSize(null);
      sync.dispose();
      vault.dispose();
      dir.deleteSync(recursive: true);
    }
  });
}
