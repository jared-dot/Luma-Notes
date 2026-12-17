from pathlib import Path
import xml.etree.ElementTree as ET
import re

ns = 'http://schemas.android.com/apk/res/android'
ET.register_namespace('android', ns)
p = Path('android/app/src/main/AndroidManifest.xml')
t = ET.parse(p)
r = t.getroot()
for permission in ('android.permission.REQUEST_INSTALL_PACKAGES','android.permission.INTERNET','android.permission.ACCESS_NETWORK_STATE'):
    if not any(x.get(f'{{{ns}}}name') == permission for x in r.findall('uses-permission')):
        r.insert(0, ET.Element('uses-permission', {f'{{{ns}}}name': permission}))
a = r.find('application')
a.set(f'{{{ns}}}label', 'Notes')
a.set(f'{{{ns}}}allowBackup', 'false')
a.set(f'{{{ns}}}usesCleartextTraffic', 'false')
t.write(p, encoding='utf-8', xml_declaration=True)
p = Path('android/app/build.gradle.kts')
if not p.exists():
    raise SystemExit('Expected Kotlin Android Gradle scaffold from pinned Flutter SDK.')
text = p.read_text()
text = re.sub(r'minSdk\s*=\s*flutter\.minSdkVersion', 'minSdk = 24', text)
if 'applicationId = "com.luna.notes"' not in text:
    raise SystemExit('Unexpected application ID; refusing to build.')
text = 'import java.util.Properties\n\n' + text
config = """val notesSigning = Properties()
val notesSigningFile = rootProject.file("key.properties")
if (notesSigningFile.exists()) {
    notesSigningFile.inputStream().use { notesSigning.load(it) }
}

android {
    signingConfigs {
        create("notesRelease") {
            if (notesSigningFile.exists()) {
                storeFile = file(notesSigning.getProperty("storeFile"))
                storePassword = notesSigning.getProperty("storePassword")
                keyAlias = notesSigning.getProperty("keyAlias")
                keyPassword = notesSigning.getProperty("keyPassword")
                storeType = "PKCS12"
            }
        }
    }
"""
if text.count('android {') != 1 or text.count('signingConfig = signingConfigs.getByName("debug")') != 1:
    raise SystemExit('Unexpected Flutter signing scaffold; refusing debug fallback.')
text = text.replace('android {', config, 1)
text = text.replace('signingConfig = signingConfigs.getByName("debug")', 'signingConfig = signingConfigs.getByName("notesRelease")', 1)
# Jetpack Ink stable authoring and Android motion prediction.
text += '\n\ndependencies {\n    implementation("androidx.ink:ink-authoring:1.0.0")\n    implementation("androidx.ink:ink-brush:1.0.0")\n    implementation("androidx.ink:ink-strokes:1.0.0")\n    implementation("androidx.input:input-motionprediction:1.0.0")\n    implementation("androidx.graphics:graphics-core:1.0.3")\n}\n'
p.write_text(text)

# Generate vector adaptive icons in the generated scaffold (no extra workflow copies).
res = Path('android/app/src/main/res')
colors = ['DCB12C','4389EF','9270DA','45A77B','DC777E','D47743','CF4545','289CAA','555760','9B785D']
# Single silhouette: note with three negative-space lines and a diagonal pen.
# Even-odd fill preserves transparent line cutouts for launcher tinting.
shape = 'M29,25 Q25,25 25,32 L25,77 Q25,84 32,84 L62,84 L65,76 L77,62 L77,32 Q77,25 70,25 Z M36,38 L66,38 L66,42 L36,42 Z M36,49 L66,49 L66,53 L36,53 Z M36,60 L55,60 L55,64 L36,64 Z M63,88 L66,77 L82,59 L90,66 L73,85 Z M84,57 L87,53 Q90,50 93,53 L96,56 Q99,59 96,62 L93,65 Z'
def write_res(folder,name,content):
    d=res/folder; d.mkdir(parents=True,exist_ok=True); (d/(name+'.xml')).write_text(content)
def vector(color,background=None):
    return f'<vector xmlns:android="{ns}" android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">'+(f'<path android:fillColor="#{background}" android:pathData="M0,0 H108 V108 H0 Z"/>' if background else '')+f'<group android:pivotX="54" android:pivotY="54" android:scaleX="0.78" android:scaleY="0.78"><path android:fillColor="#{color}" android:fillType="evenOdd" android:pathData="{shape}"/></group></vector>'
write_res('drawable','luna_foreground',vector('FFFFFF'))
write_res('drawable','luna_mono',vector('FFFFFF'))
for i,color in enumerate(colors):
    name=f'luna_icon_{i}'
    write_res('drawable',name,vector('FFFFFF',color))
    write_res('drawable-v26',name,f'<adaptive-icon xmlns:android="{ns}"><background android:drawable="@color/luna_bg_{i}"/><foreground android:drawable="@drawable/luna_foreground"/></adaptive-icon>')
    write_res('drawable-v33',name,f'<adaptive-icon xmlns:android="{ns}"><background android:drawable="@color/luna_bg_{i}"/><foreground android:drawable="@drawable/luna_foreground"/><monochrome android:drawable="@drawable/luna_mono"/></adaptive-icon>')
write_res('values','luna_colors','<resources>'+''.join(f'<color name="luna_bg_{i}">#{c}</color>' for i,c in enumerate(colors))+'</resources>')
manifest=Path('android/app/src/main/AndroidManifest.xml'); tree=ET.parse(manifest); app=tree.getroot().find('application'); attr=lambda name:f'{{{ns}}}{name}'
ET.SubElement(app,'receiver',{attr('name'):'.UpdateResult',attr('exported'):'false'})
app.set(attr('icon'),'@drawable/luna_icon_0')
activity=app.find('activity'); activity.set(attr('exported'),'true')
for f in list(activity.findall('intent-filter')):
    if any(c.get(attr('name'))=='android.intent.category.LAUNCHER' for c in f.findall('category')): activity.remove(f)
for i in range(len(colors)):
    alias=ET.SubElement(app,'activity-alias',{attr('name'):f'.Launcher{i}',attr('targetActivity'):'.MainActivity',attr('enabled'):'true' if i==0 else 'false',attr('exported'):'true',attr('label'):'Notes',attr('icon'):f'@drawable/luna_icon_{i}'})
    intent=ET.SubElement(alias,'intent-filter');ET.SubElement(intent,'action',{attr('name'):'android.intent.action.MAIN'});ET.SubElement(intent,'category',{attr('name'):'android.intent.category.LAUNCHER'})
tree.write(manifest,encoding='utf-8',xml_declaration=True)
kt=Path('android/app/src/main/kotlin/com/luna/notes/MainActivity.kt')
kt.write_text('''package com.luna.notes
import android.content.ComponentName
import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.content.Intent
import android.app.Activity
import android.media.MediaPlayer
import android.media.MediaMetadataRetriever
import android.view.MotionEvent
import android.util.Base64
import java.io.ByteArrayOutputStream
import java.io.File
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
class MainActivity: FlutterActivity() {
    private var nativeInk: NativeInkBridge? = null
    private var nativeStylusEvents = 0L
    private var nativeHistoricalSamples = 0L
    // Ask Android to deliver stylus input without the usual batching delay.
    // Flutter still owns document-space hit testing and the persisted strokes.
    override fun dispatchTouchEvent(event: MotionEvent): Boolean {
        if ((0 until event.pointerCount).any { event.getToolType(it) == MotionEvent.TOOL_TYPE_STYLUS || event.getToolType(it) == MotionEvent.TOOL_TYPE_ERASER }) {
            nativeStylusEvents++
            nativeHistoricalSamples += event.historySize.toLong()
        }
        if (event.actionMasked == MotionEvent.ACTION_DOWN &&
            (event.getToolType(0) == MotionEvent.TOOL_TYPE_STYLUS || event.getToolType(0) == MotionEvent.TOOL_TYPE_ERASER)) {
            window.decorView.requestUnbufferedDispatch(event)
        }
        if (nativeInk?.dispatch(event) == true) return true
        return super.dispatchTouchEvent(event)
    }
    private val audioPlayers = mutableMapOf<String, MediaPlayer>()
    private val audioPending = mutableMapOf<String, MethodChannel.Result>()
    private fun releaseAudio(id: String) {
        audioPending.remove(id)?.error("CANCELLED", "Audio preparation cancelled", null)
        audioPlayers.remove(id)?.release()
    }
    override fun onPause() {
        nativeInk?.pause()
        audioPlayers.values.forEach { try { if(it.isPlaying) it.pause() } catch (_:Exception) {} }
        super.onPause()
    }
    override fun onDestroy() {
        cancelPdfImport()
        nativeInk?.destroy()
        nativeInk = null
        audioPlayers.keys.toList().forEach { releaseAudio(it) }
        super.onDestroy()
    }
    private class PdfJob(val request: Int, val token:String, val result: MethodChannel.Result, val previewEdge:Int) {
        @Volatile var cancelled = false
        @Volatile var stream: java.io.InputStream? = null
        @Volatile var stage = "Selecting PDF…"
        @Volatile var stageCode = "picker"
        @Volatile var bytes = 0L
        @Volatile var page = 0
        @Volatile var pages = 0
        @Volatile var width = 0
        @Volatile var height = 0
        fun diagnostics():Map<String,Any> = mapOf("stage" to stageCode,"label" to stage,"bytes" to bytes,"page" to page,"pages" to pages,"width" to width,"height" to height)
        var picking = true
    }
    private var pdfJob: PdfJob? = null
    private val pdfWorkerBusy=java.util.concurrent.atomic.AtomicBoolean(false)
    private val pdfHandler=android.os.Handler(android.os.Looper.getMainLooper())
    private var nextPdfRequest = 8251
    private fun cancelPdfImport(token:String?=null) {
        val job=pdfJob ?: return
        if(token!=null && job.token!=token)return
        pdfJob=null
        job.cancelled=true
        if(job.picking)try{finishActivity(job.request)}catch(_:Exception){}
        job.result.success(null)
        job.stream?.let { stream -> Thread { try{stream.close()}catch(_:Exception){} }.start() }
    }
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        val job=pdfJob ?: return
        if(requestCode!=job.request)return
        job.picking=false
        if(resultCode!=Activity.RESULT_OK){pdfJob=null;job.result.success(null);return}
        val uri=data?.data ?: data?.clipData?.let{if(it.itemCount>0)it.getItemAt(0).uri else null}
        if(uri==null){pdfJob=null;job.result.error("PDF_URI","Picker returned no document URI",mapOf("stage" to "picker"));return}
        inspectPdf(job,uri)
    }
    private fun inspectPdf(job: PdfJob, uri:android.net.Uri) {
        if(!pdfWorkerBusy.compareAndSet(false,true)){
            pdfJob=null;job.result.error("PDF_WORKER_BUSY","A previous PDF operation is still stopping. Reopen Notes if it does not recover.",mapOf("stage" to "inspect"));return
        }
        Thread {
            var temp: File? = null
            var preview: File? = null
            val watchdog=Runnable {
                if(pdfJob===job&&!job.cancelled){
                    val details=job.diagnostics()+mapOf("edge" to job.previewEdge)
                    job.cancelled=true;pdfJob=null
                    android.util.Log.w("LunaPdf","First-page preview deadline: ${job.stageCode}")
                    job.result.error("PDF_RENDER_TIMEOUT","First PDF page exceeded the 25 second render deadline. Try a simpler or re-exported PDF.",details)
                }
            }
            var stage="copy"
            try {
                if(job.cancelled)return@Thread
                stage="provider";job.stageCode=stage
                job.stage="Opening PDF from document provider…"
                android.util.Log.i("LunaPdf","import copy started")
                var name="Imported PDF"
                try{contentResolver.query(uri,arrayOf(android.provider.OpenableColumns.DISPLAY_NAME),null,null,null)?.use{c->if(c.moveToFirst())name=c.getString(0)?:name}}catch(_:Exception){}
                stage="temp";job.stageCode=stage
                val inputFile=File.createTempFile("luna-import-", ".pdf", cacheDir)
                temp=inputFile
                stage="provider";job.stageCode=stage
                val input=contentResolver.openInputStream(uri) ?: throw PdfImportException("PDF_READ","Document provider could not open the PDF")
                job.stream=input
                stage="copy";job.stageCode=stage;job.stage="Copying PDF from document provider…"
                val size=input.use{stream->inputFile.outputStream().use{out->PdfImportChecks.copy(stream,out,{job.cancelled},onProgress={job.bytes=it})}}
                job.stream=null;job.bytes=size
                stage="header";job.stageCode=stage;job.stage="Checking PDF header…";inputFile.inputStream().use{PdfImportChecks.validateHeader(it)}
                stage="inspect";job.stageCode=stage;job.stage="Inspecting PDF pages…"
                android.util.Log.i("LunaPdf","import inspection started bytes=$size")
                val pages=ArrayList<String>()
                openPdfRenderer(inputFile).use { renderer ->
                    val count=renderer.pageCount;job.pages=count
                    if(count !in 1..PdfImportChecks.MAX_PAGES)throw PdfImportException("PDF_PAGE_COUNT","PDF must contain 1 to 5000 pages")
                    for(i in 0 until count){
                        if(job.cancelled)throw PdfImportException("CANCELLED","Import cancelled")
                        job.page=i+1;job.width=0;job.height=0
                        if(i%16==0)job.stage="Inspecting PDF page ${i+1} of $count…"
                        renderer.openPage(i).use{page->job.width=page.width;job.height=page.height;PdfImportChecks.dimensions(page.width,page.height,128);pages.add("${page.width}:${page.height}")}
                    }
                    if(job.cancelled)return@Thread
                    // Validate the first page on this import worker, not behind queued editor pages.
                    stage="render-temp";job.stageCode=stage;job.stage="Preparing first PDF page…";job.page=1;job.width=0;job.height=0
                    pdfHandler.postDelayed(watchdog,PdfImportChecks.PREVIEW_TIMEOUT_MS)
                    val previewFile=File.createTempFile("luna-preview-", ".png", cacheDir);preview=previewFile
                    stage="render-open-page";job.stageCode=stage;job.stage="Rendering first PDF page…"
                    renderer.openPage(0).use{page->
                        job.width=page.width;job.height=page.height
                        renderPdfPage(page,job.previewEdge,previewFile){step->
                            if(job.cancelled)throw PdfImportException("CANCELLED","Import cancelled")
                            stage=step;job.stageCode=step;job.stage=if(step=="render-encode")"Encoding first PDF page…" else "Rendering first PDF page…"
                        }
                    }
                    if(previewFile.length()==0L)throw PdfImportException("PDF_RENDER_EMPTY","First page renderer produced an empty image")
                    stage="render-close";job.stageCode=stage
                }
                if(job.cancelled)return@Thread
                android.util.Log.i("LunaPdf","import inspection and preview completed pages=${pages.size}")
                val previewFile=checkNotNull(preview)
                temp=null;preview=null
                runOnUiThread { if(pdfJob!==job||job.cancelled){inputFile.delete();previewFile.delete()}else{pdfJob=null;job.result.success(mapOf("path" to inputFile.absolutePath,"previewPath" to previewFile.absolutePath,"previewEdge" to job.previewEdge,"pages" to pages,"name" to name,"size" to size))} }
            } catch(e:Throwable){
                val code=when(e){is PdfImportException->e.code;is SecurityException->if(stage=="inspect")"PDF_PROTECTED" else "PDF_PERMISSION";is OutOfMemoryError->if(stage.startsWith("render"))"PDF_RENDER_MEMORY" else "PDF_MEMORY";is java.io.FileNotFoundException->if(stage=="provider")"PDF_PROVIDER_MISSING" else if(stage=="inspect")"PDF_CORRUPT" else if(stage.startsWith("render"))"PDF_RENDER_STORAGE" else "PDF_IO";is java.io.IOException->if(stage=="inspect")"PDF_CORRUPT" else if(stage.startsWith("render"))"PDF_RENDER_STORAGE" else "PDF_IO";is IllegalArgumentException->if(stage=="inspect")"PDF_CORRUPT" else "PDF_INSPECT";else->if(stage.startsWith("render"))"PDF_RENDER" else "PDF_INSPECT"}
                val message=when(code){"PDF_PROTECTED"->"PDF is password protected or encrypted; export an unlocked copy";"PDF_PERMISSION"->"Document access denied; select the file again or download it locally";"PDF_PROVIDER_MISSING"->"Document provider could not find the PDF; download a local copy and select it again";"PDF_RENDER_MEMORY"->"Not enough memory to render the first PDF page; try Smaller quality";"PDF_MEMORY"->"Not enough memory to inspect this PDF";"PDF_CORRUPT"->"Android could not open this PDF; try exporting a fresh copy";"PDF_RENDER_STORAGE"->"Could not write the first PDF preview; check available storage";"PDF_IO"->"Could not read or copy PDF; check free storage and provider access";else->if(e is PdfImportException)e.message else if(stage.startsWith("render")) "Android could not render the first PDF page" else "Android PDF inspection failed"}
                android.util.Log.w("LunaPdf","$stage $code ${e.javaClass.simpleName} bytes=${job.bytes} page=${job.page}/${job.pages} dimensions=${job.width}x${job.height}")
                runOnUiThread { if(pdfJob===job){pdfJob=null;if(job.cancelled)job.result.success(null)else job.result.error(code,message,job.diagnostics()+mapOf("stage" to stage,"type" to e.javaClass.simpleName))} }
            } finally { pdfHandler.removeCallbacks(watchdog);job.stream=null;temp?.delete();preview?.delete();pdfWorkerBusy.set(false) }
        }.start()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        registerUpdates(this, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "luna/clipboard").setMethodCallHandler { call, result ->
            if (call.method == "write") {
                try {
                    val text=call.argument<String>("text") ?: ""
                    val html=call.argument<String>("html") ?: ""
                    if(text.length>2097152 || html.length>2097152) result.success(false)
                    else {
                        val clipboard=getSystemService(Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
                        clipboard.setPrimaryClip(android.content.ClipData.newHtmlText("Notes",text,html))
                        result.success(true)
                    }
                } catch(e:Exception){result.error("CLIPBOARD",e.message,null)}
            } else if (call.method != "read") { result.notImplemented() } else {
                try {
                    val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
                    val clip = clipboard.primaryClip
                    val item = if (clip != null && clip.itemCount > 0) clip.getItemAt(0) else null
                    val html = item?.htmlText
                    val text = item?.text?.toString()
                    val tooLarge = (html?.length ?: 0) > 2097152 || (text?.length ?: 0) > 2097152
                    result.success(if (tooLarge) mapOf("tooLarge" to true) else mapOf("html" to html, "text" to text))
                } catch (e: Exception) { result.error("CLIPBOARD", e.message, null) }
            }
        }
        val inkChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "luna/native-ink")
        nativeInk = NativeInkBridge(this, inkChannel)
        inkChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "regions" -> result.success(nativeInk?.configure(call.arguments) ?: false)
                "raster" -> nativeInk?.raster(call.arguments,result) ?: result.error("RASTER","Native renderer unavailable",null)
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "luna/ink-diagnostics").setMethodCallHandler { call, result ->
            when (call.method) {
                "read" -> result.success(mapOf("nativeEvents" to nativeStylusEvents, "historicalSamples" to nativeHistoricalSamples, "jetpackStrokes" to (nativeInk?.committedStrokes ?: 0L), "jetpackSamples" to (nativeInk?.committedSamples ?: 0L), "predictedEvents" to (nativeInk?.predictedEvents ?: 0L), "frontBufferFrames" to (nativeInk?.frontBufferFrames ?: 0L), "inkError" to (nativeInk?.lastError ?: ""), "activePreviewTiles" to (nativeInk?.activePreviewTiles ?: 0), "peakPreviewTiles" to (nativeInk?.peakPreviewTiles ?: 0), "previewFallbacks" to (nativeInk?.previewFallbacks ?: 0L)))
                "reset" -> { nativeStylusEvents = 0L; nativeHistoricalSamples = 0L; nativeInk?.resetMetrics(); result.success(null) }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "luna/audio").setMethodCallHandler { call, result ->
            val id = call.argument<String>("id")
            if (id == null) { result.error("AUDIO", "Missing player ID", null); return@setMethodCallHandler }
            try {
                when (call.method) {
                    "metadata" -> {
                        val path = call.argument<String>("path") ?: error("Missing audio path")
                        val file = File(path).canonicalFile
                        val roots = listOfNotNull(cacheDir, externalCacheDir).map { it.canonicalPath + File.separator }
                        require(roots.any { file.path.startsWith(it) } && file.isFile) { "Audio metadata path not available" }
                        Thread {
                            val retriever = MediaMetadataRetriever()
                            try {
                                retriever.setDataSource(file.path)
                                val duration = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toIntOrNull() ?: 0
                                runOnUiThread { result.success(duration) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("AUDIO_METADATA", "Duration unavailable", null) }
                            } finally { try { retriever.release() } catch (_: Exception) {} }
                        }.start()
                    }
                    "prepare" -> {
                        releaseAudio(id)
                        val path = call.argument<String>("path") ?: error("Missing audio path")
                        val file = File(path).canonicalFile
                        require(file.parentFile == cacheDir.canonicalFile && file.name.startsWith("audio-")) { "Invalid audio path" }
                        val player = MediaPlayer()
                        audioPlayers[id] = player
                        player.setDataSource(file.path)
                        audioPending[id] = result
                        player.setOnPreparedListener { p -> if(audioPlayers[id] === p) audioPending.remove(id)?.success(p.duration) }
                        player.setOnErrorListener { failed, _, _ ->
                            if(audioPlayers[id] === failed) {
                                audioPending.remove(id)?.error("AUDIO", "Unsupported or damaged audio file", null)
                                audioPlayers.remove(id)?.release()
                            }
                            true
                        }
                        player.prepareAsync()
                    }
                    "release" -> { releaseAudio(id); result.success(null) }
                    else -> {
                        val player = audioPlayers[id] ?: error("Audio not prepared")
                        when (call.method) {
                            "play" -> { player.playbackParams = player.playbackParams.setSpeed((call.argument<Double>("speed") ?: 1.0).toFloat()); player.start(); result.success(null) }
                            "pause" -> { if (player.isPlaying) player.pause(); result.success(null) }
                            "seek" -> { player.seekTo((call.argument<Int>("position") ?: 0).coerceIn(0, player.duration)); result.success(null) }
                            "status" -> result.success(mapOf("duration" to player.duration, "position" to player.currentPosition, "playing" to player.isPlaying))
                            else -> result.notImplemented()
                        }
                    }
                }
            } catch (e: Exception) {
                if (call.method == "prepare") { audioPending.remove(id); audioPlayers.remove(id)?.release() }
                result.error("AUDIO", e.message ?: "Audio failed", null)
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "luna/pdf").setMethodCallHandler { call, result ->
            if (call.method == "cancelImport") { cancelPdfImport(call.argument<String>("token")); result.success(null); return@setMethodCallHandler }
            if (call.method == "importStatus") { result.success(pdfJob?.takeIf{it.token==call.argument<String>("token")}?.diagnostics()); return@setMethodCallHandler }
            if(call.method == "renderPage") {
                val path=call.argument<String>("path")
                val page=call.argument<Int>("page")
                val edge=call.argument<Int>("edge")
                if(path==null||page==null||edge==null){result.error("PDF_RENDER_REQUEST","Invalid page request",null);return@setMethodCallHandler}
                NativePdfCache.render(this,path,page,edge,result)
                return@setMethodCallHandler
            }
            if (call.method != "importPdf") { result.notImplemented(); return@setMethodCallHandler }
            if (pdfWorkerBusy.get()) { result.error("PDF_WORKER_BUSY", "A previous PDF operation is still stopping. Reopen Notes if it does not recover.", mapOf("stage" to "inspect")); return@setMethodCallHandler }
            if (pdfJob != null) { result.error("PDF_BUSY", "Another PDF import is running", null); return@setMethodCallHandler }
            val token=call.argument<String>("token") ?: run{result.error("PDF_REQUEST","Missing import token",null);return@setMethodCallHandler}
            nextPdfRequest=if(nextPdfRequest>=65530)8251 else nextPdfRequest+1
            val job=PdfJob(nextPdfRequest,token,result,PdfImportChecks.previewEdge(call.argument<Int>("previewEdge")?:1024))
            pdfJob=job
            try { startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply { addCategory(Intent.CATEGORY_OPENABLE); type = "*/*"; addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION) }, job.request) }
            catch (e: Exception) { pdfJob=null; result.error("PDF_PICKER", "Could not open Android document picker", mapOf("stage" to "picker","type" to e.javaClass.simpleName)) }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "luna/network").setMethodCallHandler { call, result ->
            if (call.method != "wifi") { result.notImplemented(); return@setMethodCallHandler }
            val manager = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            val capabilities = manager.getNetworkCapabilities(manager.activeNetwork)
            val wifi = capabilities?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true ||
                (capabilities?.hasTransport(NetworkCapabilities.TRANSPORT_VPN) == true && manager.allNetworks.any { manager.getNetworkCapabilities(it)?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true })
            result.success(wifi)
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "luna/icon").setMethodCallHandler { call, result ->
            if (call.method != "setIcon") { result.notImplemented(); return@setMethodCallHandler }
            val index = call.arguments as? Int
            if (index == null || index !in 0..9) { result.error("INVALID", "Invalid icon", null); return@setMethodCallHandler }
            try {
                val pm=packageManager
                fun component(i:Int)=ComponentName(packageName,"$packageName.Launcher$i")
                pm.setComponentEnabledSetting(component(index),PackageManager.COMPONENT_ENABLED_STATE_ENABLED,PackageManager.DONT_KILL_APP)
                for (i in 0..9) if (i!=index) pm.setComponentEnabledSetting(component(i),PackageManager.COMPONENT_ENABLED_STATE_DISABLED,PackageManager.DONT_KILL_APP)
                result.success(null)
            } catch (e:Exception) {result.error("ICON", e.message, null)}
        }
    }
}
''')

# Source is copied by the existing workflow as part of tool/.
for source in (Path(__file__).parent / "native").glob("*.kt"):
    kt.with_name(source.name).write_text(source.read_text())
