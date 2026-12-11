package com.luna.notes

import android.app.Activity
import android.graphics.Matrix
import android.graphics.Path
import android.graphics.RectF
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import androidx.ink.authoring.InProgressStrokeId
import androidx.ink.authoring.InProgressStrokesFinishedListener
import androidx.ink.authoring.InProgressStrokesView
import androidx.ink.brush.Brush
import androidx.ink.brush.StockBrushes
import androidx.ink.strokes.Stroke
import androidx.input.motionprediction.MotionEventPredictor
import io.flutter.embedding.android.FlutterView
import io.flutter.plugin.common.MethodChannel
import kotlin.math.abs

/** One native wet-ink surface per Activity. The Flutter document remains the
 * source of truth: only real (never predicted) input is committed at pen-up.
 * Native input consumes a whole stylus gesture, so Flutter never duplicates it.
 */
internal class NativeInkBridge(private val activity: Activity, private val channel: MethodChannel) {
    private data class Region(val id: String, val rect: RectF, val clip: RectF,
        val scale: Float, val width: Float, val color: Int, val pressure: Boolean,
        val originX: Float, val originY: Float, val exclusions: List<RectF>, val style: NativeBrushRenderer.Style,
        val brushZoom:Float, val brushOriginX:Float, val brushOriginY:Float,val enabled:Boolean)
    private data class Capture(val region: Region, val pointer: Int, val token: Int,
        val stroke: InProgressStrokeId?, val samples: NativeSampleBuffer = NativeSampleBuffer(),
        val pressureMin:Float=0f,val pressureMax:Float=0f,
        var lastPressure: Float = .5f, var lastTime: Long = -1L, var lastMotionTime: Long = -1L, var motionX:Double=Double.NaN, var motionY:Double=Double.NaN, var renderFailed: Boolean = false)
    private var regions = emptyList<Region>()
    private var wet: InProgressStrokesView? = null
    private var overlay: FrameLayout? = null
    private fun overlaySurface():FrameLayout? {
        overlay?.let{return it}
        val parent=activity.findViewById<FrameLayout>(android.R.id.content)?:return null
        return object:FrameLayout(activity){override fun dispatchTouchEvent(ev:MotionEvent):Boolean=false}.also{
            it.isClickable=false;it.isFocusable=false;parent.addView(it,FrameLayout.LayoutParams(-1,-1));overlay=it
        }
    }
    private var custom: NativeBrushPreview? = null
    private val rasterWorker=NativeRasterWorker()
    fun raster(args:Any?,result:MethodChannel.Result){
        val map=args as? Map<*,*> ?:run{result.error("RASTER","Invalid raster arguments",null);return}
        rasterWorker.submit(map){bytes,error->handler.post{if(error==null)result.success(bytes)else result.error("RASTER",error.javaClass.simpleName,null)}}
    }
    private fun customSurface():NativeBrushPreview?{custom?.let{return it};val parent=overlaySurface()?:return null;return NativeBrushPreview(activity).also{parent.addView(it,FrameLayout.LayoutParams(-1,-1));custom=it}}
    private var predictor: MotionEventPredictor? = null
    private var active: Capture? = null
    private val awaitingDry = LinkedHashMap<Int,Region>()
    private fun sameViewport(a:Region,b:Region):Boolean = a.id==b.id &&
        a.rect==b.rect && a.clip==b.clip && a.scale==b.scale &&
        a.brushZoom==b.brushZoom && a.brushOriginX==b.brushOriginX && a.brushOriginY==b.brushOriginY
    private fun reconcileViewport(next:List<Region>){
        val c=active
        if(c!=null && next.none{it.enabled&&sameViewport(c.region,it)}){
            val now=android.os.SystemClock.uptimeMillis()
            val ev=MotionEvent.obtain(now,now,MotionEvent.ACTION_CANCEL,0f,0f,0)
            try{cancel(c,ev)}finally{ev.recycle()}
        }
        // Committed samples remain in document coordinates while awaiting
        // a raster acknowledgment. Reproject only the pending stroke.
        for(token in awaitingDry.keys.toList()){
            val old=awaitingDry[token]?:continue
            val replacement=next.firstOrNull{it.id==old.id}
            if(replacement==null){awaitingDry.remove(token);custom?.remove(token);channel.invokeMethod("cancel",mapOf("id" to old.id,"token" to token));continue}
            val v=custom?:continue
            if(!sameViewport(old,replacement)||old.exclusions!=replacement.exclusions){
                val p=position(v)
                val clip=RectF(replacement.clip).apply{offset(-p[0].toFloat(),-p[1].toFloat())}
                val exclusions=replacement.exclusions.map{RectF(it).apply{offset(-p[0].toFloat(),-p[1].toFloat())}}
                v.reproject(token,clip,replacement.scale,replacement.originX-p[0],replacement.originY-p[1],exclusions,replacement.brushZoom,replacement.brushOriginX,replacement.brushOriginY)
                awaitingDry[token]=replacement
            }
        }
    }
    private var swallow = false
    private var available = true
    private var retryAfter = 0L
    private var sequence = 0
    private val handler = Handler(Looper.getMainLooper())
    private val acknowledged = mutableSetOf<InProgressStrokeId>()
    private val finished = mutableSetOf<InProgressStrokeId>()
    private val pending = mutableSetOf<InProgressStrokeId>()
    var committedStrokes = 0L
        private set
    var committedSamples = 0L
        private set
    var predictedEvents = 0L
        private set
    val activePreviewTiles:Int get()=custom?.activeTiles?:0
    val peakPreviewTiles:Int get()=custom?.peakTiles?:0
    val previewFallbacks:Long get()=custom?.vectorFallbacks?:0L
    val frontBufferFrames:Long get()=custom?.frontBufferFrames?:0L
    var lastError = ""
        private set

    private fun findFlutter(v: View): FlutterView? {
        if (v is FlutterView) return v
        if (v is ViewGroup) for (i in 0 until v.childCount) findFlutter(v.getChildAt(i))?.let { return it }
        return null
    }
    private fun position(v: View): IntArray = IntArray(2).also { v.getLocationInWindow(it) }
    private fun surface(): InProgressStrokesView? {
        wet?.let { return it }
        if (!available || Build.VERSION.SDK_INT < 29) return null
        return try {
            val parent = overlaySurface() ?: return null
            val view = InProgressStrokesView(activity).apply {
                isClickable = false; isFocusable = false
                importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
                addFinishedStrokesListener(object : InProgressStrokesFinishedListener {
                    override fun onStrokesFinished(strokes: Map<InProgressStrokeId, Stroke>) {
                        finished.addAll(strokes.keys)
                        removeReady()
                    }
                })
            }
            parent.addView(view, FrameLayout.LayoutParams(-1, -1))
            wet = view
            view.post { if (wet === view) try { view.eagerInit() } catch (e: Throwable) { lastError = e.javaClass.simpleName } }
            view
        } catch (e: Throwable) {
            available = false; lastError = e.javaClass.simpleName; null
        }
    }
    private fun removeReady() {
        val ids = finished.intersect(acknowledged)
        if (ids.isEmpty()) return
        try { wet?.removeFinishedStrokes(ids) } catch (_: Throwable) {}
        finished.removeAll(ids); acknowledged.removeAll(ids); pending.removeAll(ids)
    }
    private fun acknowledge(id: InProgressStrokeId) {
        if (!pending.contains(id)) return
        acknowledged.add(id); removeReady()
    }
    private fun rect(a: List<*>, d: Float, x: Float, y: Float): RectF = RectF(
        (a[0] as Number).toFloat()*d+x, (a[1] as Number).toFloat()*d+y,
        (a[2] as Number).toFloat()*d+x, (a[3] as Number).toFloat()*d+y)
    fun configure(args: Any?): Boolean {
        if (!available || Build.VERSION.SDK_INT < 29) return false
        val entries = args as? List<*> ?: emptyList<Any>()
        if (entries.isEmpty()) { reconcileViewport(emptyList()); regions = emptyList(); if(active == null) { hideWet() }; return true }
        val flutter = findFlutter(activity.window.decorView) ?: return false
        val p = position(flutter)
        regions = entries.mapNotNull { raw ->
            try {
                val m = raw as Map<*, *>; val d = (m["dpr"] as Number).toFloat()
                val r = rect(m["rect"] as List<*>, d, p[0].toFloat(), p[1].toFloat())
                val c = rect(m["clip"] as List<*>, d, p[0].toFloat(), p[1].toFloat())
                val scale = (m["scale"] as Number).toFloat()*d
                val exclusions = (m["exclude"] as? List<*>)?.map { rect(it as List<*>,d,p[0].toFloat(),p[1].toFloat()) } ?: emptyList()
                val style=(m["style"] as? Map<*,*>) ?: mapOf("color" to m["color"], "width" to m["width"], "pressureWidth" to m["pressure"])
                fun number(k:String,d:Float)=(style[k] as? Number)?.toFloat()?.takeIf{it.isFinite()}?:d
                if (scale <= 0 || !scale.isFinite() || c.isEmpty) null else Region(m["id"] as String, r, c, scale,
                    (m["width"] as Number).toFloat(), (m["color"] as Number).toInt(), m["pressure"] == true, r.left, r.top, exclusions, NativeBrushRenderer.readStyle(style,false),number("brushZoom",1f),number("brushOriginX",0f),number("brushOriginY",0f),m["enabled"]!=false)
            } catch (_: Exception) { null }
        }
        reconcileViewport(regions)
        if (regions.isEmpty()) return true
        // Do not allocate the separate stock Ink surface for custom freehand brushes.
        if(regions.any{it.enabled&&it.style.highlight}){
            val v=surface()?:run{regions=emptyList();return false}
            if(active==null&&pending.isEmpty())v.visibility=View.VISIBLE
        }
        if(regions.any{it.enabled&&!it.style.highlight})try{if(customSurface()==null){regions=emptyList();return false}}catch(e:Throwable){lastError=e.javaClass.simpleName;regions=emptyList();return false}
        return true
    }
    private fun hideWet() { wet?.maskPath = Path().apply { addRect(0f,0f,100000f,100000f,Path.Direction.CW) } }
    private fun applyMask(v: InProgressStrokesView, r: Region) {
        val p = position(v)
        v.motionEventToViewTransform = Matrix().apply { setTranslate(-p[0].toFloat(),-p[1].toFloat()) }
        val allowed = RectF(r.clip).apply { offset(-p[0].toFloat(),-p[1].toFloat()) }
        val mask = Path().apply { fillType = Path.FillType.EVEN_ODD; addRect(0f,0f,v.width.toFloat(),v.height.toFloat(),Path.Direction.CW); addRect(allowed,Path.Direction.CW) }
        for (item in r.exclusions) {
            val excluded = RectF(item).apply { offset(-p[0].toFloat(),-p[1].toFloat()) }
            if(excluded.intersect(allowed)) mask.addRect(excluded,Path.Direction.CW)
        }
        v.maskPath = mask
    }
    private fun sample(c: Capture, e: MotionEvent, i: Int, history: Int = -1, isFinal: Boolean = false) {
        val historical = history >= 0
        val x = if (historical) e.getHistoricalX(i,history) else e.getX(i)
        val y = if (historical) e.getHistoricalY(i,history) else e.getY(i)
        val t = if (historical) e.getHistoricalEventTime(history) else e.eventTime
        if (t < c.lastTime || !x.isFinite() || !y.isFinite()) return
        val raw = if (historical) e.getHistoricalPressure(i,history) else e.getPressure(i)
        val pressure = if (isFinal) c.lastPressure else NativeBrushMath.normalizedPressure(raw,c.pressureMin,c.pressureMax,c.region.pressure)
        val nx = ((x-c.region.originX)/c.region.scale).toDouble()
        val ny = ((y-c.region.originY)/c.region.scale).toDouble()
        if(!c.motionX.isFinite() || kotlin.math.hypot(nx-c.motionX,ny-c.motionY)>3.0){
            c.motionX=nx;c.motionY=ny;c.lastMotionTime=t
        }
        val n=c.samples.size
        if(n>=3 && abs(c.samples[n-3]-nx)<.0001 && abs(c.samples[n-2]-ny)<.0001 && abs(c.samples[n-1]-pressure)<.0001) { c.lastTime=t; return }
        c.samples.append(nx,ny,pressure.toDouble()); c.lastTime=t; c.lastPressure=pressure
    }
    private fun capture(c: Capture,e: MotionEvent,i: Int,isFinal: Boolean=false) {
        for(h in 0 until e.historySize) sample(c,e,i,h)
        sample(c,e,i,isFinal=isFinal)
    }
    fun dispatch(event: MotionEvent): Boolean {
        if (event.actionMasked == MotionEvent.ACTION_DOWN) {
            swallow=false
            if(event.getToolType(0)!=MotionEvent.TOOL_TYPE_STYLUS || android.os.SystemClock.uptimeMillis()<retryAfter) return false
            val x=event.x;val y=event.y
            val region=regions.lastOrNull { it.enabled && it.clip.contains(x,y) && it.exclusions.none { r -> r.contains(x,y) } } ?: return false
            try {
                val token=++sequence
                val useCustom=true
                val id:InProgressStrokeId?
                if(useCustom){
                    val v=customSurface()?:return false
                    if(!v.isAttachedToWindow||v.width<=0||v.height<=0)return false
                    val p=position(v)
                    val local=RectF(region.clip).apply{offset(-p[0].toFloat(),-p[1].toFloat())}
                    val exclusions=region.exclusions.map{RectF(it).apply{offset(-p[0].toFloat(),-p[1].toFloat())}}
                    if(!v.begin(token,local,region.scale,region.originX-p[0],region.originY-p[1],region.style,exclusions,region.brushZoom,region.brushOriginX,region.brushOriginY))return false
                    v.requestUnbufferedDispatch(event)
                    predictor=try{MotionEventPredictor.newInstance(v).also{it.record(event)}}catch(_:Throwable){null};id=null
                }else{
                    val v=surface()?:return false
                    if(!v.isAttachedToWindow||v.width<=0||v.height<=0)return false
                    applyMask(v,region)
                    v.requestUnbufferedDispatch(event)
                    predictor=try{MotionEventPredictor.newInstance(v).also{it.record(event)}}catch(_:Throwable){null}
                    val family=if(region.style.highlight) StockBrushes.highlighter(version=StockBrushes.HighlighterVersion.V1) else if(region.pressure) StockBrushes.pressurePen(StockBrushes.PressurePenVersion.V1) else StockBrushes.marker(StockBrushes.MarkerVersion.V1)
                    val size=(region.width*region.scale).coerceIn(.25f,512f)
                    val alpha=if(region.style.highlight)89 else (region.style.opacity*255).toInt().coerceIn(0,255)
                    val argb=(region.color and 0x00ffffff) or (alpha shl 24)
                    val brush=Brush.createWithColorIntArgb(family,argb,size,minOf(.1f,size*.25f))
                    id=v.startStroke(event,event.getPointerId(0),brush)
                }
                val range=event.device?.getMotionRange(MotionEvent.AXIS_PRESSURE,event.source)?:event.device?.getMotionRange(MotionEvent.AXIS_PRESSURE)
                val c=Capture(region,event.getPointerId(0),token,id,pressureMin=range?.min?:0f,pressureMax=range?.max?:0f)
                active=c;swallow=true;capture(c,event,0);if(id==null)custom?.update(token,c.samples)
                channel.invokeMethod("begin",mapOf("id" to region.id,"token" to c.token))
                return true
            } catch(e:Throwable){lastError=e.javaClass.simpleName;retryAfter=android.os.SystemClock.uptimeMillis()+2000;active=null;custom?.clear();return false}
        }
        if(!swallow) return false
        val c=active
        if(c!=null){
            val i=event.findPointerIndex(c.pointer)
            when(event.actionMasked){
                MotionEvent.ACTION_MOVE -> if(i>=0){
                    capture(c,event,i)
                    if(c.stroke==null){
                        // Predicted tail is transient. Never append it to c.samples.
                        val predicted=try{predictor?.record(event);predictor?.predict()}catch(_:Throwable){null}
                        var tail:DoubleArray?=null
                        if(predicted!=null)try{
                            val j=predicted.findPointerIndex(c.pointer)
                            if(j>=0){val px=predicted.getX(j);val py=predicted.getY(j);val pp=NativeBrushMath.normalizedPressure(predicted.getPressure(j),c.pressureMin,c.pressureMax,c.region.pressure)
                                if(px.isFinite()&&py.isFinite()&&kotlin.math.hypot((px-event.getX(i)).toDouble(),(py-event.getY(i)).toDouble())<=64*c.region.scale){
                                    tail=doubleArrayOf(((px-c.region.originX)/c.region.scale).toDouble(),((py-c.region.originY)/c.region.scale).toDouble(),pp.toDouble());predictedEvents++
                                }
                            }
                        }finally{predicted.recycle()}
                        custom?.update(c.token,c.samples,tail)
                    }else if(!c.renderFailed)try {
                        val predicted=try { predictor?.record(event); predictor?.predict() } catch(_:Throwable){null}
                        try { if(predicted!=null) predictedEvents++; wet?.addToStroke(event,c.pointer,c.stroke,predicted) } finally { predicted?.recycle() }
                    }catch(e:Throwable){c.renderFailed=true;lastError=e.javaClass.simpleName;try{c.stroke?.let{wet?.cancelStroke(it,event)}}catch(_:Throwable){}}
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP -> if(i>=0&&event.getPointerId(event.actionIndex)==c.pointer){
                    if(Build.VERSION.SDK_INT >= 33 && (event.flags and MotionEvent.FLAG_CANCELED) != 0) cancel(c,event)
                    else { capture(c,event,i,true); finish(c,event) }
                }
                MotionEvent.ACTION_POINTER_DOWN -> {
                    var fingers=0
                    for(p in 0 until event.pointerCount)if(event.getToolType(p)==MotionEvent.TOOL_TYPE_FINGER)fingers++
                    if(fingers>=2)cancel(c,event)
                }
                MotionEvent.ACTION_CANCEL -> cancel(c,event)
            }
        }
        if(event.actionMasked==MotionEvent.ACTION_UP||event.actionMasked==MotionEvent.ACTION_CANCEL) swallow=false
        return true
    }
    private fun finish(c:Capture,event:MotionEvent){
        active=null;predictor=null
        val stroke=c.stroke
        if(stroke==null){custom?.update(c.token,c.samples)}else if(!c.renderFailed){pending.add(stroke);try{wet?.finishStroke(event,c.pointer,stroke)}catch(e:Throwable){lastError=e.javaClass.simpleName;pending.remove(stroke);try{wet?.cancelStroke(stroke,event)}catch(_:Throwable){}}}
        if(stroke==null)awaitingDry[c.token]=c.region
        fun release(){if(stroke==null){awaitingDry.remove(c.token);custom?.remove(c.token)}else acknowledge(stroke)}
        committedStrokes++;committedSamples+=c.samples.size/3
        if(c.renderFailed){retryAfter=android.os.SystemClock.uptimeMillis()+2000}
        channel.invokeMethod("commit",mapOf("id" to c.region.id,"token" to c.token,"samples" to c.samples.packed(),"heldAtEnd" to (c.lastMotionTime>=0 && event.eventTime-c.lastMotionTime>=500L)),object:MethodChannel.Result{
            override fun success(result:Any?){if(result==true)release() else retryRaster(c.token,c.region.id,::release)}
            override fun error(code:String,message:String?,details:Any?){lastError=code;release()}
            override fun notImplemented(){release()}
        })
    }
    private fun retryRaster(token:Int,id:String,release:()->Unit){
        handler.postDelayed({
            if(!awaitingDry.containsKey(token))return@postDelayed
            channel.invokeMethod("awaitRaster",mapOf("id" to id,"token" to token),object:MethodChannel.Result{
                override fun success(result:Any?){if(result==true||result==null)release() else retryRaster(token,id,release)}
                override fun error(code:String,message:String?,details:Any?){lastError=code;release()}
                override fun notImplemented(){release()}
            })
        },120)
    }
    private fun cancel(c:Capture,event:MotionEvent){
        active=null;predictor=null
        custom?.remove(c.token)
        try{c.stroke?.let{wet?.cancelStroke(it,event)}}catch(_:Throwable){}
        channel.invokeMethod("cancel",mapOf("id" to c.region.id,"token" to c.token))
    }
    fun pause(){
        val c=active
        if(c!=null){val now=android.os.SystemClock.uptimeMillis();val ev=MotionEvent.obtain(now,now,MotionEvent.ACTION_CANCEL,0f,0f,0);try{cancel(c,ev)}finally{ev.recycle()}}
        regions=emptyList();swallow=false;for((token,r) in awaitingDry)channel.invokeMethod("cancel",mapOf("id" to r.id,"token" to token));awaitingDry.clear();hideWet();custom?.clear()
    }
    fun destroy(){pause();handler.removeCallbacksAndMessages(null);wet?.let{(it.parent as? ViewGroup)?.removeView(it)};wet=null;custom?.let{(it.parent as? ViewGroup)?.removeView(it)};custom=null;overlay?.let{(it.parent as? ViewGroup)?.removeView(it)};overlay=null;rasterWorker.close()}
    fun resetMetrics(){committedStrokes=0;committedSamples=0;predictedEvents=0;lastError="";custom?.resetMetrics()}
}
