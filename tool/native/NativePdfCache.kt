package com.luna.notes

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

// PdfRenderer owns the descriptor only after successful construction.
internal fun openPdfRenderer(file:File):PdfRenderer {
    val fd=ParcelFileDescriptor.open(file,ParcelFileDescriptor.MODE_READ_ONLY)
    try{return PdfRenderer(fd)}catch(e:Throwable){try{fd.close()}catch(_:Exception){};throw e}
}

// Reuse exactly the same bounded rendering path for import and normal display.
// No Flutter surface or image-cache dependency is needed here.
internal fun renderPdfPage(page:PdfRenderer.Page,edge:Int,target:File,onStage:(String)->Unit){
    onStage("render-bitmap")
    val (w,h)=PdfImportChecks.dimensions(page.width,page.height,edge)
    val matrix=Matrix().apply{setScale(w.toFloat()/page.width,h.toFloat()/page.height)}
    val bitmap=Bitmap.createBitmap(w,h,Bitmap.Config.ARGB_8888)
    try{
        bitmap.eraseColor(Color.WHITE)
        onStage("render-page")
        page.render(bitmap,null,matrix,PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
        onStage("render-encode")
        target.outputStream().use{if(!bitmap.compress(Bitmap.CompressFormat.PNG,100,it))throw PdfImportException("PDF_RENDER_ENCODE","Could not encode the rendered PDF page")}
    }finally{bitmap.recycle()}
}

/** Native PdfRenderer generates only the requested page. The original source
 * is immutable and all generated images are disposable Android cache files. */
internal object NativePdfCache {
    private val worker=Executors.newSingleThreadExecutor()
    private val rendering=java.util.concurrent.atomic.AtomicBoolean(false)
    private val handler=android.os.Handler(android.os.Looper.getMainLooper())
    private var lastPrune=0L
    private var bytesSincePrune=0L
    private class DisplayStatus(val index:Int,val edge:Int){
        @Volatile var stage="render-source"
        @Volatile var width=0
        @Volatile var height=0
        @Volatile var pageCount=0
        fun details(type:String="")=mapOf("stage" to stage,"page" to index+1,"pages" to pageCount,"width" to width,"height" to height,"edge" to edge,"type" to type)
    }
    fun render(activity:Activity,path:String,index:Int,requestedEdge:Int,result:MethodChannel.Result){
        if(!rendering.compareAndSet(false,true)){result.error("PDF_RENDER_BUSY","A previous PDF page is still rendering. Retry the page when it finishes, or restart Notes if it does not recover.",mapOf("stage" to "render-queue","page" to index+1));return}
        val status=DisplayStatus(index,requestedEdge)
        val delivered=java.util.concurrent.atomic.AtomicBoolean(false)
        val watchdog=Runnable{
            if(delivered.compareAndSet(false,true)){
                android.util.Log.w("LunaPdf","page render deadline ${status.details()}")
                result.error("PDF_RENDER_TIMEOUT","PDF page exceeded the 30 second native render deadline. Retry the page or reopen Notes.",status.details())
            }
        }
        handler.postDelayed(watchdog,PdfImportChecks.DISPLAY_TIMEOUT_MS)
        // All MethodChannel completions are on the main thread and exactly once.
        fun finish(send:()->Unit){
            handler.post{
                handler.removeCallbacks(watchdog)
                rendering.set(false)
                if(delivered.compareAndSet(false,true))send()
            }
        }
        try{worker.execute{
            try{
                android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_BACKGROUND)
                val source=File(path).canonicalFile
                val root=File(activity.cacheDir,"native-pdf-sources").canonicalFile
                if(source.parentFile!=root||!source.isFile||!source.name.matches(Regex("[0-9a-f]{64}\\.pdf")))throw PdfImportException("PDF_SOURCE_MISSING","PDF source unavailable; restore or reimport the original PDF")
                status.stage="render-cache"
                val edge=requestedEdge.coerceIn(128,4096);val folder=File(activity.cacheDir,"native-pdf-pages").apply{mkdirs()}
                val target=File(folder,"v2-${source.nameWithoutExtension}-$index-$edge.png")
                val needsRender=!target.exists()||target.length()==0L
                if(needsRender){
                    if(target.exists())target.delete()
                    val tmp=File(folder,"${target.name}.pending")
                    try{status.stage="render-open";openPdfRenderer(source).use{renderer->
                        status.pageCount=renderer.pageCount
                        if(index !in 0 until status.pageCount)throw PdfImportException("PDF_PAGE_INDEX","PDF page does not exist")
                        status.stage="render-open-page";renderer.openPage(index).use{page->
                            status.width=page.width;status.height=page.height
                            renderPdfPage(page,edge,tmp){step->
                                status.stage=step
                                if(delivered.get())throw PdfImportException("PDF_RENDER_TIMEOUT","Page render deadline expired")
                            }
                        }
                        status.stage="render-close"
                    };status.stage="render-cache";if(!tmp.renameTo(target))throw PdfImportException("PDF_RENDER_STORAGE","Could not commit page cache; check available storage")}finally{tmp.delete()}
                }
                target.setLastModified(System.currentTimeMillis())
                // Throttle directory scans during sequential page viewing.
                val now=android.os.SystemClock.elapsedRealtime()
                if(needsRender)bytesSincePrune+=target.length()
                if(now-lastPrune>=15000L||bytesSincePrune>=16L*1024*1024){
                    lastPrune=now;bytesSincePrune=0L
                    val files=folder.listFiles()?.filter{it.isFile&&it.name.endsWith(".png")}?.sortedBy{it.lastModified()}?:emptyList()
                    var bytes=files.sumOf{it.length()};for(f in files){if(bytes<=128L*1024*1024)break;if(f==target)continue;val size=f.length();if(f.delete())bytes-=size}
                }
                finish{result.success(target.absolutePath)}
            }catch(e:Throwable){
                val stage=status.stage
                val code=when(e){is PdfImportException->e.code;is OutOfMemoryError->"PDF_RENDER_MEMORY";is SecurityException->if(stage=="render-open")"PDF_PROTECTED" else "PDF_PERMISSION";is java.io.IOException->if(stage=="render-open")"PDF_CORRUPT" else "PDF_RENDER_STORAGE";else->"PDF_RENDER"}
                val message=when(code){"PDF_RENDER_MEMORY"->"Not enough memory to render this PDF page; try Smaller quality";"PDF_PROTECTED"->"PDF is password protected or encrypted; export an unlocked copy";"PDF_PERMISSION"->"Access denied while rendering the PDF";"PDF_CORRUPT"->"Android could not open this PDF; try exporting a fresh copy";"PDF_RENDER_STORAGE"->"Could not store the rendered PDF page; check available storage";else->if(e is PdfImportException)e.message else "Android could not render this PDF page"}
                val details=status.details(e.javaClass.simpleName)
                android.util.Log.w("LunaPdf","$stage $code $details")
                finish{result.error(code,message,details)}
            }
        }}catch(e:Exception){finish{result.error("PDF_RENDER_QUEUE","Could not start the PDF page renderer.",status.details(e.javaClass.simpleName))}}
    }
}
