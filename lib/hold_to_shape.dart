// Lightweight deterministic post-gesture shape recognition. Runs only after
// a deliberate stationary end hold; ordinary fast handwriting is unchanged.
import 'dart:math' as math;
import 'dart:ui';
class LunaShapeMatch {const LunaShapeMatch(this.kind,this.points);final String kind;final List<Offset> points;}
LunaShapeMatch? lunaRecognizeHeldStroke(List<Offset> samples){
  if(samples.length<5)return null;
  var r=Rect.fromPoints(samples.first,samples.first),distance=0.0;
  for(var i=1;i<samples.length;i++){distance+=(samples[i]-samples[i-1]).distance;r=r.expandToInclude(Rect.fromPoints(samples[i],samples[i]));}
  if(distance<70)return null;
  final diagonal=math.sqrt(r.width*r.width+r.height*r.height);
  if(diagonal<22)return null;
  final ends=(samples.last-samples.first).distance;
  if(ends>math.max(18,diagonal*.22)){
    if(ends/distance>=.90)return LunaShapeMatch('line',[samples.first,samples.last]);
    return null;
  }
  if(r.width<24||r.height<24)return null;
  // Edge proximity distinguishes an axis-aligned rectangle from a curved shape.
  var alongEdges=0;
  for(final p in samples){final edge=[(p.dx-r.left).abs(),(p.dx-r.right).abs(),(p.dy-r.top).abs(),(p.dy-r.bottom).abs()].reduce(math.min);if(edge<math.max(5,diagonal*.07))alongEdges++;}
  if(alongEdges/samples.length>.68)return LunaShapeMatch('rectangle',[r.topLeft,r.topRight,r.bottomRight,r.bottomLeft,r.topLeft]);
  // Find sharp-cornered closed polygons using a small-distance RDP pass.
  // Split the loop at its farthest sample so the algorithm is stable when the
  // user starts tracing on any side of a triangle/polygon.
  final far=samples.indexWhere((p)=>(p-samples.first).distance>=diagonal*.55);
  if(far>2&&far<samples.length-2){
    List<Offset> simplify(List<Offset> pts,double tolerance){
      if(pts.length<3)return pts;
      final a=pts.first,b=pts.last,d=b-a;
      var best=0.0,at=0;
      for(var i=1;i<pts.length-1;i++){
        final p=pts[i]-a;
        final dist=d.distanceSquared<1e-8?p.distance:(d.dx*p.dy-d.dy*p.dx).abs()/d.distance;
        if(dist>best){best=dist;at=i;}
      }
      if(best<=tolerance)return [a,b];
      final l=simplify(pts.sublist(0,at+1),tolerance),r=simplify(pts.sublist(at),tolerance);
      return [...l.take(l.length-1),...r];
    }
    final corners=[...simplify(samples.sublist(0,far+1),diagonal*.065),...simplify(samples.sublist(far),diagonal*.065).skip(1)];
    final vertices=<Offset>[];
    for(final p in corners){if(vertices.isEmpty||(p-vertices.last).distance>diagonal*.11)vertices.add(p);}
    if(vertices.length>2&&(vertices.last-vertices.first).distance<=diagonal*.2)vertices.removeLast();
    if(vertices.length>=3&&vertices.length<=8){
      // Rounded curves usually yield several shallow corners; real polygons
      // have substantial direction changes at their vertices.
      var sharp=0;
      for(var i=0;i<vertices.length;i++){
        final prev=vertices[(i+vertices.length-1)%vertices.length],mid=vertices[i],next=vertices[(i+1)%vertices.length];
        final v1=prev-mid,v2=next-mid;
        if(v1.distance<diagonal*.09||v2.distance<diagonal*.09)continue;
        final cosine=(v1.dx*v2.dx+v1.dy*v2.dy)/(v1.distance*v2.distance);
        if(cosine>-.65)sharp++;
      }
      if(sharp>=vertices.length-1){
        return LunaShapeMatch(vertices.length==3?'triangle':'polygon',[...vertices,vertices.first]);
      }
    }
  }
  // A closed freehand loop with sufficient coverage becomes a true ellipse.
  var winding=0.0;
  for(var i=1;i<samples.length;i++){final a=samples[i-1]-r.center,b=samples[i]-r.center;winding+=math.atan2(a.dx*b.dy-a.dy*b.dx,a.dx*b.dx+a.dy*b.dy);}
  if(winding.abs()<math.pi*1.4)return null;
  return LunaShapeMatch('ellipse',List.generate(65,(i)=>r.center+Offset(math.cos(i*math.pi/32)*r.width/2,math.sin(i*math.pi/32)*r.height/2)));
}
