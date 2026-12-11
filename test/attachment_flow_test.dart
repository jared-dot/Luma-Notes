import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:notes/attachment_layout.dart';
import 'package:notes/clipboard_tables.dart';

void main(){
  test('moving a block preserves adjacent text, styles and one anchor',(){
    final start=[{'insert':'First paragraph','attributes':{'bold':true}},{'insert':'\nSecond paragraph\n'}];
    final placed=insertAttachmentBlock(start,'object',16);
    expect(lunaAnchorOffset(placed,'object'),isNotNull);
    final removed=removeAttachmentBlock(placed,'object');
    expect(deltaLayoutText(removed),deltaLayoutText(start));
    expect(removed.first['attributes'],{'bold':true});
    final other=insertAttachmentBlock([{'insert':'Destination\n'}],'object',0);
    expect(lunaAnchorOffset(other,'object'),0);
    expect(lunaAnchorOffset(removed,'object'),isNull);
    final doc=q.Document.fromJson(other);expect(doc.length,deltaLayoutText(other).length);doc.close();
  });
  test('rotation reserves full projected rectangle',(){
    final b=rotatedAttachmentSize(const Size(200,80),math.pi/2);
    expect(b.width,closeTo(80,0.0001));expect(b.height,closeTo(200,0.0001));
  });
  testWidgets('text below a rotated attachment starts after its reserved height',(tester)async{
    await tester.pumpWidget(const MaterialApp(home:Scaffold(body:Column(children:[SizedBox(width:300,child:AttachmentFlowFrame(width:180,height:80,angle:math.pi/2,alignment:.5,child:ColoredBox(key:ValueKey('attachment'),color:Colors.blue))),Text('Following text',key:ValueKey('text'))]))));
    final object=tester.getRect(find.byKey(const ValueKey('attachment')));final following=tester.getRect(find.byKey(const ValueKey('text')));
    expect(following.top,greaterThanOrEqualTo(object.bottom-.01));
  });
  test('HTML import preserves cell styles and mixed inline runs',(){
    final parts=parseClipboardTables('<p>Before</p><table><tr><th style="background-color:#ffd700;text-align:center">Header</th><td><b>Bold</b> normal</td></tr><tr><td style="color:#123456">42</td><td>End</td></tr></table><p>After</p>',null);
    expect(parts.length,3);final t=parts[1].table!;
    expect(t.rows,[['Header','Bold normal'],['42','End']]);
    expect(t.styles[0][0]['background'],0xffffd700);expect(t.styles[0][0]['bold'],true);expect(t.styles[0][0]['align'],'center');expect(t.styles[1][0]['color'],0xff123456);
    final runs=cellRuns(t.styles[0][1]);expect(runs.first['style']['bold'],true);expect(runs.last['style']['bold'],isNull);
    final edited=editCellRuns('Bold normal','Bold! normal',runs);expect(edited.last['end'],12);
  });
  test('TSV uses the same table model and rejects irregular data',(){
    expect(parseClipboardTables(null,'A\tB\n1\t2').single.table!.rows,[['A','B'],['1','2']]);
    expect(parseClipboardTables(null,'A\tB\n1'),isEmpty);
    expect(parseClipboardTables(null,'A\tB'),isEmpty);
    expect(parseClipboardTables(null,'A\tB',explicit:true).single.table!.rows,[['A','B']]);
  });
  test('merged source cells expand to a rectangular editable Luna table',(){
    final t=parseClipboardTables('<table><tr><td colspan="2">Wide</td></tr><tr><td>A</td><td>B</td></tr></table>',null).single.table!;
    expect(t.rows,[['Wide',''],['A','B']]);
  });
}
