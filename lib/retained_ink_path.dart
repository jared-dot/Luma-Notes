import 'dart:ui';

/// Bounded LRU for immutable, completed highlighter geometry. Returned paths
/// are read-only by convention: add them to a separate grouped paint path.
/// Oversized strokes are rendered normally without retaining them in memory.
class RetainedInkPathCache {
  RetainedInkPathCache({this.maxEntries=256,this.maxSamples=64000})
      : assert(maxEntries>0),assert(maxSamples>0);
  final int maxEntries,maxSamples;
  final _entries=<Object,(Path,int)>{};
  int _samples=0;
  int get length=>_entries.length;
  int get sampleCount=>_samples;

  Path obtain(Object key,int samples,Path Function() build) {
    final existing=_entries.remove(key);
    if(existing!=null){_entries[key]=existing;return existing.$1;}
    final path=build();
    if(samples<=0||samples>maxSamples)return path;
    while(_entries.isNotEmpty&&
        (_entries.length>=maxEntries||_samples+samples>maxSamples)){
      final removed=_entries.remove(_entries.keys.first)!;
      _samples-=removed.$2;
    }
    _entries[key]=(path,samples);_samples+=samples;
    return path;
  }
  void clear(){_entries.clear();_samples=0;}
}
