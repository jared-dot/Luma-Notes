import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:notes/attachment_layout.dart';
import 'package:notes/model.dart';
import 'package:notes/page_flow.dart';
import 'package:notes/rich_clipboard.dart';

void main() {
  test('flowing photos retain order while floating photos stay page-owned', () {
    Map<String,dynamic> anchor(String id) => {'insert': {'custom': jsonEncode({'luna-element': id})}};
    final delta = [anchor('floating'), {'insert':'\n'}, {'insert':'Before\n'}, anchor('flow'), {'insert':'\nAfter\n'}];
    final parts = flowParts(delta, flowingIds: {'flow'}, caret: 11);
    expect(lunaAnchorOffset(parts.anchors, 'floating'), 0);
    expect(lunaAnchorOffset(parts.text, 'flow'), 7);
    expect(deltaLayoutText(parts.text), 'Before\n\uFFFC\nAfter\n');
    expect(atomicFlowBoundary(parts.text, 8), 7);
    expect(atomicFlowBoundary(parts.text, 9), 9);
  });
  testWidgets('text before an anchored photo changes its resolved top', (tester) async {
    const style = TextStyle(fontSize:16);
    final short = [{'insert':'One\n'}];
    final long = [{'insert':'One\nTwo\nThree\n'}];
    final a = flowFrameRect(short, flowLength(short), const Size(100,70), 300, 600, [], style, TextDirection.ltr);
    final b = flowFrameRect(long, flowLength(long), const Size(100,70), 300, 600, [], style, TextDirection.ltr);
    expect(b.top, greaterThan(a.top));
  });
  test('compound paste is a single undo/redo operation', () {
    final page = newPage();
    final pages = [page];
    final history = DocumentTimeline(pages,0);
    history.beginCompound();
    page['delta'] = [{'insert':'Pasted\n','attributes':{'list':'ordered'}}];
    history.record(pages,0);
    (page['images'] as List).add({'id':'photo'});
    history.record(pages,0);
    history.endCompound(pages,0);
    expect(history.canUndo,isTrue);
    expect(history.step(redo:false)!.$1.single['images'],isEmpty);
    expect(history.canUndo,isFalse);
    expect(history.step(redo:true)!.$1.single['images'],hasLength(1));
  });
  test('HTML clipboard round-trip keeps list and checklist attributes', () {
    final source=Delta()..insert('First',{'bold':true})..insert('\n',{'list':'ordered'})..insert('Second')..insert('\n',{'list':'checked','indent':1});
    final decoded=parseRichClipboard(richClipboardHtml(source,'test-copy'))!;
    expect(decoded.token,'test-copy');
    expect(decoded.delta.toJson(),source.toJson());
    expect(decoded.delta.toJson()[2].containsKey('attributes'),isFalse);
  });
  test('external nested list paste retains hierarchy', () {
    final result=parseRichClipboard('<ol><li>One<ul><li>Nested</li></ul></li><li>Two</li></ol>')!;
    final operations=result.delta.toJson();
    expect(operations.where((op)=>op['attributes']?['list']=='ordered'),hasLength(2));
    expect(operations.where((op)=>op['insert']=='One').single.containsKey('attributes'),isFalse);
    expect(operations.any((op)=>op['attributes']?['list']=='bullet'&&op['attributes']?['indent']==1),isTrue);
  });
}
