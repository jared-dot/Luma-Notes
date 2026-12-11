import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/creative_board_model.dart';
import 'package:notes/hold_to_shape.dart';
import 'package:notes/luna_document_formats.dart';
import 'package:notes/model.dart';

void main() {
  test('raw Nextcloud JSON restores original identity without replacing a local record', () async {
    final dir=Directory.systemTemp.createTempSync('luna-recovery');
    final vault=Vault(File('${dir.path}/vault.json'));
    try {
      final note=newNote(folder:'',handwritten:true,title:'Recovered');
      final data=Uint8List.fromList(utf8.encode(jsonEncode(note)));
      final decoded=LunaNativePackage.decodeRecovery(data);
      expect(decoded,note);
      LunaNativePackage.restoreOriginal(vault,decoded);
      expect(vault.records[note['id']]?['pages'],note['pages']);
      expect(()=>LunaNativePackage.restoreOriginal(vault,decoded),throwsFormatException);
      expect(()=>LunaNativePackage.decodeRecovery(Uint8List.fromList(utf8.encode('{"x":47.'))),throwsFormatException);
      await Future<void>.delayed(Duration.zero);
    } finally {vault.dispose();dir.deleteSync(recursive:true);}
  });
  test('native .luna packages preserve a complete editable record', () {
    final record = <String, dynamic>{
      'id': 'test-note',
      'kind': 'note',
      'title': 'Draft & drawing',
      'pages': [
        {
          'delta': [
            {'insert': 'Editable hello\n'}
          ],
          'ink': [
            {
              'points': [
                [0.1, 12.0, 0.3],
                [0.2, 18.0, 0.8]
              ],
              'width': 2.0
            }
          ],
          'tables': [],
          'images': [],
          'audio': [],
          'height': 760.0
        }
      ]
    };
    final bytes = LunaNativePackage.encode(record);
    expect(bytes.take(2).toList(), [0x50, 0x4b]);
    final decoded = LunaNativePackage.decode(bytes);
    expect(decoded, record);
  });

  test('native import creates a durable editable copy without replacing the original', () async {
    final dir = Directory.systemTemp.createTempSync('luna-import');
    try {
      final file = File('${dir.path}/vault.json');
      final vault = Vault(file);
      final original = newNote(folder: '', handwritten: true, title: 'Devotions');
      final page = (original['pages'] as List).single as Map;
      page['delta'] = [{'insert': 'Recovered text\n'}];
      page['ink'] = [{'points': [[0.1, 12.0, 0.3], [0.2, 18.0, 0.8]], 'width': 2.0}];
      vault.save(original);
      final id = original['id'] as String;
      final before = copyJson(vault.records[id]!);
      LunaNativePackage.importAsCopy(vault, LunaNativePackage.encode(before));
      expect(vault.records.length, 2);
      expect(vault.records[id], before);
      final copied = vault.records.values.singleWhere((r) => r['id'] != id);
      expect(copied['pages'], before['pages']);
      expect(copied['title'], before['title']);
      expect(copied['trash'], isFalse);
      final reopened = Vault(file)..load();
      expect(reopened.records[copied['id']], copied);
      await Future<void>.delayed(Duration.zero);
    } finally {
      dir.deleteSync(recursive: true);
    }
  });

  test('raw Nextcloud JSON restores original identity without replacing an existing note', () async {
    final dir=Directory.systemTemp.createTempSync('luna-recovery');
    final vault=Vault(File('${dir.path}/vault.json'));
    try {
      final original=newNote(folder:'',handwritten:true,title:'Recovered');
      final id=original['id'] as String;
      final bytes=Uint8List.fromList(utf8.encode(jsonEncode(original)));
      final recovered=LunaNativePackage.decodeRecovery(bytes);
      LunaNativePackage.restoreOriginal(vault,recovered);
      expect(vault.records.keys,contains(id));
      expect(vault.records[id]!['pages'],original['pages']);
      expect(vault.dirty(id),isTrue);
      expect(()=>LunaNativePackage.restoreOriginal(vault,recovered),throwsFormatException);
      expect(()=>LunaNativePackage.decodeRecovery(Uint8List.fromList(utf8.encode('{"x":47.'))),throwsFormatException);
      await Future<void>.delayed(Duration.zero);
    } finally {vault.dispose();dir.deleteSync(recursive:true);}
  });

  test('invalid native package is rejected without creating a note', () {
    final dir = Directory.systemTemp.createTempSync('luna-invalid-import');
    try {
      final vault = Vault(File('${dir.path}/vault.json'));
      final archive = Archive()..addFile(ArchiveFile.string('manifest.json', '{"format":"other"}'));
      final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
      expect(() => LunaNativePackage.importAsCopy(vault, bytes), throwsFormatException);
      expect(vault.records, isEmpty);
      expect(vault.file.existsSync(), isFalse);
    } finally {
      dir.deleteSync(recursive: true);
    }
  });

  test('Word export contains structured editable paragraph text', () {
    final record = <String, dynamic>{
      'title': 'Word export',
      'pages': [
        {
          'delta': [
            {'insert': 'Plain & editable\n'}
          ],
          'tables': [
            {
              'rows': [
                ['A', 'B'],
                ['1', '2']
              ]
            }
          ],
          'images': []
        }
      ]
    };
    final bytes = LunaWordExport.encode(record);
    final docx = ZipDecoder().decodeBytes(Uint8List.fromList(bytes));
    final xml = utf8.decode(docx.findFile('word/document.xml')!.content as List<int>);
    expect(xml, contains('Plain &amp; editable'));
    expect(xml, contains('<w:tbl>'));
    expect(xml, contains('<w:t xml:space="preserve">A</w:t>'));
  });

  test('creative board connector saves source and target side metadata', () {
    final board = CreativeBoardData('b', 'Board');
    board.cards.addAll([
      CreativeCard('a', 'Note', 'A', const Rect.fromLTWH(10, 10, 100, 80)),
      CreativeCard('c', 'Note', 'C', const Rect.fromLTWH(220, 10, 100, 80)),
    ]);
    board.connect('a', 'c', fromSide: 'right', toSide: 'left');
    expect(board.edges.single, ['a', 'c', 'right', 'left']);
    final restored = CreativeBoardData.fromJson(board.toJson());
    expect(restored.edges.single, ['a', 'c', 'right', 'left']);
  });

  test('held freehand straight strokes can straighten to lines', () {
    final path = List.generate(16, (i) => Offset(i * 7.0, i.isEven ? 1 : 0));
    final shape = lunaRecognizeHeldStroke(path);
    expect(shape?.kind, 'line');
    expect(shape?.points.length, 2);
  });
}
