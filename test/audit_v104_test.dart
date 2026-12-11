import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:notes/model.dart';
import 'package:notes/sync.dart';
import 'package:notes/native_pdf.dart';

http.Response tagResponse(http.Request r) => http.Response(
  '<d:multistatus xmlns:d="DAV:"><d:response><d:href>${r.url.path}</d:href><d:propstat><d:prop><d:getetag>"confirmed"</d:getetag></d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response></d:multistatus>',207);

void main(){
  test('upload confirms wire manifest without downloading PDF bytes again',()async{
    final n=newNote(folder:'',handwritten:true);
    final bytes=utf8.encode('%PDF sample');final hash=sha256.convert(bytes).toString();
    n['pdfSources']={hash:base64Encode(bytes)};
    n['pages'][0]['pdfBackground']=PdfSourceRef(hash,0,1400).encoded;
    Map<String,dynamic>? wire;int uploads=0;int blobReads=0;
    final dav=Dav(CloudConfig('https://example.test','u','p'),client:MockClient((r)async{
      if(r.method=='MKCOL')return http.Response('',201);
      if(r.url.path.endsWith('.bin')){
        if(r.method=='GET'){blobReads++;return http.Response.bytes(bytes,200);}
        expect(r.method,'PUT');expect(r.bodyBytes,bytes);uploads++;return http.Response('',201);
      }
      if(r.method=='PUT'){wire=jsonDecode(r.body) as Map<String,dynamic>;return http.Response('',201);}
      if(r.method=='PROPFIND')return tagResponse(r);
      expect(r.method,'GET');
      // Server may reorder object fields without changing the content.
      return http.Response(jsonEncode(Map.fromEntries(wire!.entries.toList().reversed)),200);
    }));
    try{expect(await dav.put(n,null),isTrue);expect(uploads,1);expect(blobReads,0);expect(wire!['pdfSources'][hash],{'blob':hash});expect((await dav.get(n['id'] as String))!.data,n);expect(blobReads,1);}finally{dav.close();}
  });
  test('malformed PDF descriptor is not mistaken for an embedded raster',(){
    final n=newNote(folder:'',handwritten:true);
    n['pages'][0]['pdfBackground']='@pdf:invalid:0:1400';
    expect(()=>validateRecord(n,n['id'] as String),throwsFormatException);
  });
  test('PDF source extraction validates checksum and leaves no staging file',()async{
    final dir=Directory.systemTemp.createTempSync('notes-pdf-audit');
    try{final bytes=utf8.encode('%PDF audit');final hash=sha256.convert(bytes).toString();final path='${dir.path}/$hash.pdf';
      writePdfSource([path,base64Encode(bytes),hash]);expect(File(path).readAsBytesSync(),bytes);expect(dir.listSync(),hasLength(1));
      expect(()=>writePdfSource([path,base64Encode([1,2,3]),hash]),throwsFormatException);expect(File(path).readAsBytesSync(),bytes);
    }finally{dir.deleteSync(recursive:true);}
  });
  test('internal attachment upload hints do not invalidate library sorting',(){
    final dir=Directory.systemTemp.createTempSync('notes-hint-audit');
    final v=Vault(File('${dir.path}/vault.json'));
    try{final epoch=v.libraryEpoch;v.setInternalPreference('uploaded-example',true);expect(v.libraryEpoch,epoch);expect(v.preferences['uploaded-example'],true);expect(v.file.existsSync(),false);}finally{v.dispose();dir.deleteSync(recursive:true);}
  });
}
