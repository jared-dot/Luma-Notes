package com.luna.notes
import kotlin.math.abs
fun main(){
    check(NativeBrushMath.normalizedPressure(1f,0f,2f,true)==.5f)
    check(NativeBrushMath.normalizedPressure(1f,1f,1f,true)==.5f)
    check(NativeBrushMath.normalizedPressure(Float.NaN,0f,1f,true)==.5f)
    check(NativeBrushMath.normalizedPressure(1f,0f,1f,false)==.5f)
    check(NativeBrushMath.normalizedPressure(0f,0f,1f,true)==.08f)
    check(NativeBrushMath.widthFactor(.5f)==.625f)
    check(abs(NativeBrushMath.pencilWidth(10f,.5f,true)-3.25f)<1e-6f)
    check(abs(NativeBrushMath.highlightAlpha(.4f)-.14f)<1e-6f)
    check(abs(NativeBrushMath.pencilHardWidth(10f,.5f,true)-2.665f)<1e-6f)
    check(NativeBrushMath.pencilHardWidth(10f,.08f,true)<NativeBrushMath.pencilHardWidth(10f,.8f,true))
    check(NativeBrushMath.pencilGrainCount(10f,2f)==72)
    check(NativeBrushMath.pencilGrainCount(500f,100f)==240)
    check(abs(NativeBrushMath.pencilGrainAlpha(.5f,.5f)-.364f)<1e-6f)
    check(abs(NativeBrushMath.pencilGrainDiameter(.5f)-.31f)<1e-6f)
    val b=NativeSampleBuffer()
    for(i in 0 until 20000)b.append(i.toDouble(),i+.25,.5)
    check(b.size==60000)
    val flat=b.packed()
    check(flat.size==60000&&flat[0]==0.0&&flat[59997]==19999.0&&flat[59998]==19999.25&&flat[59999]==.5)
    println("NativeBrushMath and sample buffer: 16 assertions passed")
}
