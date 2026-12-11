/// Canonical brush scalars. Keep in sync with NativeBrushMath.kt.
class BrushMath {
  static const nominalPressure=.5;
  static double normalizedPressure(double raw,double min,double max,{bool enabled=true}) {
    final range=max-min;
    if(!enabled||!raw.isFinite||!range.isFinite||range<=0)return nominalPressure;
    return ((raw-min)/range).clamp(.08,1.0).toDouble();
  }
  static double widthFactor(double pressure)=>.25+.75*pressure.clamp(.08,1.0).toDouble();
  static double pencilWidth(double width,double pressure,bool enabled)=>enabled?width*(.10+.90*pressure*pressure):width;
  static double pencilHardWidth(double width,double pressure,bool enabled)=>pencilWidth(width,pressure,enabled)*.82;
  static int pencilGrainCount(double length,double width)=>(length*(4+width*1.6)).floor().clamp(1,240).toInt();
  static double pencilGrainAlpha(double pressure,double grain)=>(.30+.70*pressure)*(.32+.48*grain);
  static double pencilGrainDiameter(double grain)=>.20+.22*grain;
  static double highlightAlpha(double opacity)=>.35*opacity;
}
