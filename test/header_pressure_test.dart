import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/editor.dart';
import 'package:notes/creative_board_model.dart';

void main(){
  testWidgets('header glass and check use equal circles and touch targets',(tester)async{
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Row(children:[
      headerAction(Icons.arrow_back_ios_new,'Back',(){}),
      headerAction(Icons.check,'Save',(){},filled:true),
    ]))));
    final circles=find.byType(HeaderCircle);
    expect(circles,findsNWidgets(2));
    expect(tester.getSize(circles.at(0)),const Size(44,44));
    expect(tester.getSize(circles.at(1)),const Size(44,44));
    // The performance build replaced the blurred Pill with a lightweight
    // circular decoration. Verify the visible circle of BOTH header buttons,
    // independently of the larger 44 dp touch target.
    for (var i = 0; i < 2; i++) {
      final visible = find.descendant(
        of: circles.at(i),
        matching: find.byWidgetPredicate((widget) =>
          widget is SizedBox && widget.width == 36 && widget.height == 36),
      );
      expect(visible, findsOneWidget);
      expect(tester.getSize(visible), const Size(36, 36));
      final decoration = tester.widget<DecoratedBox>(find.descendant(
        of: visible, matching: find.byType(DecoratedBox),
      )).decoration as BoxDecoration;
      expect(decoration.shape, BoxShape.circle);
    }
    expect(HeaderCircle.diameter,36);
  });
  test('hardware pressure is normalized; non-pressure input stays at nominal medium pressure',(){
    const soft=PointerDownEvent(kind:PointerDeviceKind.stylus,pressure:2,pressureMin:0,pressureMax:8);
    const hard=PointerDownEvent(kind:PointerDeviceKind.stylus,pressure:8,pressureMin:0,pressureMax:8);
    const finger=PointerDownEvent(kind:PointerDeviceKind.touch,pressure:.2,pressureMin:0,pressureMax:1);
    expect(stylusPressure(soft),.25);
    expect(stylusPressure(hard),1);
    // Build 39 intentionally uses nominal medium pressure for touch and
    // unavailable stylus pressure, not the old maximum-pressure fallback.
    expect(stylusPressure(finger),.5);
    expect(stylusPressure(const PointerDownEvent(kind:PointerDeviceKind.touch,pressure:1,pressureMin:0,pressureMax:1)),.5);
    expect(stylusPressure(const PointerDownEvent(kind:PointerDeviceKind.touch,pressure:0,pressureMin:0,pressureMax:1)),.5);
    expect(pressureWidth(stylusPressure(finger)),closeTo(.625,1e-9));
    expect(pressureWidth(stylusPressure(soft)),lessThan(pressureWidth(stylusPressure(hard))));
    expect(stylusPressure(const PointerDownEvent(kind:PointerDeviceKind.stylus,pressureMin:1,pressureMax:1)),.5);
    expect(stylusPressure(const PointerDownEvent(kind:PointerDeviceKind.invertedStylus,pressure:4,pressureMin:0,pressureMax:8)),.5);
  });
  test('board pressure is preserved by the existing card format',(){
    final card=CreativeCard('ink','Ink','Ink',const Rect.fromLTWH(0,0,20,20),fields:{'width':'3','pressure':'0.250,1.000'},points:[Offset.zero,const Offset(1,1)]);
    final restored=CreativeCard.fromJson(card.toJson());
    expect(restored.fields['pressure'],'0.250,1.000');
    expect(restored.points,card.points);
  });
}
