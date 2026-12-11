import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/model.dart';
import 'package:notes/editor.dart';
import 'package:notes/native_pdf.dart';
void main(){
  final original=utf8.encode('%PDF sample payload');final id=sha256.convert(original).toString();final source=base64Encode(original);
  Json note(){final n=newNote(folder:'',handwritten:true);n['pdfSources']={id:source};n['pages']=List.generate(41,(i)=>{...newPage(),'pdfBackground':PdfSourceRef(id,i,1400).encoded});return n;}
  test('41 PDF pages reference one source attachment, not 41 page blobs',(){final n=note();validateRecord(n,n['id'] as String);expect(mediaSlots(n).length,1);expect(PdfSourceRef.parse(n['pages'][40]['pdfBackground'])!.page,40);expect(pdfSourceFor(n,n['pages'][0]['pdfBackground']),source);expect(PdfSourceRef.parse('@pdf:$id:-1:1400'),isNull);});
  test('page descriptors survive disk roundtrip and one blob is written',()async{final dir=Directory.systemTemp.createTempSync('native-pdf');try{final v=Vault(File('${dir.path}/vault.json'));final n=note();v.save(n);expect(v.blobDir.listSync().length,1);final reopened=Vault(v.file)..load();final r=reopened.records[n['id']]!;expect(r['pages'],n['pages']);expect(r['pdfSources'],n['pdfSources']);expect(mediaSlots(r).length,1);await Future<void>.delayed(Duration.zero);}finally{dir.deleteSync(recursive:true);}});
  test('removing last PDF page prunes source only in durable copy',(){final n=note();n['pages']=[newPage()];final snapshot=pruneInactiveAttachments(n,{});expect(snapshot['pdfSources'],isEmpty);expect(n['pdfSources'],isNotEmpty);});
  test('missing original source rejects incomplete document',(){final n=note();n.remove('pdfSources');expect(()=>validateRecord(n,n['id'] as String),throwsFormatException);});
}
