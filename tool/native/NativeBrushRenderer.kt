package com.luna.notes

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.content.Context
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit
import kotlin.math.*

/** Page-space brush geometry, shared by the native custom wet preview and
 * Android worker rasterization. Only cache pixels are returned to Flutter;
 * the editable document remains vector points. */
internal object NativeBrushRenderer {
    data class Point(val x: Float, val y: Float, val pressure: Float) {
        fun mix(other: Point, t: Float) = Point(x + (other.x-x)*t,y+(other.y-y)*t,pressure+(other.pressure-pressure)*t)
    }
    data class Style(val kind: String, val color: Int, val width: Float, val pressure: Boolean,
        val opacity: Float, val smooth: Float, val angle: Float, val highlight: Boolean)
    private fun Map<*,*>.f(k:String,d:Float):Float = (get(k) as? Number)?.toFloat()?.takeIf { it.isFinite() } ?: d
    fun readStyle(m: Map<*,*>, dark: Boolean): Style {
        val raw = (m["color"] as? Number)?.toInt() ?: Color.BLACK
        fun linear(v:Int):Double { val c=v/255.0; return if(c<=.04045)c/12.92 else ((c+.055)/1.055).pow(2.4) }
        val lum=.2126*linear(Color.red(raw))+.7152*linear(Color.green(raw))+.0722*linear(Color.blue(raw))
        val color=if(dark&&lum<.025) 0xffeeeeee.toInt() else raw
        val kind=m["tool"] as? String ?: "pen"
        return Style(kind,color,(m.f("width",2.5f)*(if(m["nativeCalibrated"]==true)1.25f else 1f)).coerceIn(.1f,1024f),m["pressureWidth"]==true,
            m.f("opacity",1f).coerceIn(0f,1f),m.f("smooth",if(kind in listOf("line","rectangle","ellipse"))0f else .65f).coerceIn(0f,1f),m.f("angle",45f),m["highlight"]==true)
    }
    fun fromFlat(flat:List<Double>):List<Point> = List(flat.size/3){i -> Point(flat[i*3].toFloat(),flat[i*3+1].toFloat(),flat[i*3+2].toFloat().coerceIn(.08f,1f))}
    private val pencilBuffers=object:ThreadLocal<Array<FloatArray>>() {override fun initialValue()=Array(48){FloatArray(0)}}
    private class GrainRandom(var state:Int){fun nextFloat():Float{state=state xor (state shl 13);state=state xor (state ushr 17);state=state xor (state shl 5);return (state ushr 8)/16777216f}}
    private fun factor(s:Style,p:Point):Float = if(s.pressure) NativeBrushMath.widthFactor(p.pressure) else if(s.kind=="fountain") .2f+.8f*p.pressure else 1f
    private fun color(s:Style,alpha:Float=s.opacity):Int = (s.color and 0x00ffffff) or ((alpha.coerceIn(0f,1f)*255).roundToInt() shl 24)
    private class Scratch {val brush=Paint(Paint.ANTI_ALIAS_FLAG);val fill=Paint(Paint.ANTI_ALIAS_FLAG);val grain=Paint(Paint.ANTI_ALIAS_FLAG);val path=Path();val sizes=IntArray(48)}
    private val scratch=object:ThreadLocal<Scratch>(){override fun initialValue()=Scratch()}
    private fun paint(s:Style,p:Paint=scratch.get()!!.brush) = p.apply { color=NativeBrushRenderer.color(s); strokeJoin=Paint.Join.ROUND;strokeCap=Paint.Cap.ROUND;style=Paint.Style.STROKE }
    private fun dot(canvas:Canvas,s:Style,p:Point){if(s.kind=="pencil"){
        val w=NativeBrushMath.pencilHardWidth(s.width,p.pressure,s.pressure);val rng=GrainRandom(9173);val grain=paint(s,scratch.get()!!.grain)
        val n=(w*w*5).toInt().coerceIn(12,240);for(i in 0 until n){val a=rng.nextFloat()*2*PI;val r=sqrt(rng.nextFloat())*w/2;val opacity=rng.nextFloat();val radius=rng.nextFloat();grain.color=color(s,s.opacity*NativeBrushMath.pencilGrainAlpha(p.pressure,opacity));grain.strokeWidth=NativeBrushMath.pencilGrainDiameter(radius);canvas.drawPoint(p.x+(cos(a)*r).toFloat(),p.y+(sin(a)*r).toFloat(),grain)};return
    };if(s.highlight){canvas.drawLine(p.x,p.y,p.x+.01f,p.y,paint(s).apply{strokeCap=Paint.Cap.SQUARE;strokeWidth=s.width;color=NativeBrushRenderer.color(s,NativeBrushMath.highlightAlpha(s.opacity))});return};canvas.drawCircle(p.x,p.y,s.width*factor(s,p)/2,scratch.get()!!.fill.apply{style=Paint.Style.FILL;color=NativeBrushRenderer.color(s)})}
    private fun whole(s:Style)=s.highlight||s.kind in listOf("line","rectangle","ellipse","triangle","polygon")
    fun path(points:List<Point>,smooth:Float):Path=Path().apply{
        if(points.isEmpty())return@apply
        moveTo(points[0].x,points[0].y)
        for(i in 1 until points.lastIndex){val p=points[i];if(smooth==0f)lineTo(p.x,p.y) else {val before=p.mix(points[i-1],smooth*.5f);val after=p.mix(points[i+1],smooth*.5f);lineTo(before.x,before.y);quadTo(p.x,p.y,after.x,after.y)}}
        if(points.size>1)lineTo(points.last().x,points.last().y)
    }
    fun segment(canvas:Canvas,s:Style,pts:List<Point>,i:Int,tail:Boolean){
        val p=pts[i-1];val q=pts[i];val work=scratch.get()!!;val fill=work.fill.apply{style=Paint.Style.FILL;color=NativeBrushRenderer.color(s)}
        val brush=paint(s)
        if(s.kind=="calligraphy"||s.kind=="fountain"){
            val rad=s.angle*PI/180;val nx=cos(rad).toFloat()*s.width/2;val ny=sin(rad).toFloat()*s.width/2
            val a=factor(s,p);val b=factor(s,q)
            canvas.drawPath(work.path.apply{reset();moveTo(p.x+nx*a,p.y+ny*a);lineTo(q.x+nx*b,q.y+ny*b);lineTo(q.x-nx*b,q.y-ny*b);lineTo(p.x-nx*a,p.y-ny*a);close()},fill);return
        }
        if(s.kind=="pencil"){drawPencilChunk(canvas,s,pts,i,i+1);return}
        val start=if(i==1)p else p.mix(pts[i-2],s.smooth*.5f);val end=p.mix(q,1-s.smooth*.5f)
        brush.strokeWidth=s.width*(factor(s,p)+factor(s,q))/2
        canvas.drawPath(work.path.apply{reset();moveTo(start.x,start.y);quadTo(p.x,p.y,end.x,end.y)},brush)
        if(tail)canvas.drawLine(end.x,end.y,q.x,q.y,brush)
    }
    // Same chunk size and 4 pressure × 4 alpha × 3 radius buckets as Dart.
    private fun drawPencilChunk(canvas:Canvas,s:Style,pts:List<Point>,first:Int,end:Int){
        val work=scratch.get()!!;val grain=paint(s,work.grain);val groups=pencilBuffers.get()!!;val sizes=work.sizes;sizes.fill(0)
        for(i in first until end){
            val p=pts[i-1];val q=pts[i];val dx=q.x-p.x;val dy=q.y-p.y;val len=hypot(dx,dy);if(len<.001f)continue
            val nx=-dy/len;val ny=dx/len;val rng=GrainRandom(9173+i*131)
            val w=NativeBrushMath.pencilHardWidth(s.width,q.pressure,s.pressure)
            // Match the Flutter graphite pass; do not lay down a solid core.
            val count=NativeBrushMath.pencilGrainCount(len,w)
            val pb=(q.pressure*4f).toInt().coerceIn(0,3)
            for(j in 0 until count){
                val t=(j+rng.nextFloat())/count;val shift=((rng.nextFloat()+rng.nextFloat())*.5f-.5f)*w
                val ab=(rng.nextFloat()*4f).toInt().coerceIn(0,3)
                val rb=(rng.nextFloat()*3f).toInt().coerceIn(0,2)
                val bucket=pb*12+ab*3+rb;val offset=sizes[bucket]
                if(groups[bucket].size<offset+2)groups[bucket]=groups[bucket].copyOf(max(64,max(offset+2,groups[bucket].size*2)))
                groups[bucket][offset]=p.x+dx*t+nx*shift;groups[bucket][offset+1]=p.y+dy*t+ny*shift;sizes[bucket]+=2
            }
        }
        for(pb in 0..3)for(ab in 0..3)for(rb in 0..2){
            val bucket=pb*12+ab*3+rb;if(sizes[bucket]==0)continue
            grain.strokeWidth=NativeBrushMath.pencilGrainDiameter((rb+.5f)/3f)
            grain.color=color(s,s.opacity*NativeBrushMath.pencilGrainAlpha((pb+.5f)/4f,(ab+.5f)/4f))
            canvas.drawPoints(groups[bucket],0,sizes[bucket],grain)
        }
    }
    fun drawRange(canvas:Canvas,s:Style,pts:List<Point>,first:Int,end:Int,tail:Boolean){
        if(first>=end)return
        if(s.kind=="pencil"){drawPencilChunk(canvas,s,pts,first,end);return}
        for(i in first until end)segment(canvas,s,pts,i,tail&&i==pts.lastIndex)
    }
    fun draw(canvas:Canvas,s:Style,pts:List<Point>){
        if(pts.isEmpty())return
        if(pts.size==1){dot(canvas,s,pts[0]);return}
        if(whole(s)){canvas.drawPath(path(pts,s.smooth),paint(s).apply{strokeWidth=s.width;if(s.highlight){color=NativeBrushRenderer.color(s,NativeBrushMath.highlightAlpha(s.opacity));strokeCap=Paint.Cap.SQUARE}});return}
        var i=1
        while(i<pts.size){val end=min(i+12,pts.size);drawRange(canvas,s,pts,i,end,end==pts.size);i=end}
    }
    fun raster(args:Map<*,*>):ByteArray {
        val w=(args["pixelWidth"] as Number).toInt();val h=(args["pixelHeight"] as Number).toInt()
        require(w in 1..4096&&h in 1..4096&&w.toLong()*h*4<=16L*1024*1024)
        val density=(args["density"] as Number).toFloat();val pageWidth=(args["pageWidth"] as Number).toFloat()
        require(density.isFinite()&&density>0&&pageWidth.isFinite()&&pageWidth>0)
        val left=(args["left"] as Number).toFloat();val top=(args["top"] as Number).toFloat()
        require(left.isFinite()&&top.isFinite())
        val bitmap=Bitmap.createBitmap(w,h,Bitmap.Config.ARGB_8888)
        try {val canvas=Canvas(bitmap);canvas.scale(density,density);canvas.translate(-left,-top)
            val strokes=args["strokes"] as List<*>
            for(raw in strokes){val m=raw as? Map<*,*> ?:continue;val style=readStyle(m,args["dark"]==true)
                val pts=(m["points"] as? List<*>)?.mapNotNull{v->val p=v as? List<*> ?:return@mapNotNull null;val x=(p.getOrNull(0) as? Number)?.toFloat() ?:return@mapNotNull null;val y=(p.getOrNull(1) as? Number)?.toFloat() ?:return@mapNotNull null;val pressure=(p.getOrNull(2) as? Number)?.toFloat()?.takeIf{it.isFinite()}?.coerceIn(.08f,1f)?:1f;if(x.isFinite()&&y.isFinite())Point(x*pageWidth,y,pressure)else null}?:emptyList()
                draw(canvas,style,pts)
            }
            return ByteArrayOutputStream().use{out->check(bitmap.compress(Bitmap.CompressFormat.PNG,100,out));out.toByteArray()}
        }finally{bitmap.recycle()}
    }
}

/** Single bounded worker; rasterization and PNG encoding never execute on
 * the Android UI thread. Reject excess work so Flutter can retry/fallback. */
internal class NativeRasterWorker {
    private val worker=ThreadPoolExecutor(1,1,0L,TimeUnit.MILLISECONDS,ArrayBlockingQueue<Runnable>(2),Executors.defaultThreadFactory(),ThreadPoolExecutor.AbortPolicy())
    fun submit(args:Map<*,*>,done:(ByteArray?,Throwable?)->Unit){
        try{worker.execute{try{android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_BACKGROUND);done(NativeBrushRenderer.raster(args),null)}catch(e:Throwable){done(null,e)}}}catch(e:RejectedExecutionException){done(null,e)}
    }
    fun close(){worker.shutdownNow()}
}

/** Shared Android front-buffer wet ink. The document renderer remains the
 * final owner of each stroke; only confirmed samples are ever persisted.
 * The front-buffer callback runs on AndroidX's rendering thread. Immutable
 * snapshots cross from input to rendering; stable 12-segment pictures are
 * recorded once. This is an active-ink overlay, not a second document surface.
 */
@android.annotation.TargetApi(29)
internal class NativeBrushPreview(context:Context):android.widget.FrameLayout(context){
    // Immutable 64-sample blocks shared with the render thread. Publishing a
    // snapshot copies block references and only the unfinished block, never
    // every confirmed sample. Prediction is a read-only one-point extension.
    private class PointBuffer {
        private val blocks=ArrayList<List<NativeBrushRenderer.Point>>()
        private val tail=ArrayList<NativeBrushRenderer.Point>(64)
        var size=0; private set
        fun add(point:NativeBrushRenderer.Point) {
            tail.add(point);size++
            if(tail.size==64){blocks.add(tail.toList());tail.clear()}
        }
        fun snapshot():List<NativeBrushRenderer.Point> {
            val prefix=blocks.toList();val end=tail.toList();val count=size
            return object:AbstractList<NativeBrushRenderer.Point>(),java.util.RandomAccess {
                override val size:Int=count
                override fun get(index:Int):NativeBrushRenderer.Point {
                    if(index !in 0 until count)throw IndexOutOfBoundsException(index.toString())
                    val block=index/64
                    return if(block<prefix.size)prefix[block][index%64] else end[index%64]
                }
            }
        }
    }
    private fun predictedPoints(points:List<NativeBrushRenderer.Point>,prediction:NativeBrushRenderer.Point?):List<NativeBrushRenderer.Point> {
        if(prediction==null)return points
        return object:AbstractList<NativeBrushRenderer.Point>(),java.util.RandomAccess {
            override val size:Int=points.size+1
            override fun get(index:Int):NativeBrushRenderer.Point=if(index==points.size)prediction else points[index]
        }
    }
    private data class Layer(val clip:RectF,val exclude:List<RectF>,val scale:Float,val ox:Float,val oy:Float,
        val zoom:Float,val worldX:Float,val worldY:Float,val style:NativeBrushRenderer.Style,
        val points:PointBuffer = PointBuffer(),var predicted:NativeBrushRenderer.Point?=null,val geometry:Int=0)
    private data class Snapshot(val id:Int,val clip:RectF,val exclude:List<RectF>,val scale:Float,val ox:Float,val oy:Float,
        val style:NativeBrushRenderer.Style,val points:List<NativeBrushRenderer.Point>,val predicted:NativeBrushRenderer.Point?,val geometry:Int)
    private data class Chunk(val picture:android.graphics.Picture,val bounds:RectF)
    private class Retained(val chunks:MutableList<Chunk> = ArrayList(),var next:Int=1,
        var count:Int=-1,var geometry:Int=-1,var prediction:NativeBrushRenderer.Point?=null,var tailBounds:RectF=RectF(),var fullBounds:RectF=RectF())
    private val layers=LinkedHashMap<Int,Layer>()
    @Volatile private var scene:List<Snapshot> = emptyList()
    // Accessed exclusively by the front-buffer render callback.
    private val retained=HashMap<Int,Retained>()
    private val dirtyRegion=NativeDirtyRegion()
    private val activeIds=HashSet<Int>()
    private val dirtyRect=RectF()
    private val front=androidx.graphics.lowlatency.LowLatencyCanvasView(context)
    @Volatile private var useFront=true
    private val frames=java.util.concurrent.atomic.AtomicLong(0L)
    val frontBufferFrames:Long get()=frames.get()
    val activeTiles:Int get()=0
    val peakTiles:Int get()=0
    var vectorFallbacks:Long=0
        private set
    fun resetMetrics(){vectorFallbacks=0;frames.set(0)}
    init{
        isClickable=false;isFocusable=false;importantForAccessibility=IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS;setWillNotDraw(false)
        addView(front,android.widget.FrameLayout.LayoutParams(-1,-1))
        front.setRenderCallback(object:androidx.graphics.lowlatency.LowLatencyCanvasView.Callback{
            override fun onDrawFrontBufferedLayer(canvas:Canvas,width:Int,height:Int){safeRender(canvas,width,height,false)}
            override fun onRedrawRequested(canvas:Canvas,width:Int,height:Int){safeRender(canvas,width,height,true)}
        })
    }
    fun begin(token:Int,clip:RectF,scale:Float,ox:Float,oy:Float,style:NativeBrushRenderer.Style,
        exclude:List<RectF>,zoom:Float,worldX:Float,worldY:Float):Boolean{
        if(clip.isEmpty||!scale.isFinite()||scale<=0||!zoom.isFinite()||zoom<=0||layers.size>=4)return false
        layers[token]=Layer(RectF(clip),exclude.map{RectF(it)},scale*zoom,ox+worldX*scale,oy+worldY*scale,zoom,worldX,worldY,style)
        return true
    }
    private fun point(l:Layer,x:Double,y:Double,p:Double)=NativeBrushRenderer.Point(((x-l.worldX)/l.zoom).toFloat(),((y-l.worldY)/l.zoom).toFloat(),p.toFloat().coerceIn(.08f,1f))
    fun update(token:Int,flat:List<Double>,prediction:DoubleArray?=null){
        val l=layers[token]?:return
        for(i in l.points.size until flat.size/3)l.points.add(point(l,flat[i*3],flat[i*3+1],flat[i*3+2]))
        l.predicted=prediction?.takeIf{it.size==3}?.let{point(l,it[0],it[1],it[2])}
        publish()
    }
    fun reproject(token:Int,clip:RectF,scale:Float,ox:Float,oy:Float,exclude:List<RectF>,zoom:Float,worldX:Float,worldY:Float){
        val l=layers[token]?:return
        if(scale<=0||zoom<=0||!scale.isFinite()||!zoom.isFinite())return
        layers[token]=l.copy(clip=RectF(clip),exclude=exclude.map{RectF(it)},scale=scale*zoom,ox=ox+worldX*scale,oy=oy+worldY*scale,zoom=zoom,worldX=worldX,worldY=worldY,predicted=null,geometry=l.geometry+1)
        publish()
    }
    private fun publish(){
        scene=layers.map{(id,l)->Snapshot(id,l.clip,l.exclude,l.scale,l.ox,l.oy,l.style,l.points.snapshot(),l.predicted,l.geometry)}
        if(!useFront){invalidate();return}
        try{
            if(scene.isEmpty())front.clear()
            else front.renderFrontBufferedLayer()
        }catch(_:Throwable){disableFront()}
    }
    private fun disableFront(){
        if(!useFront)return
        useFront=false;vectorFallbacks++
        try{front.clear()}catch(_:Throwable){}
        front.visibility=android.view.View.GONE;invalidate()
    }
    private fun safeRender(canvas:Canvas,width:Int,height:Int,full:Boolean){
        if(!useFront)return
        try{render(canvas,width,height,full)}catch(_:Throwable){post{disableFront()}}
    }
    override fun onDraw(canvas:Canvas){
        super.onDraw(canvas);if(useFront)return
        for(s in scene){canvas.save();transform(canvas,s);NativeBrushRenderer.draw(canvas,s.style,predictedPoints(s.points,s.predicted));canvas.restore()}

    }
    private fun bounds(s:Snapshot,pts:List<NativeBrushRenderer.Point>,first:Int=0,end:Int=pts.size):RectF{
        val r=RectF();if(first>=end)return r
        var left=Float.POSITIVE_INFINITY;var top=Float.POSITIVE_INFINITY;var right=Float.NEGATIVE_INFINITY;var bottom=Float.NEGATIVE_INFINITY
        for(i in first until end){val p=pts[i];left=min(left,p.x);top=min(top,p.y);right=max(right,p.x);bottom=max(bottom,p.y)}
        val pad=(s.style.width*2f+3f)*s.scale
        r.set(left*s.scale+s.ox-pad,top*s.scale+s.oy-pad,right*s.scale+s.ox+pad,bottom*s.scale+s.oy+pad)
        if(!r.intersect(s.clip))r.setEmpty();return r
    }
    private fun transform(canvas:Canvas,s:Snapshot){
        canvas.clipRect(s.clip);for(r in s.exclude)canvas.clipOutRect(r)
        canvas.translate(s.ox,s.oy);canvas.scale(s.scale,s.scale)
    }
    private fun render(canvas:Canvas,width:Int,height:Int,full:Boolean){
        if(width<=0||height<=0)return
        val current=scene
        val ids=activeIds;ids.clear();for(s in current)ids.add(s.id);val damage=dirtyRegion;damage.reset()
        fun addDamage(r:RectF){damage.union(r.left,r.top,r.right,r.bottom)}
        // Removal invalidates only the former stroke, including any prediction.
        val iterator=retained.entries.iterator();while(iterator.hasNext()){val entry=iterator.next();if(entry.key !in ids){addDamage(entry.value.fullBounds);iterator.remove()}}
        for(s in current){
            if(s.points.isEmpty())continue
            val cache=retained.getOrPut(s.id){Retained()}
            if(cache.geometry!=s.geometry){addDamage(cache.fullBounds);cache.chunks.clear();cache.next=1;cache.count=-1;cache.fullBounds.setEmpty();cache.tailBounds.setEmpty();cache.geometry=s.geometry}
            val changed=cache.count!=s.points.size||cache.prediction!=s.predicted
            if(!changed&&!full)continue
            addDamage(cache.tailBounds)
            // A tail segment can still change when the next real sample arrives.
            // Keep only confirmed, nonterminal chunks in the reusable prefix.
            while(!s.style.highlight&&cache.next+12<=s.points.size-1){
                val first=cache.next;val end=first+12;val picture=android.graphics.Picture()
                val target=picture.beginRecording(width,height);target.save();transform(target,s)
                NativeBrushRenderer.drawRange(target,s.style,s.points,first,end,false);target.restore();picture.endRecording()
                val chunk=Chunk(picture,bounds(s,s.points,max(0,first-2),end))
                cache.chunks.add(chunk);cache.next=end;addDamage(chunk.bounds);cache.fullBounds.union(chunk.bounds)
            }
            val all=predictedPoints(s.points,s.predicted)
            cache.tailBounds=bounds(s,all,if(s.style.highlight)max(0,cache.count-3)else max(0,cache.next-2),all.size)
            cache.fullBounds.union(cache.tailBounds);addDamage(cache.tailBounds)
            cache.count=s.points.size;cache.prediction=s.predicted
        }
        // AndroidX explicitly requests a reconstruction after surface loss.
        // Normal front-buffer callbacks update only changed stroke pixels,
        // including the former prediction and any intersecting retained chunks.
        val damageBounds=damage.clipped(width,height,full)?:return
        val dirty=dirtyRect;dirty.set(damageBounds.left,damageBounds.top,damageBounds.right,damageBounds.bottom)
        frames.incrementAndGet()
        canvas.save();canvas.clipRect(dirty);canvas.drawColor(Color.TRANSPARENT,android.graphics.PorterDuff.Mode.CLEAR)
        // Repaint overlapping chunks in stroke order to preserve translucent
        // overlap when clearing the previous prediction or an acknowledged stroke.
        for(s in current){
            if(s.points.isEmpty())continue
            val cache=retained[s.id]?:continue
            for(chunk in cache.chunks)if(RectF.intersects(chunk.bounds,dirty))canvas.drawPicture(chunk.picture)
            if(!RectF.intersects(if(s.style.highlight)cache.fullBounds else cache.tailBounds,dirty))continue
            val all=predictedPoints(s.points,s.predicted)
            canvas.save();transform(canvas,s)
            if(all.size==1||s.style.highlight)NativeBrushRenderer.draw(canvas,s.style,all)
            else {
                var i=cache.next
                while(i<all.size){val end=min(i+12,all.size);NativeBrushRenderer.drawRange(canvas,s.style,all,i,end,end==all.size);i=end}
            }
            canvas.restore()
        }
        canvas.restore()
    }
    fun remove(token:Int){if(layers.remove(token)!=null)publish()}
    fun clear(){layers.clear();publish()}
}
