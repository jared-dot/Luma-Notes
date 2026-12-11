import 'dart:io';
import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/editor.dart';
import 'package:notes/model.dart';
import 'package:notes/settled_tiles.dart';
import 'build51_tile_performance_test.dart' show Ink, pixels, size, world;

class DetailInk extends Ink {
  DetailInk(super.members, this.fine);
  final bool fine;
  @override
  Object get identityStyle => fine;
  @override
  Future<String?> prepareIdentity(bool Function() current) async =>
      'detail-$fine';
  @override
  bool shouldRepaint(Ink old) =>
      old is! DetailInk || fine != old.fine || super.shouldRepaint(old);
  @override
  bool canReusePreview(Ink previous) => identical(members, previous.members);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      const Rect.fromLTWH(2, 0, 1, 16),
      Paint()..color = Color(fine ? 0x80000000 : 0x60000000),
    );
  }
}

void main() {
  setUp(() {
    SettledTiles.clear();
    SettledTiles.resetMetrics();
  });
  tearDown(SettledTiles.clear);

  testWidgets(
    'dense page mounts a bounded window and reveals distant ink in the first frame',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('notes53-window');
      final vault = Vault(File('${dir.path}/vault.json'));
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(480, 640);
      try {
        final note = newNote(
          folder: '',
          handwritten: true,
          title: 'Dense viewport',
        );
        note['pages'] = [
          for (var i = 0; i < 3; i++)
            {
              ...newPage(),
              'paperWidth': 464.0,
              'height': 16000.0,
              'ink': [
                for (var y = 20; y < 16000; y += 80)
                  {
                    'tool': 'pen',
                    'width': 3.0,
                    'color': 0xff000000,
                    'points': [
                      [.2, y, .5],
                      [.3, y + 4, .5],
                    ],
                  },
              ],
            },
        ];
        vault.lastPages[note['id'] as String] = 1;
        vault.preferences["continuous-${note['id']}"] = true;
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              q.FlutterQuillLocalizations.delegate,
            ],
            home: NoteEditor(vault: vault, record: note),
          ),
        );
        await tester.pump();
        await tester.pump();
        final scroll = tester
            .widgetList<CustomScrollView>(find.byType(CustomScrollView))
            .singleWhere((s) => s.controller is DocumentScrollController)
            .controller!;
        void checkWindow(int pageIndex) {
          final page = find.byKey(ValueKey('document-page-$pageIndex'));
          final pageRect = tester.getRect(page);
          final tiles = find.descendant(
            of: page,
            matching: find.byType(SettledTile),
          );
          final widgets = tester.widgetList<SettledTile>(tiles).toList();
          expect(widgets.length, inInclusiveRange(1, 8));
          // Independently project the screen midpoint through the actual render box.
          final localY = (320 - pageRect.top) * 16000 / pageRect.height;
          expect(
            widgets.any(
              (t) =>
                  t.inPaintWindow && t.worldRect!.contains(Offset(100, localY)),
            ),
            isTrue,
          );
          for (final element in tiles.evaluate()) {
            final box = element.renderObject as RenderBox;
            final rect = Rect.fromPoints(
              box.localToGlobal(Offset.zero),
              box.localToGlobal(box.size.bottomRight(Offset.zero)),
            );
            expect(
              (element.widget as SettledTile).inPaintWindow,
              rect.overlaps(const Rect.fromLTWH(0, 0, 480, 640)),
            );
          }
        }

        checkWindow(1);
        scroll.jumpTo(8900);
        await tester.pump();
        checkWindow(1);
        final builds = SettledTiles.gridRebuilds,
            reuse = SettledTiles.gridReuses;
        scroll.jumpTo(8901);
        await tester.pump();
        expect(SettledTiles.gridRebuilds, builds);
        expect(SettledTiles.gridReuses, greaterThan(reuse));
        scroll.jumpTo(-5000);
        await tester.pump();
        checkWindow(0);
        final page = find.byKey(const ValueKey('document-page-0'));
        double focalY() {
          final r = tester.getRect(page);
          return (320 - r.top) * 16000 / r.height;
        }

        final before = focalY();
        final a = await tester.startGesture(
          const Offset(200, 320),
          pointer: 11,
        );
        final b = await tester.startGesture(
          const Offset(280, 320),
          pointer: 12,
        );
        await tester.pump();
        await a.moveTo(const Offset(170, 320));
        await b.moveTo(const Offset(310, 320));
        await tester.pump();
        expect(focalY(), closeTo(before, 2));
        checkWindow(0);
        await a.up();
        await b.up();
        await tester.pump();
        expect(SettledTiles.offscreenRecordings, 0);
        expect(SettledTiles.offscreenFallbackDraws, 0);
        expect(
          SettledTiles.visibleTiles,
          lessThanOrEqualTo(SettledTiles.mountedTiles),
        );
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        vault.dispose();
        dir.deleteSync(recursive: true);
      }
    },
  );

  testWidgets(
    'overscan reveal repaints, retains resolution-only fallback, and reclaims parked pixels',
    (tester) async {
      final members = [2], ink = Ink(members);
      Widget show(bool visible, double scale) => Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          child: SizedBox.fromSize(
            size: size,
            child: SettledTile(
              size: size,
              physicalScale: scale,
              painter: ink,
              worldRect: world,
              worldViewport: visible ? world : world.shift(const Offset(16, 0)),
            ),
          ),
        ),
      );
      await tester.pumpWidget(show(false, 1));
      expect(SettledTiles.visibleTiles, 0);
      expect(SettledTiles.fallbackRecordings, 0);
      await tester.pumpWidget(show(true, 1));
      expect(SettledTiles.visibleTiles, 1);
      expect(SettledTiles.fallbackRecordings, 1);
      await tester.pumpWidget(show(true, 2));
      expect((await pixels(tester))[2], 128);
      expect(SettledTiles.fallbackRecordings, 1);
      expect(SettledTiles.zoomPictureDrops, 0);
      await tester.runAsync(() async {
        // The real scheduler uses wall time for its post-interaction cooldown.
        await Future<void>.delayed(const Duration(milliseconds: 150));
        await SettledTiles.debugRunQueuedJob();
      });
      await tester.pump();
      expect(SettledTiles.generated, 1, reason: SettledTiles.report);
      await tester.pumpWidget(const SizedBox());
      expect(SettledTiles.detachedBytes, greaterThan(0));
      await tester.pumpWidget(show(false, 2));
      expect(SettledTiles.detachedHits, 0);
      expect(SettledTiles.offscreenRestoreSkips, greaterThan(0));
      await tester.pumpWidget(show(true, 2));
      expect(SettledTiles.detachedHits, 1);
      expect(SettledTiles.generated, 1, reason: SettledTiles.report);
      expect((await pixels(tester))[2], 128);
      await tester.pumpWidget(const SizedBox());
      expect(SettledTiles.mountedTiles, 0);
    },
  );
  testWidgets(
    'a detail-only fallback preview never supplies the refined bake',
    (tester) async {
      final members = [2];
      Widget show(bool fine) => Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          child: SizedBox.fromSize(
            size: size,
            child: SettledTile(
              painter: DetailInk(members, fine),
              size: size,
              physicalScale: fine ? 2 : 1,
              worldRect: world,
              worldViewport: world,
            ),
          ),
        ),
      );
      await tester.pumpWidget(show(false));
      expect((await pixels(tester))[2], 96);
      await tester.pumpWidget(show(true));
      expect((await pixels(tester))[2], 96);
      expect(SettledTiles.fallbackRecordings, 1);
      expect(SettledTiles.zoomPictureDrops, 0);
      await tester.runAsync(SettledTiles.debugRunQueuedJob);
      await tester.pump();
      expect(SettledTiles.generated, 1);
      expect(SettledTiles.fallbackBakeReuses, 0);
      expect((await pixels(tester))[2], 128);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
