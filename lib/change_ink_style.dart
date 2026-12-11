import 'dart:math' as math;
import 'dart:ui';

const changeStyleTool = 'changeStyle';
const styleBrushes = ['keep', 'pen', 'fountain', 'pencil', 'highlighter'];

/// A style gesture changes metadata, never sample coordinates or pressure.
Map<String, dynamic> restyleNoteStroke(Map source, int color, double width,
    String brush) {
  final result = Map<String, dynamic>.from(source);
  result['color'] = color;
  result['width'] = width.clamp(.38, 24.0).toDouble();
  if (styleBrushes.contains(brush) && brush != 'keep') {
    result['tool'] = brush;
    result['highlight'] = brush == 'highlighter';
  }
  return result;
}

double _distanceSquared(Offset p, Offset a, Offset b) {
  final d = b - a;
  final length = d.distanceSquared;
  if (length == 0) return (p - a).distanceSquared;
  final v = p - a;
  final t = ((v.dx * d.dx + v.dy * d.dy) / length).clamp(0.0, 1.0);
  return (p - (a + d * t.toDouble())).distanceSquared;
}

double _cross(Offset a, Offset b, Offset c) =>
    (b.dx - a.dx) * (c.dy - a.dy) - (b.dy - a.dy) * (c.dx - a.dx);

/// Test the full swept segment, including crossings between sparse samples.
bool inkSegmentsTouch(Offset a, Offset b, Offset c, Offset d, double radius) {
  if (!Rect.fromPoints(a, b).inflate(radius).overlaps(
      Rect.fromPoints(c, d).inflate(.001))) return false;
  final ac = _cross(a, b, c), ad = _cross(a, b, d);
  final ca = _cross(c, d, a), cb = _cross(c, d, b);
  if (((ac < 0 && ad > 0) || (ac > 0 && ad < 0)) &&
      ((ca < 0 && cb > 0) || (ca > 0 && cb < 0))) return true;
  final r2 = radius * radius;
  return _distanceSquared(a, c, d) <= r2 ||
      _distanceSquared(b, c, d) <= r2 ||
      _distanceSquared(c, a, b) <= r2 ||
      _distanceSquared(d, a, b) <= r2;
}

bool inkPathTouched(Iterable<Offset> points, Offset from, Offset to, double radius) {
  Offset? previous;
  for (final point in points) {
    if (inkSegmentsTouch(from, to, previous ?? point, point, radius)) return true;
    previous = point;
  }
  return false;
}

/// Gesture-local broad phase. Build once, then query only intersected cells.
/// Very large strokes are kept in a separate bounded-membership list.
class StyleStrokeIndex {
  StyleStrokeIndex(List strokes, this.pageWidth, Rect Function(Map) bounds) {
    for (var i = 0; i < strokes.length; i++) {
      final s = strokes[i] as Map;
      final r = bounds(s);
      final pad = math.max(4.0, (s['width'] as num? ?? 2.5).toDouble() * 2 + 4);
      final box = Rect.fromLTRB(r.left * pageWidth, r.top, r.right * pageWidth, r.bottom).inflate(pad);
      if (!box.isFinite) continue;
      _bounds[i] = box;
      final x0 = (box.left / cell).floor(), x1 = (box.right / cell).floor();
      final y0 = (box.top / cell).floor(), y1 = (box.bottom / cell).floor();
      if ((x1-x0+1)*(y1-y0+1)>256) {_large.add(i);continue;}
      for(var y=y0;y<=y1;y++) {
        for(var x=x0;x<=x1;x++) {_cells.putIfAbsent((x,y),()=>[]).add(i);}
      }
    }
  }
  static const cell = 128.0;
  final double pageWidth;
  final _cells = <(int,int),List<int>>{};
  final _large = <int>[];
  final _bounds = <int,Rect>{};
  Iterable<int> query(Rect r) sync* {
    if(!r.isFinite||r.isEmpty)return;
    final x0=(r.left/cell).floor(),x1=(r.right/cell).floor();
    final y0=(r.top/cell).floor(),y1=(r.bottom/cell).floor();
    final ids=<int>{..._large};
    if((x1-x0+1)*(y1-y0+1)>4096){ids.addAll(_bounds.keys);}
    else {for(var y=y0;y<=y1;y++){for(var x=x0;x<=x1;x++){ids.addAll(_cells[(x,y)]??const <int>[]);}}}
    for(final i in ids){if(_bounds[i]!.overlaps(r))yield i;}
  }
}
