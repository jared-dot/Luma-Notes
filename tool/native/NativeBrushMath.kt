package com.luna.notes

/** Scalar brush contract shared with lib/brush_math.dart. */
internal object NativeBrushMath {
    const val NOMINAL_PRESSURE = .5f
    fun normalizedPressure(raw:Float,min:Float,max:Float,enabled:Boolean):Float {
        val range=max-min
        if(!enabled||!raw.isFinite()||!range.isFinite()||range<=0f)return NOMINAL_PRESSURE
        return ((raw-min)/range).coerceIn(.08f,1f)
    }
    fun widthFactor(pressure:Float)=.25f+.75f*pressure.coerceIn(.08f,1f)
    fun pencilWidth(width:Float,pressure:Float,enabled:Boolean)=if(enabled)width*(.10f+.90f*pressure*pressure)else width
    fun pencilHardWidth(width:Float,pressure:Float,enabled:Boolean)=pencilWidth(width,pressure,enabled)*.82f
    fun pencilGrainCount(length:Float,width:Float)=(length*(4f+width*1.6f)).toInt().coerceIn(1,240)
    fun pencilGrainAlpha(pressure:Float,grain:Float)=(.30f+.70f*pressure)*(.32f+.48f*grain)
    fun pencilGrainDiameter(grain:Float)=.20f+.22f*grain
    fun highlightAlpha(opacity:Float)=.35f*opacity
}

/** Primitive sample storage; no Double boxing on append or commit. */
internal class NativeSampleBuffer:AbstractList<Double>(),java.util.RandomAccess {
    private var values=DoubleArray(192)
    override var size=0;private set
    override fun get(index:Int):Double {if(index !in 0 until size)throw IndexOutOfBoundsException(index.toString());return values[index]}
    fun append(x:Double,y:Double,p:Double){
        if(size+3>values.size)values=values.copyOf(values.size*2)
        values[size++]=x;values[size++]=y;values[size++]=p
    }
    fun packed()=values.copyOf(size)
}
