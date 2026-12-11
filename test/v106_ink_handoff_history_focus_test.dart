import 'package:flutter_test/flutter_test.dart';
import 'package:notes/history_focus.dart';

Map<String,dynamic> page({List<dynamic> ink=const [],String text='\n'})=>{
  'height':760.0,'ink':ink,'delta':[{'insert':text}],
  'images':<dynamic>[],'tables':<dynamic>[],'audio':<dynamic>[],
};

void main(){
  test('undo locates removed handwriting on its original page',(){
    final ink={'tool':'pen','width':3.0,'color':0xff123456,
      'points':[[.12,40,1.0],[.72,430,0.45]]};
    final before=[page(),page(ink:[ink])];
    final after=[page(),page()];
    final target=lunaHistoryFocus(before,after,0)!;
    expect(target.pageIndex,1);
    expect(target.x,closeTo(.72,.001));
    expect(target.y,closeTo(430,.001));
  });
  test('redo locates restored handwriting even when another page was selected',(){
    final ink={'points':[[.4,520,1.0],[.6,560,1.0]]};
    final target=lunaHistoryFocus([page(),page()],
        [page(),page(ink:[ink])],0)!;
    expect(target.pageIndex,1);
    expect(target.y,560);
  });
  test('text changes reveal their page without requiring live layout',(){
    final target=lunaHistoryFocus(
      [page(text:'Original\n'),page(text:'Unchanged\n')],
      [page(text:'Original and more\n'),page(text:'Unchanged\n')],1)!;
    expect(target.pageIndex,0);
    expect(target.y,greaterThan(0));
  });
}
