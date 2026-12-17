import 'package:notes/main.dart' show Library;
import 'package:notes/sync.dart';
import 'dart:convert';
import 'package:notes/editor.dart'
    show NoteEditor, prepareNoteOpening, prepareNoteOpeningForPage;
import 'package:notes/desktop_workspace.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:notes/attachment_layout.dart' show deltaLayoutText;
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:notes/model.dart';
import 'package:notes/spatial_editor.dart';

Json legacyList(String folder) => newNote(folder: folder, handwritten: false)
  ..['paperMode'] = 'long'
  ..['pages'] = [
    newPage(paperWidth: defaultDocumentPaperWidth, paperMode: 'long')
      ..['inlineVersion'] = 1
      ..['delta'] = [
        {
          'insert': '\n',
          'attributes': {'list': 'unchecked'},
        },
      ],
  ];

void beginLegacy(Vault v, Json note) {
  v.beginDraft(note);
  final index = jsonDecode(v.file.readAsStringSync());
  index['listStarters'] = [note['id']];
  v.file.writeAsStringSync(jsonEncode(index));
  v.load();
}

void main() {
  testWidgets('Plus creates a standard Letter note immediately', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync();
    final v = Vault(File('${dir.path}/vault.json'))..autoSync = false;
    final sync = SyncEngine(v);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1360, 860);
    try {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            q.FlutterQuillLocalizations.delegate,
          ],
          home: Library(
            vault: v,
            sync: sync,
            desktopWorkspaceEnabled: true,
            desktopPrepare: (args) async => prepareNoteOpeningForPage(args),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('New document'));
      await tester.pumpAndSettle();
      expect(find.text('List'), findsNothing);
      expect(find.byType(NoteEditor), findsOneWidget);
      final note = v.records.values.single;
      expect(note['paperMode'], 'letter');
      expect(isEmptyUntitledNote(note), true);
      expect(v.isDraft(note['id']), true);
    } finally {
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      sync.dispose();
      v.dispose();
      dir.deleteSync(recursive: true);
    }
  });
  List<Map<String, dynamic>> row(
    String label, {
    bool done = false,
    int depth = 0,
  }) => [
    {'insert': label},
    {
      'insert': '\n',
      'attributes': {
        'list': done ? 'checked' : 'unchecked',
        if (depth > 0) 'indent': depth,
      },
    },
  ];
  SpatialTextLayout layout(
    List<Map<String, dynamic>> d, {
    Map view = const {},
    double width = 240,
    TextDirection direction = TextDirection.ltr,
  }) {
    final l = SpatialTextLayout(
      [
        {...d.first, '_view': view},
        ...d.skip(1),
      ],
      const TextStyle(fontSize: 16, height: 1.25),
      direction,
    )..layout(width, []);
    addTearDown(l.dispose);
    return l;
  }

  for (final direction in TextDirection.values) {
    test('Metrics align nested wrapped checklist controls in $direction', () {
      final rows = [
        ...row('Top'),
        ...row('A longer item that wraps over several lines', depth: 1),
      ];
      rows[2]['attributes'] = {'size': '22'};
      final l = layout(rows, direction: direction, width: 205);
      expect(l.handles.length, 2);
      final first = l.fragments[1],
          line = first.painter.computeLineMetrics().first;
      expect(
        l.handles.last.rect.center.dy,
        closeTo(
          first.origin.dy + line.baseline + (line.descent - line.ascent) / 2,
          .01,
        ),
      );
      expect((l.handles.last.rect.left - l.handles.first.rect.left).abs(), 14);
      expect(l.fragments.length, greaterThan(2));
      for (final f in l.fragments.skip(2)) {
        expect(f.bounds.left, first.bounds.left);
        expect(f.bounds.right, first.bounds.right);
      }
    });
  }
  test(
    'Disclosure separates pending and completed, including all hidden and soft breaks',
    () {
      final rows = [...row('Done', done: true), ...row('Pending')];
      final l = layout(rows);
      expect(l.fragments.first.start, 5);
      final divider = l.handles.singleWhere((h) => h.disclosure);
      expect(
        divider.rect.top,
        greaterThanOrEqualTo(l.fragments.first.bounds.bottom),
      );
      expect(
        divider.rect.bottom,
        lessThanOrEqualTo(l.fragments.last.bounds.top),
      );
      final hidden = layout(rows, view: {'0': true});
      expect(hidden.height, lessThan(l.height));
      expect(hidden.handles.last.disclosure, true);
      final all = layout(row('Done', done: true), view: {'0': true});
      expect(all.handles.single.disclosure, true);
      expect(all.fragments, isEmpty);
      final continuation = layout(
        rows,
        view: {
          'owners': [false],
          'totals': [2],
        },
      );
      expect(continuation.handles.where((h) => h.disclosure), isEmpty);
      final kept = layout(rows, view: {'keep': true});
      expect(kept.fragments.first.start, 0);
      expect(kept.handles.last.disclosure, true);
    },
  );
  test(
    'Pending children retain their checked parent and separate prose anchors keep visibility',
    () {
      final group = [...row('Parent', done: true), ...row('Child', depth: 1)];
      final l = layout(group, view: {'0': true});
      expect(l.fragments.length, 2);
      final second = [
        {'insert': 'Heading\n'},
        ...row('Done', done: true),
      ];
      expect(
        ChecklistSummary(second, false).keys.last,
        ChecklistSummary([...group, ...second], false).keys.last,
      );
    },
  );

  for (final desktop in [false, true]) {
    testWidgets(
      'Untouched legacy starter opens focused and closes cleanly (desktop=$desktop)',
      (tester) async {
        final temp = Directory.systemTemp.createTempSync();
        final v = Vault(File('${temp.path}/vault.json'))..autoSync = false;
        v.preferences['nativeInk'] = false;
        final note = legacyList('');
        final lease = desktop ? DesktopEditorLease(() => false) : null;
        beginLegacy(v, note);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = desktop
            ? const Size(1200, 800)
            : const Size(390, 844);
        try {
          final prepared = prepareNoteOpening(note);
          expect(sameDocumentContent(note, prepared['note']), true);
          await tester.pumpWidget(
            MaterialApp(
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
                q.FlutterQuillLocalizations.delegate,
              ],
              home: NoteEditor(
                vault: v,
                record: note,
                prepared: prepared,
                desktopLease: lease,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byType(Checkbox).hitTestable(), findsOneWidget);
          final page = tester.widget<SpatialPageEditor>(
            find.byType(SpatialPageEditor).first,
          );
          expect(page.focus.hasFocus, true);
          expect(page.controller.selection.extentOffset, 0);
          lease?.flush?.call();
          await tester.pumpWidget(const SizedBox());
          await tester.pumpAndSettle();
          expect(v.finalizeDraft(note['id']), true);
          expect(v.records, isEmpty);
        } finally {
          tester.view.resetDevicePixelRatio();
          tester.view.resetPhysicalSize();
          v.dispose();
          temp.deleteSync(recursive: true);
        }
      },
    );
  }

  test('Joined flow edits preserve nested moves and stop at prose', () {
    final stream = <dynamic>[
      {'insert': 'Parent'},
      {
        'insert': '\n',
        'attributes': {'list': 'unchecked'},
      },
      {
        'insert': 'Child',
        'attributes': {'bold': true},
      },
      {
        'insert': '\n',
        'attributes': {'list': 'checked', 'indent': 1},
      },
      {'insert': 'Next'},
      {
        'insert': '\n',
        'attributes': {'list': 'unchecked'},
      },
      {'insert': 'Body\nOther'},
      {
        'insert': '\n',
        'attributes': {'list': 'checked'},
      },
    ];
    expect(editFlowChecklist(stream, 0, 'move', false, destination: 13), 5);
    expect(deltaLayoutText(stream), 'Next\nParent\nChild\nBody\nOther\n');
    expect(stream.toString(), contains('bold'));
    expect(editFlowChecklist(stream, 8, 'delete', false), 5);
    expect(deltaLayoutText(stream), 'Next\nParent\nBody\nOther\n');
    expect(stream.last['attributes']['list'], 'checked');
    expect(
      editFlowChecklist(stream, 1, 'move', false, destination: 18),
      isNull,
    );
  });
  test('Synthetic page terminator contributes no second completion', () {
    final fragment = [
      {'insert': 'first half'},
      {
        'insert': '\n',
        'attributes': {'list': 'checked'},
      },
    ];
    expect(ChecklistSummary(fragment, true).counts, [0]);
    expect(ChecklistSummary(fragment, false).counts, [1]);
  });
  test(
    'Edited then reverted legacy starter survives close and crash recovery',
    () {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/index.json');
      final v = Vault(file);
      final n = legacyList('');
      beginLegacy(v, n);
      v.observeDraftEdit({...n, 'title': 'Work'});
      v.observeDraftEdit(n);
      expect(v.finalizeDraft(n['id']), false);
      final next = Vault(file)..load();
      expect(next.records.containsKey(n['id']), true);
      expect(next.finalizeDraft(n['id']), false);
    },
  );

  test('Legacy starter recovery is scoped to the draft ledger', () {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/index.json');
    final v = Vault(file);
    final note = legacyList('');
    expect(note['kind'], 'note');
    expect(note['paperMode'], 'long');
    expect(newNote(folder: '', handwritten: false)['paperMode'], 'letter');
    expect(isEmptyUntitledNote(note), false);
    beginLegacy(v, note);
    final ordinary = legacyList('');
    v.beginDraft(ordinary);
    final recovered = Vault(file)..load();
    recovered.finalizeDraft(note['id']);
    recovered.finalizeDraft(ordinary['id']);
    expect(recovered.records.containsKey(note['id']), false);
    expect(recovered.records.containsKey(ordinary['id']), true);
  });
  testWidgets('Toggle and hide in mixed text preserve canonical rich content', (
    tester,
  ) async {
    final page = newPage();
    page['delta'] = [
      {'insert': 'Intro\n'},
      {
        'insert': 'A',
        'attributes': {'bold': true},
      },
      {
        'insert': '\n',
        'attributes': {'list': 'unchecked'},
      },
      {'insert': 'Middle\nB'},
      {
        'insert': '\n',
        'attributes': {'list': 'unchecked'},
      },
    ];
    final c = SpatialQuillController(
      document: q.Document.fromJson(page['delta']),
      selection: const TextSelection.collapsed(offset: 0),
    );
    final prefs = <String, dynamic>{};
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SpatialPageEditor(
            surfaceKey: GlobalKey(),
            controller: c,
            focus: FocusNode(),
            page: page,
            attachment: (_, __) => const SizedBox(),
            minHeight: 500,
            editable: true,
            showCursor: true,
            taskKey: 'test',
            preferences: prefs,
            savePreference: (k, v) => prefs[k] = v,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Checkbox), findsNWidgets(2));
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    final before = c.document.toDelta().toJson();
    expect(before.toString(), contains('bold'));
    expect(before.toString(), contains('checked'));
    await tester.tap(find.textContaining('1 completed'));
    await tester.pumpAndSettle();
    expect(find.byType(Checkbox), findsOneWidget);
    expect(c.document.toDelta().toJson(), before);
    expect(c.document.toPlainText(), 'Intro\nA\nMiddle\nB\n');
  });
}
