import 'package:flutter_test/flutter_test.dart';
import 'package:notes/editor.dart' show isHighlighterStroke;

void main() {
  test('Recognize both current and legacy highlighted ink', () {
    expect(isHighlighterStroke({'tool': 'highlighter', 'points': []}), isTrue);
    expect(isHighlighterStroke({'highlight': true, 'points': []}), isTrue);
    expect(isHighlighterStroke({'tool': 'pen', 'highlight': false}), isFalse);
    expect(isHighlighterStroke({'tool': 'pencil'}), isFalse);
    expect(isHighlighterStroke(null), isFalse);
  });
}
