import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/luna_glass.dart';
import 'package:notes/windows_platform.dart';

void main() {
  test('native pen pressure is normalized and invalid samples are bounded', () {
    expect(WindowsPlatform.normalizedPenPressure(0), 0);
    expect(WindowsPlatform.normalizedPenPressure(512), .5);
    expect(WindowsPlatform.normalizedPenPressure(1024), 1);
    expect(WindowsPlatform.normalizedPenPressure(-1), 0);
    expect(WindowsPlatform.normalizedPenPressure(2048), 1);
    expect(WindowsPlatform.normalizedPenPressure(double.nan), .5);
    expect(WindowsPlatform.finiteAngle(double.infinity), 0);
  });
  test('desktop file routing is case insensitive and distinguishes native notes', () {
    expect(notesDropKind(r'C:\Users\Notes\Paper.PDF'), NotesDropKind.pdf);
    expect(notesDropKind('notebook.LUNA'), NotesDropKind.note);
    expect(notesDropKind('photo.JPEG'), NotesDropKind.image);
    expect(notesDropKind('recording.M4A'), NotesDropKind.audio);
    expect(notesDropKind('movie.MP4'), NotesDropKind.video);
    expect(notesDropKind('file.exe'), NotesDropKind.other);
    expect(notesDropKind('image.png.exe'), NotesDropKind.other);
  });
  testWidgets('sidebar reverses from its current width and retains its child', (tester) async {
    var open = true;
    late StateSetter update;
    final key = GlobalKey();
    const panel = ValueKey('panel');
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StatefulBuilder(
      builder: (context, setState) {
        update = setState;
        return Row(children: [
          LunaAnimatedSidebar(key: panel, open: open, width: 250,
            child: TextField(key: key)),
          const Expanded(child: SizedBox.expand()),
        ]);
      },
    ))));
    final state = key.currentState;
    double width() => tester.getSize(find.byKey(panel)).width;
    expect(width(), 250);
    update(() => open = false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    final halfway = width();
    expect(halfway, greaterThan(0));
    expect(halfway, lessThan(250));
    update(() => open = true);
    await tester.pump();
    expect(width(), closeTo(halfway, 1));
    await tester.pumpAndSettle();
    expect(width(), 250);
    expect(key.currentState, same(state));
    update(() => open = false);
    await tester.pumpAndSettle();
    expect(width(), 0);
    expect(key.currentState, same(state));
    expect(tester.takeException(), isNull);
  });
  testWidgets('sidebar respects app and system reduced motion', (tester) async {
    for(final system in [false, true]) {
      var open = true;
      late StateSetter update;
      const panel = ValueKey('reduced');
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(extensions: [GlassSettings(18,.55,reduceMotion:!system)]),
        home: Builder(builder:(context)=>MediaQuery(
          data:MediaQuery.of(context).copyWith(disableAnimations:system),
          child:Scaffold(body:StatefulBuilder(builder: (context,setState){
            update=setState;
            return Row(children:[LunaAnimatedSidebar(key:panel,open:open,width:200,child:const Text('Notes')),const Expanded(child:SizedBox.expand())]);
          })),
        )),
      ));
      update(()=>open=false);
      await tester.pump();
      expect(tester.getSize(find.byKey(panel)).width,0);
      expect(tester.takeException(),isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
