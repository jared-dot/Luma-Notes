import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/board_spatial_index.dart';
import 'package:notes/creative_board_model.dart';
import 'package:notes/local_tile_cache.dart';

CreativeCard ink(String id,Rect rect)=>CreativeCard(id,'Ink','Ink',rect,
  fields:{'width':'3','tool':'pencil','pressure':'0.2,0.8'},points:const [Offset(.1,.2),Offset(.9,.8)]);
void main(){
  test('canonical cache identity survives JSON map reordering and reopening',(){
    expect(tileDigest({'b':2,'a':[1,2]}),tileDigest({'a':[1,2],'b':2}));
    final board=CreativeBoardData('board','Board');
    board.cards.addAll([ink('a',const Rect.fromLTWH(-300,-200,40,20)),ink('b',const Rect.fromLTWH(5000,5000,40,20))]);
    final restored=CreativeBoardData.fromJson(board.toJson());
    final old=BoardSpatialIndex(board),next=BoardSpatialIndex(restored);
    expect(old.digest(board.cards.first),next.digest(restored.cards.first));
    expect(old.digest(board.cards.last),next.digest(restored.cards.last));
    restored.cards.last.fields['pressure']='0.4,0.9';
    final modified=BoardSpatialIndex(restored);
    expect(old.digest(board.cards.first),modified.digest(restored.cards.first));
    expect(old.digest(board.cards.last),isNot(modified.digest(restored.cards.last)));
    expect(tileDigest(['a','b']),isNot(tileDigest(['b','a'])));
  });
  test('spatial index preserves z-order, negative coordinates and oversized objects',(){
    final board=CreativeBoardData('board','Board');
    final a=ink('a',const Rect.fromLTWH(-520,-12,30,30));
    final huge=CreativeCard('wide','Note','Wide',const Rect.fromLTWH(-100000,-100000,200000,200000));
    final b=ink('b',const Rect.fromLTWH(-510,-10,30,30));
    final distant=ink('distant',const Rect.fromLTWH(800000,800000,30,30));
    board.cards.addAll([a,huge,b,distant]);
    final index=BoardSpatialIndex(board);
    expect(index.query(const Rect.fromLTWH(-530,-30,100,100)).map((c)=>c.id),['a','wide','b']);
    final appended=ink('new',const Rect.fromLTWH(-505,0,20,20));board.cards.add(appended);index.appendInk(appended);
    expect(index.query(const Rect.fromLTWH(-530,-30,100,100)).map((c)=>c.id),['a','wide','b','new']);
    expect(index.strokeCount,4);
    b.rect=const Rect.fromLTWH(200000,200000,30,30);
    expect(BoardSpatialIndex(board).query(const Rect.fromLTWH(-530,-30,100,100)).map((c)=>c.id),['a','wide','new']);
  });
  test('collapsed children do not enter the viewport index',(){
    final board=CreativeBoardData('board','Board');
    board.cards.add(CreativeCard('group','Group','Group',const Rect.fromLTWH(0,0,100,100),collapsed:true));
    board.cards.add(CreativeCard('child','Note','Hidden',const Rect.fromLTWH(10,10,30,30),parent:'group'));
    expect(BoardSpatialIndex(board).query(const Rect.fromLTWH(0,0,100,100)).map((c)=>c.id),['group']);
  });
}
