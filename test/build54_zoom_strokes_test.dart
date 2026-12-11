import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/editor.dart';
import 'package:notes/settled_tiles.dart';

Map<String, dynamic> stroke(int n, {String tool = 'pen'}) => {
  'tool': tool,
  'width': 2.0,
  'color': 0xff202020,
  'pressureWidth': true,
  'points': [
    for (var i = 0; i < n; i++)
      [.1 + .8 * i / n, 20.0 + (i % 11) * .1, .3 + (i % 7) * .1],
  ],
};

bool draw(
  List strokes,
  double scale, {
  bool preview = false,
  bool dark = false,
  double dpr = 1,
  double width = 100,
}) {
  final recorder = ui.PictureRecorder();
  final exact = InkPainter(
    strokes,
    dark: dark,
    scale: scale,
    dpr: dpr,
  ).paintStrokes(Canvas(recorder), Size(width, 100), zoomPreview: preview);
  recorder.endRecording().dispose();
  return exact;
}

class _PreviewStroke extends AppendableTilePainter {
  _PreviewStroke(this.ink);
  final InkPainter ink;
  @override
  bool paintFallbackRegion(Canvas canvas, Size size, Rect region) =>
      ink.paintStrokes(canvas, size, zoomPreview: true);
  @override
  void paint(Canvas canvas, Size size) => ink.paint(canvas, size);
  @override
  bool shouldRepaint(_PreviewStroke previous) =>
      ink.shouldRepaint(previous.ink);
  @override
  CustomPainter? appendedSince(_PreviewStroke previous) => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    InkPainter.clearCache();
    SettledTiles.clear();
    SettledTiles.resetMetrics();
  });
  tearDown(() {
    SettledTiles.clear();
    InkPainter.clearCache();
  });

  test('simplified tiers share the source budget without repeated recording', () {
    final strokes = List.generate(4, (_) => {
      ...stroke(2),
      'points': [for (var i = 0; i < 16000; i++) [.1 + .8 * i / 16000, 20.0, .6]],
    });
    for (final scale in [.7, .4, .7, .4, .2, .7, .2]) {
      expect(draw(strokes, scale), isTrue);
    }
    expect(SettledTiles.strokeRecordings, 12); // four pictures per tier
    expect(SettledTiles.strokeEvictions, 0);
    expect(InkPainter.cachedSourceSamples, 64000);
    expect(InkPainter.cachedSamples, lessThan(64000));
    expect(SettledTiles.strokeRecordedSamples, InkPainter.cachedSamples);
    InkPainter.invalidate(strokes);
    expect(InkPainter.cachedSamples, 0);
    expect(InkPainter.cachedSourceSamples, 0);
  });

  test('gesture previews reuse finer pictures and exact bakes remain exact', () {
    final strokes = List.generate(4, (_) => stroke(16000));
    draw(strokes, .7);
    final retained = InkPainter.cachedSamples;
    expect(retained, lessThanOrEqualTo(64000));
    for (final scale in [.4, .2, .4, .2, .7, .2]) {
      expect(draw(strokes, scale, preview: true), scale == .7);
    }
    expect(SettledTiles.strokeRecordings, 4);
    expect(SettledTiles.strokeLodRuns, 4);
    expect(SettledTiles.strokeLodSamples, 64000);
    expect(SettledTiles.strokePreviewHits, 20);
    expect(SettledTiles.strokeEvictions, 0);
    expect(InkPainter.cachedSamples, retained);
    expect(InkPainter.cachedSourceSamples, 64000);
    expect(draw(strokes, 1), isTrue);
    expect(SettledTiles.strokeRecordings, 8);
    expect(InkPainter.cachedSamples, lessThanOrEqualTo(120000));
    expect(InkPainter.cachedSourceSamples, 64000);
  });

  test('pressure evicts redundant coarser variants before unique fine pictures', () {
    final strokes = List.generate(4, (_) => {
      ...stroke(2),
      'points': [for (var i = 0; i < 16000; i++) [.1 + .8 * i / 16000, 20.0, i.isEven ? .08 : 1.0]],
    });
    draw(strokes, 1);
    draw(strokes, .7);
    expect(SettledTiles.strokeEvictions, greaterThan(0));
    expect(SettledTiles.strokeRedundantEvictions, SettledTiles.strokeEvictions);
    final recorded = SettledTiles.strokeRecordings;
    draw(strokes, 1);
    expect(SettledTiles.strokeRecordings, recorded);
    expect(InkPainter.cachedSourceSamples, 64000);
    expect(InkPainter.cachedSamples, lessThanOrEqualTo(120000));
    InkPainter.clearCache();
    expect(InkPainter.cachedSamples, 0);
    expect(InkPainter.cachedSourceSamples, 0);
  });

  test('distinct source strokes remain bounded even when simplified heavily', () {
    final strokes = List.generate(8, (_) => {
      ...stroke(2),
      'points': [for (var i = 0; i < 16000; i++) [.1 + .8 * i / 16000, 20.0, .6]],
    });
    draw(strokes, .2);
    expect(InkPainter.cachedSamples, lessThan(120000));
    expect(InkPainter.cachedSourceSamples, 112000);
    expect(SettledTiles.strokeEvictions, 1);
  });

  test(
    'alternate stroke pictures require matching style, geometry and immutable content',
    () {
      final s = stroke(12);
      draw([s], .7);
      expect(draw([s], .4, preview: true), isFalse);
      expect(draw([s], .4, preview: true, dark: true), isTrue);
      expect(draw([s], .4, preview: true, width: 110), isTrue);
      expect(draw([s], .4, preview: true, dpr: 2), isTrue);
      expect(
        draw([s], 1, preview: true),
        isTrue,
      ); // no coarser substitute for full detail
      InkPainter.invalidate([s]);
      s['points'] = [
        [.1, 30, .3],
        [.2, 50, .9],
      ];
      expect(draw([s], 1, preview: true), isTrue);
      expect(SettledTiles.strokePreviewHits, 1);

      final pencil = stroke(12, tool: 'pencil');
      draw([pencil], .2);
      final cold = SettledTiles.strokeRecordings;
      expect(draw([pencil], 1, preview: true), isTrue);
      expect(SettledTiles.strokeRecordings, cold);
    },
  );

  testWidgets(
    'small windows keep the grid during repeated crossings and settle to the final detail',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      final ink = [stroke(40)], scene = Object();
      bool busy = false;
      Widget layer(double scale) => Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          child: SizedBox(
            width: 200,
            height: 200,
            child: CompletedInkLayer(
              strokes: ink,
              immutableStrokes: true,
              dark: false,
              scale: scale,
              isBusy: () => busy,
              sharedPreviewScene: scene,
              region: const Rect.fromLTWH(0, 0, 200, 200),
            ),
          ),
        ),
      );
      await tester.pumpWidget(layer(.4));
      await tester.runAsync(SettledTiles.debugRunQueuedJob);
      await tester.pump();
      expect(SettledTiles.generated, 1);
      busy = true;
      expect(SettledTiles.strokeLodRuns, 1);
      for (final scale in [1.1, .19, 1.0, .18, 1.0]) {
        await tester.pumpWidget(layer(scale));
        await tester.pump(const Duration(milliseconds: 220));
      }
      expect(SettledTiles.noteGridTransitions, 0);
      expect(SettledTiles.noteDetailTransitions, 0);
      expect(SettledTiles.strokeRecordings, 1);
      busy = false;
      await tester.pump(const Duration(milliseconds: 210));
      expect(SettledTiles.noteDetailTransitions, 1);
      final tile = tester.widget<SettledTile>(find.byType(SettledTile));
      final recorder = ui.PictureRecorder();
      tile.painter.paint(Canvas(recorder), tile.size);
      recorder.endRecording().dispose();
      expect(SettledTiles.strokeLodRuns, 1);
      expect(SettledTiles.strokeRecordings, 2);
      expect(draw(ink, 1, width: 200), isTrue);
      expect(SettledTiles.strokeRecordings, 2);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'large exposed windows coarsen once without preparing a new stroke tier',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      final ink = [stroke(80)], scene = Object();
      Widget layer(double scale) => Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          child: SizedBox(
            width: 640,
            height: 480,
            child: CompletedInkLayer(
              strokes: ink,
              dark: false,
              scale: scale,
              immutableStrokes: true,
              sharedPreviewScene: scene,
              isBusy: () => true,
              region: const Rect.fromLTWH(0, 0, 640, 480),
            ),
          ),
        ),
      );
      await tester.pumpWidget(layer(16));
      expect(
        tester
            .widgetList<SettledTile>(find.byType(SettledTile))
            .first
            .worldRect!
            .width,
        32,
      );
      await tester.pumpWidget(layer(.4));
      expect(SettledTiles.noteGridTransitions, 1);
      final count = SettledTiles.strokeRecordings;
      for (final scale in [.9, .3, .85, .4]) {
        await tester.pumpWidget(layer(scale));
      }
      expect(SettledTiles.noteGridTransitions, 1);
      expect(SettledTiles.noteDetailTransitions, 0);
      expect(SettledTiles.strokeRecordings, count);
      expect(SettledTiles.strokeLodRuns, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'idle bake cannot reuse a fallback recorded with an alternate stroke tier',
    (tester) async {
      final strokes = [stroke(60)];
      draw(strokes, 1);
      final painter = _PreviewStroke(
        InkPainter(strokes, dark: false, scale: .4),
      );
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            child: SizedBox.square(
              dimension: 100,
              child: SettledTile(
                size: const Size.square(100),
                physicalScale: 1,
                painter: painter,
              ),
            ),
          ),
        ),
      );
      expect(SettledTiles.strokePreviewHits, 1);
      expect(SettledTiles.strokeLodRuns, 0);
      await tester.runAsync(SettledTiles.debugRunQueuedJob);
      await tester.pump();
      expect(SettledTiles.generated, 1);
      expect(SettledTiles.strokeLodRuns, 1);
      expect(SettledTiles.fallbackBakeReuses, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
