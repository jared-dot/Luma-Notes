import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'creative_board_model.dart';
import 'local_tile_cache.dart';

/// Retained camera-independent world index. Rebuild on content mutations, not
/// on pan/zoom. Oversized objects are stored once in an overflow list.
class BoardSpatialIndex {
  BoardSpatialIndex(this.board) : indexedRevision=board.renderRevision.value {
    for(final c in board.visible){_insert(c);}
  }
  void _insert(CreativeCard c){
    c.renderOwner=board.renderRevision;
    final i=ordered.length,r=paintBounds(board,c);ordered.add(c);_bounds.add(r);_byId[c.id]=c;
    final visual=board.visualRect(c);_worldBounds=_worldBounds?.expandToInclude(visual)??visual;
    if(c.kind=='Ink')strokeCount++;pointCount+=c.points.length;
    if(!r.isFinite||r.isEmpty)return;
    final x0=(r.left/cell).floor(),x1=(r.right/cell).floor(),y0=(r.top/cell).floor(),y1=(r.bottom/cell).floor();
    if((x1-x0+1)*(y1-y0+1)>256){_large.add(i);return;}
    for(var y=y0;y<=y1;y++)for(var x=x0;x<=x1;x++){_cells.putIfAbsent((x,y),()=>[]).add(i);}
  }
  void appendInk(CreativeCard c){_insert(c);indexedRevision=board.renderRevision.value;}
  static const cell=512.0;
  final CreativeBoardData board;
  int indexedRevision;
  final ordered=<CreativeCard>[];
  final _cells=<(int,int),List<int>>{};
  final _large=<int>[];
  final _bounds=<Rect>[];
  final _byId=<String,CreativeCard>{};
  static final _digests=Expando<String>();
  Rect? _worldBounds;
  Rect get bounds=>_worldBounds??const Rect.fromLTWH(0,0,320,240);
  int strokeCount=0,pointCount=0;
  CreativeCard? byId(String id)=>_byId[id];
  String digest(CreativeCard c)=>_digests[c.renderIdentity] ??= tileDigest(c.toJson());
  static String? preparedDigest(CreativeCard card)=>_digests[card.renderIdentity];
  static String _hashCard(CreativeCard card) => tileDigest(card.toJson());
  static Future<String> prepareDigest(CreativeCard card) async {
    final token=card.renderIdentity;
    final cached=_digests[token];
    if(cached!=null)return cached;
    final digest=await compute(_hashCard,card);
    _digests[token]=digest;return digest;
  }
  static Rect paintBounds(CreativeBoardData b,CreativeCard c){
    final pad=c.kind=='Ink'?math.max(4.0,(double.tryParse(c.fields['width']??'')??3)*2+4):c.kind=='Equipment'?80.0:8.0;
    return b.visualRect(c).inflate(pad);
  }
  List<CreativeCard> query(Rect view){
    if(!view.isFinite||view.isEmpty)return [];
    final x0=(view.left/cell).floor(),x1=(view.right/cell).floor(),y0=(view.top/cell).floor(),y1=(view.bottom/cell).floor();
    if((x1-x0+1)*(y1-y0+1)>4096){return [for(var i=0;i<ordered.length;i++)if(_bounds[i].overlaps(view))ordered[i]];}
    final candidates=<int>{..._large};
    for(var y=y0;y<=y1;y++)for(var x=x0;x<=x1;x++){candidates.addAll(_cells[(x,y)]??const <int>[]);}
    final sorted=candidates.toList()..sort();
    return [for(final i in sorted)if(_bounds[i].overlaps(view))ordered[i]];
  }
}
