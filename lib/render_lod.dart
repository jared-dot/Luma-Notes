import 'dart:math' as math;
import 'dart:ui';

/// Rendering-only levels. Full detail is used at normal and higher zoom.
/// Quantized tiers prevent rebuilding geometry at every tiny zoom change.
class RenderLod {
  /// Actual on-screen logical pixels per document unit at fit-to-width.
  /// DPR is applied separately by the tile allocator and stroke tolerance.
  /// Never substitute an arbitrary tiny scale for the writing-pad overview.
  static double fitWidthScale(double fitZoom,double fittedPageWidth,double documentWidth){
    if(!fitZoom.isFinite||!fittedPageWidth.isFinite||!documentWidth.isFinite||fitZoom<=0||fittedPageWidth<=0||documentWidth<=0)return 1.0;
    return fitZoom*fittedPageWidth/documentWidth;
  }
  static int tier(double scale) => scale >= .85 ? 0 : scale >= .5 ? 1 : scale >= .25 ? 2 : 3;
  static double representativeScale(int tier) => switch(tier) {1 => .85, 2 => .5, 3 => .25, _ => 1.0};
  static double tolerance(int tier,double dpr) => tier==0 ? 0 : .65/(representativeScale(tier)*math.max(1.0,dpr));
  static int density(int tier) => switch(tier) {1=>2,2=>4,3=>8,_=>1};

  /// Bounded Ramer-Douglas-Peucker; both position and pressure-width error
  /// must fit inside the pixel budget. Keep original sample indices and ends.
  static List<int> samples(List<Offset> points,List<double> pressure,double width,int tier,double dpr){
    if(points.length<3||tier==0)return List<int>.generate(points.length,(i)=>i,growable:false);
    final tol=tolerance(tier,dpr),tol2=tol*tol;
    final keep=<int>[0];
    double p(int i)=>i<pressure.length?pressure[i]:1.0;
    void reduce(int a,int b){
      if(b<=a+1){keep.add(b);return;}
      final start=points[a],v=points[b]-start,den=v.distanceSquared;
      var worst=1.0,index=-1;
      for(var i=a+1;i<b;i++){
        final d=points[i]-start;
        final t=den<=1e-12?(i-a)/(b-a):((d.dx*v.dx+d.dy*v.dy)/den).clamp(0.0,1.0).toDouble();
        final error=(d-v*t).distanceSquared/tol2;
        // Preserve the pressure envelope, including pressure reversals on
        // otherwise straight lines. Use a conservative nonlinear-width bound.
        final pe=(p(i)-(p(a)+(p(b)-p(a))*t)).abs()*width*2;
        final score=math.max(error,pe*pe/tol2);
        if(score>worst){worst=score;index=i;}
      }
      if(index<0){keep.add(b);return;}
      reduce(a,index);reduce(index,b);
    }
    // Limit worst-case work and stack depth even for very long scribbles.
    for(var a=0;a<points.length-1;a+=32){reduce(a,math.min(a+32,points.length-1));}
    return keep;
  }
}
