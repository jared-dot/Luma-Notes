import 'dart:math' as math;

import 'model.dart' show jsonValuesEqual;

/// A logical page-space location for bringing an undone/redone edit into view.
/// Ink coordinates are stored as normalized X and logical Y, independently of
/// zoom and viewport dimensions. This metadata is calculated, not persisted.
class LunaHistoryFocus {
  const LunaHistoryFocus(this.pageIndex, this.x, this.y);
  final int pageIndex;
  final double x; // 0..1 across the page
  final double y; // unscaled, page-local logical pixels
}

LunaHistoryFocus? lunaHistoryFocus(List before, List after, int preferredPage) {
  if (after.isEmpty) return null;
  final changed = <int>[];
  for (var i=0; i<math.max(before.length,after.length); i++) {
    if (i>=before.length || i>=after.length ||
        !jsonValuesEqual(before[i],after[i])) changed.add(i);
  }
  if(changed.isEmpty) return null;
  // Prefer the page where the edit happened, not the page that happened to be
  // selected in a stored undo snapshot. Reflow can also touch adjacent pages.
  int rank(int i) {
    if (i>=before.length || i>=after.length) return 2;
    final a=before[i] as Map,b=after[i] as Map;
    if(!jsonValuesEqual(a['ink'],b['ink'])) return 0;
    if(!jsonValuesEqual(a['images'],b['images'])||
       !jsonValuesEqual(a['tables'],b['tables'])||
       !jsonValuesEqual(a['audio'],b['audio'])) return 1;
    return 2;
  }
  changed.sort((a,b) {
    final p=rank(a).compareTo(rank(b));
    return p!=0?p:(a-preferredPage).abs().compareTo((b-preferredPage).abs());
  });
  final index=changed.first.clamp(0,after.length-1).toInt();
  final old=index<before.length?before[index] as Map:null;
  final now=after[index] as Map;
  final beforeInk=old?['ink'] as List? ?? const [];
  final afterInk=now['ink'] as List? ?? const [];
  if(!jsonValuesEqual(beforeInk,afterInk)) {
    // Find the affected stroke, including a removed stroke on undo. Comparing
    // individual strokes also handles erasing/resizing an existing stroke.
    final limit=math.max(beforeInk.length,afterInk.length);
    for(var i=limit-1;i>=0;i--) {
      final oldStroke=i<beforeInk.length?beforeInk[i]:null;
      final newStroke=i<afterInk.length?afterInk[i]:null;
      if(jsonValuesEqual(oldStroke,newStroke)) continue;
      final stroke=(newStroke is Map?newStroke:oldStroke) as Map?;
      final pts=stroke?['points'];
      if(pts is List && pts.isNotEmpty) {
        final pt=pts.last;
        if(pt is List && pt.length>=2 && pt[0] is num && pt[1] is num) {
          return LunaHistoryFocus(index,(pt[0] as num).toDouble().clamp(0.0,1.0).toDouble(),
              math.max(0.0,(pt[1] as num).toDouble()).toDouble());
        }
      }
    }
  }
  for(final kind in ['images','tables','audio']) {
    final oldItems=old?[kind] as List? ?? const [],newItems=now[kind] as List? ?? const [];
    if(jsonValuesEqual(oldItems,newItems))continue;
    final candidates=[...newItems,...oldItems];
    if(candidates.isNotEmpty && candidates.last is Map) {
      final item=candidates.last as Map;
      return LunaHistoryFocus(index,(item['x'] as num? ?? .5).toDouble().clamp(0.0,1.0).toDouble(),
          math.max(0.0,(item['y'] as num? ?? 140).toDouble()).toDouble());
    }
  }
  // Text-only edits: estimate a location from the first changed character.
  // The editor's real layout/caret will refine this when it receives focus.
  String flatten(Map? page) {
    final out=StringBuffer();
    for(final op in page?['delta'] as List? ?? const []) {
      final value=(op as Map)['insert'];
      out.write(value is String?value:'\uFFFC');
    }
    return out.toString();
  }
  final a=flatten(old),b=flatten(now);
  var cursor=0;
  while(cursor<a.length && cursor<b.length && a.codeUnitAt(cursor)==b.codeUnitAt(cursor))cursor++;
  final preceding=b.substring(0,math.min(cursor,b.length));
  final lines='\n'.allMatches(preceding).length+
      preceding.split('\n').last.length~/55;
  final height=(now['height'] as num? ?? 760).toDouble();
  return LunaHistoryFocus(index,.5,(35+lines*24).clamp(30.0,math.max(30.0,height-25)).toDouble());
}
