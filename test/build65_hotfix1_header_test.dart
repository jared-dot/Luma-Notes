import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/board.dart';
import 'package:notes/editor.dart';
import 'package:notes/main.dart' show themeFor;
import 'package:notes/model.dart';

const _safe = EdgeInsets.only(top: 24, bottom: 16);
const _noteViewport = ValueKey('note-document-viewport');
const _boardViewport = ValueKey('board-content-viewport');

Widget _app(Vault vault, Widget child) => MaterialApp(
  theme: themeFor(vault, true),
  localizationsDelegates: const [
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    q.FlutterQuillLocalizations.delegate,
  ],
  builder: (context, body) => MediaQuery(
    data: MediaQuery.of(context).copyWith(padding: _safe, viewPadding: _safe),
    child: body!,
  ),
  home: child,
);

void _checkOverlay(WidgetTester tester, Key viewportKey, double height, Color tint) {
  final viewport = find.byKey(viewportKey);
  final edge = find.byType(LunaGlassEdge);
  expect(viewport, findsOneWidget);
  expect(edge, findsOneWidget);
  final root = tester.getRect(find.byType(Scaffold));
  expect(tester.getRect(viewport).top, closeTo(root.top, .01));
  expect(tester.getRect(edge).top, closeTo(root.top, .01));
  expect(tester.getRect(edge).height, closeTo(height, .01));
  expect(tester.getRect(edge).left, closeTo(root.left, .01));
  expect(tester.getRect(edge).right, closeTo(root.right, .01));
  final ignored = find.descendant(of: edge, matching: find.byType(IgnorePointer));
  expect(tester.widget<IgnorePointer>(ignored).ignoring, isTrue);
  final box = tester.widget<DecoratedBox>(find.descendant(
    of: edge, matching: find.byType(DecoratedBox),
  ));
  final gradient = (box.decoration as BoxDecoration).gradient! as LinearGradient;
  expect(gradient.begin, Alignment.topCenter);
  expect(gradient.end, Alignment.bottomCenter);
  expect(gradient.stops, [0.0, .35, .70, 1.0]);
  expect(gradient.colors, [for (final a in [.95, .9025, .4275, 0.0]) tint.withValues(alpha: a)]);
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('Note editor uses the phone overlay across tablet rotation and split screen', (tester) async {
    final dir = Directory.systemTemp.createTempSync('notes65-header');
    final vault = Vault(File('${dir.path}/vault.json'))..autoSync = false;
    vault.preferences['amoledBlack'] = true;
    vault.preferences['nativeInk'] = false;
    final note = newNote(folder: '', handwritten: false, title: 'Header test');
    note['pages'][0]['delta'] = [{'insert': 'Example document\n'}];
    vault.save(note);
    final oldPlatform = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 840);
    try {
      await tester.pumpWidget(_app(vault, NoteEditor(vault: vault, record: note)));
      await tester.pumpAndSettle();
      final state = tester.state(find.byType(NoteEditor));
      // Check initial page clearance before any resize or zoom correction.
      expect(tester.getRect(find.byKey(const ValueKey('document-page-0'))).top,
        greaterThanOrEqualTo(_safe.top + 56));
      for (final size in [const Size(390, 840), const Size(800, 1200), const Size(1200, 800), const Size(580, 800)]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        _checkOverlay(tester, _noteViewport, 150, const Color(0xff18181b));
        expect(tester.state(find.byType(NoteEditor)), same(state));
        if (size.width >= 720 && size.shortestSide >= 600) {
          expect(find.byTooltip('Page sidebar'), findsOneWidget);
          expect(find.byTooltip('Previous page'), findsOneWidget);
        }
      }
      // Use the actual existing drawing-mode control, not a second header.
      tester.view.physicalSize = const Size(1200, 800);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Drawing mode').hitTestable());
      await tester.pumpAndSettle();
      _checkOverlay(tester, _noteViewport, 150, const Color(0xff18181b));
      expect(tester.state(find.byType(NoteEditor)), same(state));
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      debugDefaultTargetPlatformOverride = oldPlatform;
      vault.dispose();
      dir.deleteSync(recursive: true);
    }
  });

  testWidgets('Windows retains reserved Note editor header without a fade', (tester) async {
    final dir = Directory.systemTemp.createTempSync('notes65-win-header');
    final vault = Vault(File('${dir.path}/vault.json'))..autoSync = false;
    final note = newNote(folder: '', handwritten: false, title: 'Desktop test');
    note['pages'][0]['delta'] = [{'insert': 'Example document\n'}];
    vault.save(note);
    final oldPlatform = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 800);
    try {
      await tester.pumpWidget(_app(vault, NoteEditor(vault: vault, record: note)));
      await tester.pumpAndSettle();
      expect(find.byType(LunaGlassEdge), findsNothing);
      expect(tester.getRect(find.byKey(_noteViewport)).top, closeTo(_safe.top + 56, .01));
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      debugDefaultTargetPlatformOverride = oldPlatform;
      vault.dispose();
      dir.deleteSync(recursive: true);
    }
  });

  testWidgets('Creative Board preserves full-bleed canvas and header policy on resize', (tester) async {
    final dir = Directory.systemTemp.createTempSync('notes65-board-header');
    final vault = Vault(File('${dir.path}/vault.json'))..autoSync = false;
    vault.preferences['amoledBlack'] = true;
    vault.preferences['nativeInk'] = false;
    final record = newBoard()..['title'] = 'Board header test';
    vault.save(record);
    final oldPlatform = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1200);
    try {
      // The real board load performs filesystem I/O; isolate its cache and
      // pump until the actual workspace is mounted instead of assuming timing.
      await tester.runAsync(() async {
        await tester.pumpWidget(_app(vault, BoardEditor(vault: vault, record: record,
          cacheDirectory: Directory('${dir.path}/preview-cache'))));
        final deadline = DateTime.now().add(const Duration(seconds: 10));
        while (find.byKey(_boardViewport).evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();
      final state = tester.state(find.byType(BoardEditor));
      for (final size in [const Size(800, 1200), const Size(1200, 800), const Size(390, 840)]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        _checkOverlay(tester, _boardViewport, 155, Colors.black);
        expect(tester.state(find.byType(BoardEditor)), same(state));
      }
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      tester.view.physicalSize = const Size(1200, 800);
      // Rebuild the existing state under the desktop policy.
      await tester.pumpWidget(_app(vault, BoardEditor(vault: vault, record: record,
        cacheDirectory: Directory('${dir.path}/preview-cache'))));
      await tester.pumpAndSettle();
      expect(find.byType(LunaGlassEdge), findsNothing);
      expect(tester.getRect(find.byKey(_boardViewport)).top, closeTo(_safe.top + 56, .01));
      expect(tester.state(find.byType(BoardEditor)), same(state));
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      debugDefaultTargetPlatformOverride = oldPlatform;
      vault.dispose();
      dir.deleteSync(recursive: true);
    }
  });

  testWidgets('the shared fade does not consume pointer input', (tester) async {
    var presses = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Stack(children: [
      Positioned.fill(child: Listener(behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => presses++, child: const SizedBox.expand())),
      const Positioned(top: 0, left: 0, right: 0, child: LunaGlassEdge(height: 150)),
    ]))));
    await tester.tapAt(const Offset(200, 100));
    expect(presses, 1);
  });
}
