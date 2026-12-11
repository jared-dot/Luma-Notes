import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/settled_tiles.dart';
import 'build51_tile_performance_test.dart' show Ink;

const tileSize = Size.square(384);

Widget canvas(
  GlobalKey viewport,
  List<List<int>> tiles, {
  bool clipFirst = false,
}) {
  return Directionality(
    textDirection: TextDirection.ltr,
    child: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        key: viewport,
        width: 256,
        height: 256,
        child: ClipRect(
          child: Stack(
            children: [
              for (final (i, members) in tiles.indexed)
                Positioned(
                  key: ObjectKey(members),
                  // The hidden tile still falls within the 800px display.
                  left: i == 0 && clipFirst ? 300 : (i % 4) * 64.0,
                  top: (i ~/ 4) * 64.0,
                  width: 64,
                  height: 64,
                  child: FittedBox(
                    child: SizedBox.fromSize(
                      size: tileSize,
                      child: SettledTile(
                        painter: Ink(members),
                        size: tileSize,
                        physicalScale: 2,
                        viewportKey: viewport,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  for (final clip in [true, false]) {
    testWidgets(
      clip
          ? 'clipped resident makes room for full resolution'
          : 'visible overflow retains coverage and refines with headroom',
      (tester) async {
        tester.view.physicalSize = const Size(800, 600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SettledTiles.clear();
        SettledTiles.resetMetrics();
        addTearDown(SettledTiles.clear);
        final viewport = GlobalKey();
        final full = SettledTiles.estimatedBytes(tileSize, 2);
        final half = SettledTiles.estimatedBytes(tileSize, 1);
        final capacity =
            SettledTiles.memoryBudgetFor(tester.view.physicalSize) ~/ full;
        final tiles = List.generate(capacity + 1, (i) => [i]);
        Future<void> job() async {
          await tester.runAsync(SettledTiles.debugRunQueuedJob);
          await tester.pump();
          expect(
            SettledTiles.bytes + SettledTiles.detachedBytes,
            lessThanOrEqualTo(SettledTiles.maxBytes),
          );
        }

        await tester.pumpWidget(
          canvas(viewport, tiles.take(capacity).toList()),
        );
        for (var i = 0; i < capacity; i++) {
          await job();
        }
        expect(SettledTiles.bytes, capacity * full);
        final builds = SettledTiles.generated,
            fallback = SettledTiles.fullFallback;
        await tester.pumpWidget(canvas(viewport, tiles, clipFirst: clip));
        expect(SettledTiles.fullFallback, greaterThan(fallback));
        await job();
        if (clip) {
          expect(SettledTiles.generated, builds + 1);
          expect(SettledTiles.evictions, 1);
          expect(SettledTiles.bytes, capacity * full);
        } else {
          // One resident gets a guarded half-scale replacement, then the newly
          // visible tile fits. No visible texture is evicted to achieve this.
          await job();
          expect(SettledTiles.evictions, 0);
          expect(SettledTiles.bytes, (capacity - 1) * full + 2 * half);
          final covered = SettledTiles.fullFallback;
          for (var i = 0; i < 4; i++) {
            await tester.pumpWidget(canvas(viewport, tiles));
            await job();
          }
          expect(SettledTiles.generated, builds + 2);
          expect(SettledTiles.fullFallback, covered);
          final display = tester
              .widget<CustomPaint>(
                find.descendant(
                  of: find.byKey(ObjectKey(tiles.last)),
                  matching: find.byType(CustomPaint),
                ),
              )
              .painter!;
          final recorder = ui.PictureRecorder();
          display.paint(
            Canvas(recorder)..translate(-tiles.last.single.toDouble(), 0),
            tileSize,
          );
          final picture = recorder.endRecording();
          final alpha = await tester.runAsync(() async {
            final image = await picture.toImage(2, 1);
            try {
              final data = await image.toByteData();
              return [data!.getUint8(3), data.getUint8(7)];
            } finally {
              image.dispose();
              picture.dispose();
            }
          });
          expect(alpha, [128, 0]);
          // Just crossing back below the budget must not trigger upgrades.
          final nearBudget = tiles
              .where((members) => members != tiles[1])
              .toList();
          await tester.pumpWidget(canvas(viewport, nearBudget));
          await job();
          expect(SettledTiles.generated, builds + 2);
          final remaining = [tiles.first, tiles.last];
          await tester.pumpWidget(canvas(viewport, remaining));
          await job();
          await job();
          expect(SettledTiles.bytes, remaining.length * full);
          expect(SettledTiles.evictions, 0);
        }
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
