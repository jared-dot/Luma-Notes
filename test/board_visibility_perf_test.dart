import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/creative_board_model.dart';

void main() {
  test('Large boards retain all cards and their ordering', () {
    final board = CreativeBoardData('board', 'Large');
    for (var i = 0; i < 2000; i++) {
      board.cards.add(CreativeCard('card-$i', 'Note', 'Card $i',
        Rect.fromLTWH(i.toDouble(), 0, 120, 72)));
    }
    final visible = board.visible.toList();
    expect(visible.length, 2000);
    expect(visible.first.id, 'card-0');
    expect(visible.last.id, 'card-1999');
  });

  test('Collapsed ancestors are excluded and expand immediately', () {
    final board = CreativeBoardData('board', 'Nested');
    final root = CreativeCard('root', 'Group', 'Group',
      const Rect.fromLTWH(0, 0, 300, 200));
    final nested = CreativeCard('nested', 'Group', 'Nested',
      const Rect.fromLTWH(10, 10, 250, 150), parent:root.id);
    final leaf = CreativeCard('leaf', 'Ink', 'Ink',
      const Rect.fromLTWH(20, 20, 100, 50), parent:nested.id);
    board.cards.addAll([root, nested, leaf]);
    expect(board.visible.length, 3);
    nested.collapsed = true;
    expect(board.visible.map((c) => c.id), ['root','nested']);
    root.collapsed = true;
    expect(board.visible.map((c) => c.id), ['root']);
    root.collapsed = false;
    nested.collapsed = false;
    expect(board.visible.map((c) => c.id), ['root','nested','leaf']);
  });

  test('Moving a card out of a collapsed group updates visibility', () {
    final board = CreativeBoardData('board', 'Move');
    final group = CreativeCard('group', 'Column', 'Group',
      const Rect.fromLTWH(0, 0, 200, 200), collapsed:true);
    final child = CreativeCard('child', 'Note', 'Child',
      const Rect.fromLTWH(20, 20, 100, 60), parent:group.id);
    board.cards.addAll([group, child]);
    expect(board.visible.length, 1);
    child.parent = null;
    expect(board.visible.length, 2);
  });
}
