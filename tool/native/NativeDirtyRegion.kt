package com.luna.notes

import kotlin.math.max
import kotlin.math.min

/** Geometry-only accumulator used by the Android front-buffer renderer. */
internal class NativeDirtyRegion {
    data class Bounds(val left:Float,val top:Float,val right:Float,val bottom:Float)
    private var left=Float.POSITIVE_INFINITY
    private var top=Float.POSITIVE_INFINITY
    private var right=Float.NEGATIVE_INFINITY
    private var bottom=Float.NEGATIVE_INFINITY
    fun reset(){left=Float.POSITIVE_INFINITY;top=Float.POSITIVE_INFINITY;right=Float.NEGATIVE_INFINITY;bottom=Float.NEGATIVE_INFINITY}
    fun union(l:Float,t:Float,r:Float,b:Float){
        if(!l.isFinite()||!t.isFinite()||!r.isFinite()||!b.isFinite()||l>=r||t>=b)return
        left=min(left,l);top=min(top,t);right=max(right,r);bottom=max(bottom,b)
    }
    fun clipped(width:Int,height:Int,full:Boolean):Bounds?{
        if(width<=0||height<=0)return null
        if(full)return Bounds(0f,0f,width.toFloat(),height.toFloat())
        val l=max(0f,left);val t=max(0f,top)
        val r=min(width.toFloat(),right);val b=min(height.toFloat(),bottom)
        return if(l<r&&t<b)Bounds(l,t,r,b)else null
    }
}
