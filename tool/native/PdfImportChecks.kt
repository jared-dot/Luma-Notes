package com.luna.notes

import java.io.InputStream
import java.io.OutputStream
import kotlin.math.max
import kotlin.math.min

internal class PdfImportException(val code:String, message:String): Exception(message)
internal object PdfImportChecks {
    const val MAX_BYTES=64L*1024*1024
    const val MAX_PAGES=5000
    const val PREVIEW_TIMEOUT_MS=25000L
    const val DISPLAY_TIMEOUT_MS=30000L
    fun previewEdge(requested:Int):Int = requested.coerceIn(128,1536)
    fun copy(input:InputStream, output:OutputStream, cancelled:()->Boolean, limit:Long=MAX_BYTES, onProgress:(Long)->Unit={}):Long {
        val buffer=ByteArray(65536); var total=0L; var emptyReads=0
        while(true){
            if(cancelled())throw PdfImportException("CANCELLED","Import cancelled")
            val n=input.read(buffer)
            if(n<0)break
            if(n==0){if(++emptyReads>32)throw PdfImportException("PDF_READ","Document provider stopped returning data");continue}
            emptyReads=0
            if(cancelled())throw PdfImportException("CANCELLED","Import cancelled")
            total+=n
            onProgress(total)
            if(total>limit)throw PdfImportException("PDF_TOO_LARGE","PDF exceeds the 64 MiB import limit")
            output.write(buffer,0,n)
        }
        if(total==0L)throw PdfImportException("PDF_EMPTY","The selected file is empty")
        return total
    }
    fun validateHeader(input:InputStream){
        val prefix=ByteArray(1024);var size=0
        while(size<prefix.size){val n=input.read(prefix,size,prefix.size-size);if(n<=0)break;size+=n}
        if(!String(prefix,0,size,Charsets.ISO_8859_1).contains("%PDF-"))throw PdfImportException("PDF_HEADER","Selected document has no PDF header")
    }
    fun dimensions(width:Int,height:Int,edge:Int):Pair<Int,Int>{
        if(width<=0||height<=0)throw PdfImportException("PDF_DIMENSIONS","PDF page dimensions are invalid")
        val scale=min(4.0,edge.coerceIn(128,4096).toDouble()/max(width,height))
        return max(1,(width*scale).toInt()) to max(1,(height*scale).toInt())
    }
}
