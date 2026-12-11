package com.luna.notes
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.InputStream
fun main(){
    fun fails(code:String,action:()->Unit){try{action();error("Expected $code")}catch(e:PdfImportException){check(e.code==code){"Expected $code, got ${e.code}"}}}
    val pdf="%PDF-1.7\nexample".toByteArray()
    val out=ByteArrayOutputStream();check(PdfImportChecks.copy(ByteArrayInputStream(pdf),out,{false})==pdf.size.toLong());check(out.toByteArray().contentEquals(pdf))
    PdfImportChecks.validateHeader(ByteArrayInputStream(pdf));PdfImportChecks.validateHeader(ByteArrayInputStream(" \n%PDF-1.4".toByteArray()))
    fails("PDF_HEADER"){PdfImportChecks.validateHeader(ByteArrayInputStream("not a pdf".toByteArray()))}
    fails("PDF_EMPTY"){PdfImportChecks.copy(ByteArrayInputStream(byteArrayOf()),ByteArrayOutputStream(),{false})}
    fails("PDF_TOO_LARGE"){PdfImportChecks.copy(ByteArrayInputStream(pdf),ByteArrayOutputStream(),{false},4)}
    fails("CANCELLED"){PdfImportChecks.copy(ByteArrayInputStream(pdf),ByteArrayOutputStream(),{true})}
    var reads=0;val interrupted=object:InputStream(){override fun read():Int=-1;override fun read(b:ByteArray,off:Int,len:Int):Int{reads++;b[off]=1;return 1}}
    fails("CANCELLED"){PdfImportChecks.copy(interrupted,ByteArrayOutputStream(),{reads>0})}
    val stalled=object:InputStream(){override fun read():Int=0;override fun read(b:ByteArray,off:Int,len:Int):Int=0}
    fails("PDF_READ"){PdfImportChecks.copy(stalled,ByteArrayOutputStream(),{false})}
    fails("PDF_DIMENSIONS"){PdfImportChecks.dimensions(0,100,1400)}
    check(PdfImportChecks.dimensions(600,800,1400)==(1050 to 1400))
    check(PdfImportChecks.dimensions(800,600,1400)==(1400 to 1050))
    check(PdfImportChecks.dimensions(Int.MAX_VALUE,1,4096)==(4096 to 1))
    check(PdfImportChecks.dimensions(1,1,4096)==(4 to 4))
    var progress=0L
    val large=ByteArray(150000){1}
    check(PdfImportChecks.copy(ByteArrayInputStream(large),ByteArrayOutputStream(),{false},onProgress={progress=it})==large.size.toLong())
    check(progress==large.size.toLong())
    check(PdfImportChecks.previewEdge(4096)==1536)
    check(PdfImportChecks.previewEdge(1024)==1024)
    check(PdfImportChecks.previewEdge(0)==128)
    check(PdfImportChecks.PREVIEW_TIMEOUT_MS==25000L)
    check(PdfImportChecks.DISPLAY_TIMEOUT_MS==30000L)
    println("PDF stream, cancellation, header, dimensions, progress and display limits: 22 checks passed")
}
