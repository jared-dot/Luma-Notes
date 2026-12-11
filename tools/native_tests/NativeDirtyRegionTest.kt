package com.luna.notes

fun main(){
    val dirty=NativeDirtyRegion()
    check(dirty.clipped(1000,800,false)==null)
    // Former prediction plus the confirmed replacement tail.
    dirty.union(10f,20f,45f,60f)
    dirty.union(32f,40f,65f,80f)
    check(dirty.clipped(1000,800,false)==NativeDirtyRegion.Bounds(10f,20f,65f,80f))
    check(dirty.clipped(50,50,false)==NativeDirtyRegion.Bounds(10f,20f,50f,50f))
    check(dirty.clipped(1000,800,true)==NativeDirtyRegion.Bounds(0f,0f,1000f,800f))
    val removed=NativeDirtyRegion()
    removed.union(-20f,-10f,12f,15f)
    check(removed.clipped(1000,800,false)==NativeDirtyRegion.Bounds(0f,0f,12f,15f))
    val malformed=NativeDirtyRegion()
    malformed.union(Float.NaN,0f,1f,1f)
    malformed.union(10f,10f,5f,5f)
    check(malformed.clipped(1000,800,false)==null)
    check(malformed.clipped(0,800,true)==null)
    println("NativeDirtyRegion: 7 assertions passed")
}
