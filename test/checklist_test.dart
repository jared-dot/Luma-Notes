import 'package:notes/editor.dart' show NoteEditor, prepareNoteOpening;
import 'package:notes/desktop_workspace.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:notes/attachment_layout.dart' show deltaLayoutText;
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:notes/model.dart';
import 'package:notes/spatial_editor.dart';

void main() {
  for (final desktop in [false, true]) {
    testWidgets(
      'Untouched List opens focused and closes cleanly (desktop=$desktop)',
      (tester) async {
        final temp = Directory.systemTemp.createTempSync();
        final v = Vault(File('${temp.path}/vault.json'))..autoSync = false;
        v.preferences['nativeInk'] = false;
        final note = newChecklist('');
        final lease = desktop ? DesktopEditorLease(() => false) : null;
        v.beginDraft(note, listStarter: true);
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
  test('Edited then reverted List survives close and crash recovery', () {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/index.json');
    final v = Vault(file);
    final n = newChecklist('');
    v.beginDraft(n, listStarter: true);
    v.observeDraftEdit({...n, 'title': 'Work'});
    v.observeDraftEdit(n);
    expect(v.finalizeDraft(n['id']), false);
    final next = Vault(file)..load();
    expect(next.records.containsKey(n['id']), true);
    expect(next.finalizeDraft(n['id']), false);
  });

  test('Shortcut starter recovery is scoped to the draft ledger', () {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/index.json');
    final v = Vault(file);
    final note = newChecklist('');
    expect(note['kind'], 'note');
    expect(note['paperMode'], 'long');
    expect(newNote(folder: '', handwritten: false)['paperMode'], 'letter');
    expect(isEmptyUntitledNote(note), false);
    v.beginDraft(note, listStarter: true);
    final ordinary = newChecklist('');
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
