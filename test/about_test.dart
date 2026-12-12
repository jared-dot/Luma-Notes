import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/main.dart' show AboutSection;

void main() {
  for (final dark in [false, true]) {
    testWidgets('About section displays credits and links (dark=$dark)', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: dark ? ThemeData.dark() : ThemeData.light(),
        home: const Scaffold(body: SingleChildScrollView(child: AboutSection())),
      ));
      expect(find.text('ABOUT'), findsOneWidget);
      expect(find.text('Version 1.0.9 (build 63)'), findsOneWidget);
      expect(find.text('Jared Alasa-as'), findsOneWidget);
      expect(find.text('GitHub'), findsOneWidget);
      expect(find.text('jared-dot/Luma-Notes'), findsOneWidget);
      expect(find.text('Open-source licenses'), findsOneWidget);
      expect(find.text('Acknowledgments'), findsNothing);
      expect(tester.widget<ListTile>(find.widgetWithText(ListTile, 'Open-source licenses')).onTap, isNotNull);
      expect(tester.widget<ListTile>(find.widgetWithText(ListTile, 'GitHub')).onTap, isNotNull);
      expect(tester.takeException(), isNull);
    });
  }
}
