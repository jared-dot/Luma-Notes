import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/board_spatial_index.dart';
import 'package:notes/creative_board_model.dart';
import 'package:notes/settled_tiles.dart';

const size = Size(16, 16);
const world = Rect.fromLTWH(0, 0, 16, 16);

class Ink extends AppendableTilePainter {
  Ink(this.members, {this.dark = false, this.valid, this.waitForIdentity});
  final List<int> members;
  final bool dark;
  final bool Function()? valid;
  final Future<void>? waitForIdentity;
  int preparations = 0;
  @override
  Object get identityMembership => members;
  @override
  Object get identityStyle => dark;
  @override
  bool get cacheSnapshotValid => valid?.call() ?? true;
  @override
  Future<String?> prepareIdentity(bool Function() current) async {
    preparations++;
    if (waitForIdentity != null) await waitForIdentity;
    return '$dark:${members.join(',')}';
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final x in members) {
      canvas.drawRect(
        Rect.fromLTWH(x.toDouble(), 0, 1, 16),
        Paint()
          ..color = dark ? const Color(0x80000000) : const Color(0x80ff0000),
      );
    }
  }

  @override
  bool shouldRepaint(Ink old) => members != old.members || dark != old.dark;
  @override
  CustomPainter? appendedSince(Ink old) {
    if (dark != old.dark ||
        members.length <= old.members.length ||
        !SettledTiles.isPrefix(old.members, members, (a, b) => a == b))
      return null;
    return Ink(members.sublist(old.members.length), dark: dark);
  }
}

Widget tile(Ink ink, {double scale = 1, Object? scene}) => Directionality(
  textDirection: TextDirection.ltr,
  child: Align(
    alignment: Alignment.topLeft,
    child: SizedBox.fromSize(
      size: size,
      child: SettledTile(
        size: size,
        physicalScale: scale,
        painter: ink,
        worldRect: world,
        previewScene: scene,
      ),
    ),
  ),
);

Future<List<int>> pixels(WidgetTester tester) async {
  final paint = tester
      .widget<CustomPaint>(
        find.descendant(
          of: find.byType(SettledTile),
          matching: find.byType(CustomPaint),
        ),
      )
      .painter!;
  final recorder = ui.PictureRecorder();
  paint.paint(Canvas(recorder), size);
  final picture = recorder.endRecording();
  return (await tester.runAsync(() async {
    final image = await picture.toImage(16, 16);
    try {
      final data = await image.toByteData();
      return [for (var x = 0; x < 16; x++) data!.getUint8(x * 4 + 3)];
    } finally {
      image.dispose();
      picture.dispose();
    }
  }))!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SettledTiles.clear();
    SettledTiles.resetMetrics();
  });
  tearDown(SettledTiles.clear);

  testWidgets(
    'first paint uses vectors, warm remount promotes once without a bake',
    (tester) async {
      final members = [1], first = Ink(members);
      await tester.pumpWidget(tile(first));
      expect(first.preparations, 0);
      expect(SettledTiles.fullFallback, 1);
      expect(SettledTiles.fallbackRecordings, 1);
      await tester.runAsync(SettledTiles.debugRunQueuedJob);
      await tester.pump();
      expect(first.preparations, 1);
      expect(SettledTiles.fallbackBakeReuses, 1);
      expect(SettledTiles.generated, 1);
      final bytes = SettledTiles.bytes;
      expect(bytes, SettledTiles.estimatedBytes(size, 1));
      await tester.pumpWidget(const SizedBox());
      expect(SettledTiles.detachedBytes, bytes);
      expect(SettledTiles.bytes, 0);
      SettledTiles.resetMetrics();
      final second = Ink(members);
      await tester.pumpWidget(tile(second));
      expect(second.preparations, 0);
      expect(SettledTiles.identityReuses, 1);
      expect(SettledTiles.detachedHits, 1);
      expect(SettledTiles.hits, 1);
      expect(SettledTiles.fullFallback, 0);
      expect(SettledTiles.generated, 0);
      expect(SettledTiles.peakResident, bytes);
      expect(SettledTiles.peakDetached, bytes);
      expect(SettledTiles.detachedBytes, 0);
      await tester.pumpWidget(const SizedBox());
      final card = CreativeCard('a', 'Ink', 'ink', world);
      final board = CreativeBoardData('b', 'board')..cards.add(card);
      BoardSpatialIndex(board);
      final snapshot = board.renderRevision.value;
      final stale = Ink(
        members,
        valid: () => board.renderRevision.value == snapshot,
      );
      card.fields['width'] = '9';
      for (final changed in [
        tile(Ink(members, dark: true)),
        tile(Ink(members), scale: 2),
        tile(stale),
      ]) {
        await tester.pumpWidget(changed);
        expect(SettledTiles.detachedHits, 1);
        await tester.pumpWidget(const SizedBox());
      }
      var disposed = 0;
      final old = ui.Image.onDispose;
      ui.Image.onDispose = (image) {
        disposed++;
        old?.call(image);
      };
      try {
        SettledTiles.clear();
        SettledTiles.clear();
      } finally {
        ui.Image.onDispose = old;
      }
      expect(disposed, 1);
      expect(SettledTiles.bytes + SettledTiles.detachedBytes, 0);
    },
  );

  testWidgets('mutation while preparing a key discards the pending result', (
    tester,
  ) async {
    final card = CreativeCard('ink', 'Ink', 'ink', world);
    final board = CreativeBoardData('board', 'board')..cards.add(card);
    BoardSpatialIndex(board);
    final revision = board.renderRevision.value, ready = Completer<void>();
    final ink = Ink(
      [1],
      valid: () => board.renderRevision.value == revision,
      waitForIdentity: ready.future,
    );
    await tester.pumpWidget(tile(ink));
    final job = SettledTiles.debugRunQueuedJob();
    expect(ink.preparations, 1);
    card.title = 'edited';
    ready.complete();
    await job;
    expect(SettledTiles.identityPreparations, 0);
    expect(SettledTiles.generated, 0);
    expect(SettledTiles.bytes + SettledTiles.detachedBytes, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('parking tiles trims the oldest images at the existing budget', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const large = Size.square(384);
    final allocation = SettledTiles.estimatedBytes(large, 2);
    final budget = SettledTiles.memoryBudgetFor(tester.view.physicalSize);
    final count = budget ~/ allocation + 2;
    var disposed = 0;
    final old = ui.Image.onDispose;
    ui.Image.onDispose = (image) {
      if (image.width == 772) disposed++;
      old?.call(image);
    };
    try {
      for (var i = 0; i < count; i++) {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              child: SizedBox.fromSize(
                size: large,
                child: SettledTile(
                  painter: Ink([i]),
                  size: large,
                  physicalScale: 2,
                ),
              ),
            ),
          ),
        );
        await tester.runAsync(SettledTiles.debugRunQueuedJob);
        await tester.pumpWidget(const SizedBox());
        expect(SettledTiles.detachedBytes, lessThanOrEqualTo(budget));
      }
      expect(SettledTiles.generated, count);
      expect(disposed, count - budget ~/ allocation);
      SettledTiles.clear();
      expect(disposed, count);
    } finally {
      ui.Image.onDispose = old;
    }
  });

  testWidgets(
    'append picture chunks retain alpha and destructive edits drop old ink',
    (tester) async {
      var members = [0];
      await tester.pumpWidget(tile(Ink(members)));
      for (var x = 1; x <= 5; x++) {
        members = [...members, x];
        await tester.pumpWidget(tile(Ink(members)));
      }
      expect(SettledTiles.deltaChunkDraws, 0);
      await SettledTiles.debugRunQueuedJob();
      final recordings = SettledTiles.fallbackRecordings;
      expect(recordings, 1);
      expect(await pixels(tester), [
        ...List.filled(6, 128),
        ...List.filled(10, 0),
      ]);
      expect(SettledTiles.fallbackReuses, greaterThan(0));
      expect(SettledTiles.deltaChunkDraws, greaterThan(0));
      final replays = SettledTiles.deltaReplays;
      await pixels(tester);
      expect(SettledTiles.deltaReplays - replays, 1);
      await tester.pumpWidget(tile(Ink([5])));
      expect(await pixels(tester), [
        ...List.filled(5, 0),
        128,
        ...List.filled(10, 0),
      ]);
      expect(SettledTiles.fallbackRecordings, recordings + 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('hierarchy draw categories are exclusive', (tester) async {
    final scene = Object(), recorder = ui.PictureRecorder();
    Canvas(recorder).drawRect(world, Paint());
    final picture = recorder.endRecording();
    final image = (await tester.runAsync(() => picture.toImage(20, 20)))!;
    try {
      SettledTiles.debugRegisterPreview(image, scene, world);
      await tester.pumpWidget(tile(Ink([1]), scene: scene));
      expect(SettledTiles.hierarchyHits, 1);
      SettledTiles.invalidatePreviewRegion(
        scene,
        const Rect.fromLTWH(0, 0, 2, 16),
      );
      await pixels(tester);
      expect(SettledTiles.hierarchyPartial, 1);
      expect(SettledTiles.fullFallback, 0);
      expect(SettledTiles.hits, 0);
      expect(SettledTiles.fallbackRecordings, 1);
      await tester.pumpWidget(const SizedBox());
    } finally {
      SettledTiles.debugForgetPreview(image);
      image.dispose();
      picture.dispose();
    }
  });

  test(
    'in-place card edits retire snapshots and update persistent digests',
    () async {
      final card = CreativeCard(
        'a',
        'Ink',
        'a',
        world,
        points: const [Offset.zero],
      );
      final board = CreativeBoardData('b', 'board')..cards.add(card);
      BoardSpatialIndex(board);
      final captured = board.renderRevision.value;
      final before = await BoardSpatialIndex.prepareDigest(card);
      card.fields['width'] = '7';
      expect(board.renderRevision.value, isNot(captured));
      expect(await BoardSpatialIndex.prepareDigest(card), isNot(before));
      final fieldToken = card.renderIdentity;
      card.fields['width'] = '7';
      expect(card.renderIdentity, same(fieldToken));
      card.rect = world.shift(const Offset(2, 3));
      expect(card.renderIdentity, isNot(same(fieldToken)));
      final moved = board.renderRevision.value;
      card.fields.remove('width');
      expect(board.renderRevision.value, greaterThan(moved));
    },
  );

  test(
    'zoom matches frame numbers, counts gaps and resets pending samples',
    () {
      SettledTiles.setZoomMetrics(true);
      final n = ui.PlatformDispatcher.instance.frameData.frameNumber + 10;
      SettledTiles.debugMarkZoomFrame(n, false);
      SettledTiles.debugMarkZoomFrame(n + 1, true);
      SettledTiles.recordZoomFrames([
        ui.FrameTiming(
          frameNumber: n + 1,
          vsyncStart: 11,
          buildStart: 12,
          buildFinish: 13,
          rasterStart: 14,
          rasterFinish: 15,
          rasterFinishWallTime: 16,
        ),
      ]);
      expect(SettledTiles.zoomReport, contains('1 unmatched'));
      expect(SettledTiles.zoomReport, contains('out: 1 frames'));
      expect(SettledTiles.zoomReport, contains('in: no matched frames'));
      SettledTiles.debugMarkZoomFrame(n + 2, true);
      SettledTiles.resetMetrics();
      expect(SettledTiles.zoomReport, contains('0 unmatched / 0 awaiting'));
      expect(SettledTiles.zoomReport, contains('out: no matched frames'));
      SettledTiles.setZoomMetrics(false);
    },
  );
}
