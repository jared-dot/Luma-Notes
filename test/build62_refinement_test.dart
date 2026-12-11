import 'package:flutter_test/flutter_test.dart';
import 'package:notes/frame_diagnostics.dart';
import 'package:notes/shared_pen_toolbar.dart';
import 'package:notes/rich_clipboard.dart';
import 'package:flutter_quill/quill_delta.dart';

void main(){
  test('framework cadence does not confuse idle gaps with active intervals',(){
    final cadence=FrameworkCadence();
    cadence.add(0);cadence.add(8333);cadence.add(16666);cadence.add(1000000);cadence.add(1008333);
    expect(cadence.callbacks,5);expect(cadence.intervals.length,3);expect(cadence.medianMs,closeTo(8.333,.001));
    cadence.reset();expect(cadence.callbacks,0);expect(cadence.medianMs,isNull);
  });
  test('cadence retention is bounded and rejects duplicate timestamps',(){
    final cadence=FrameworkCadence();for(var i=0;i<800;i++){cadence.add(i*6944);cadence.add(i*6944);}
    expect(cadence.intervals.length,600);expect(cadence.medianMs,closeTo(6.944,.001));
  });
  test('desktop pen section restores original compact width',(){
    final wide=lunaPenTrayGeometry(1600,customUtilities:true,compact:false,utilityCount:6);
    expect(wide.penWidth,215.6);expect(wide.trayWidth,closeTo(461.6,.01));expect(wide.singleRow,isTrue);
    final phone=lunaPenTrayGeometry(344,customUtilities:true,compact:true,utilityCount:6);
    expect(phone.penWidth,closeTo(168.56,.01));expect(phone.trayWidth,lessThan(344));expect(phone.singleRow,isFalse);
    final board=lunaPenTrayGeometry(1200,customUtilities:true,compact:false,utilityCount:5);
    expect(board.penWidth,wide.penWidth);expect(board.trayWidth,lessThan(wide.trayWidth));
  });
  test('external HTML supports basic inline formatting without a list',(){
    final parsed=parseRichClipboard('<p><strong>Bold</strong> <em>italic</em></p>')!;
    expect(parsed.delta.toJson().any((op)=>op['insert']=='Bold'&&(op['attributes'] as Map?)?['bold']==true),isTrue);
    expect(parsed.delta.toJson().any((op)=>op['insert']=='italic'&&(op['attributes'] as Map?)?['italic']==true),isTrue);
    expect(parsed.token,isNull);
  });
  test('clipboard preserves saved font metadata despite removing selector',(){
    final source=Delta()..insert('Text',{'font':'serif','size':'18'});
    final decoded=parseRichClipboard(richClipboardHtml(source,'copy-token'))!;
    expect(decoded.token,'copy-token');expect(decoded.delta.toJson(),source.toJson());
  });
}
