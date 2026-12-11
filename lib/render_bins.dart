import 'dart:ui';

/// Bounded camera-independent tile membership memo. A tile is keyed by its
/// world rectangle, not the viewport or gesture. Appends invalidate only
/// affected membership entries, including entries that were previously empty.
class RenderBinCache<T> {
  RenderBinCache({this.limit=768});
  final int limit;
  final _bins=<Rect,List<T>>{};
  int get length=>_bins.length;
  List<T> obtain(Rect world,List<T> Function() build){
    final old=_bins.remove(world);
    final result=old??List<T>.unmodifiable(build());
    _bins[world]=result;
    while(_bins.length>limit){_bins.remove(_bins.keys.first);}
    return result;
  }
  void invalidate(Rect bounds){_bins.removeWhere((r,_)=>r.overlaps(bounds));}
  void clear()=>_bins.clear();
}
