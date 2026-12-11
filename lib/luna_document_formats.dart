// Luna Notes v1.0.6: lossless native package and editable Word export.
// DOCX is a structured interchange format; native strokes, page geometry,
// effects and spatial wrapping require .luna for lossless round trips.
import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'model.dart';

class LunaNativePackage {
  static const format='com.luna.notes.document';
  static Uint8List encode(Json record){
    final zip=Archive();
    final payload=jsonEncode({'format':format,'version':1,'record':record});
    zip.addFile(ArchiveFile.string('manifest.json',payload));
    return Uint8List.fromList(ZipEncoder().encode(zip));
  }
  static Json decode(Uint8List bytes){
    final files=ZipDecoder().decodeBytes(bytes,verify:true);
    if(files.length>8)throw const FormatException('Unexpected native document contents');
    final manifest=files.findFile('manifest.json');
    if(manifest==null||manifest.size>100*1024*1024)throw const FormatException('Invalid .luna document');
    final data=jsonDecode(utf8.decode(manifest.content as List<int>)) as Map;
    if(data['format']!=format||data['version']!=1||data['record'] is! Map)throw const FormatException('Unsupported Luna document version');
    return Map<String,dynamic>.from(data['record'] as Map);
  }
  static Json decodeRecovery(Uint8List bytes){
    if(bytes.length>100*1024*1024)throw const FormatException('Recovery file exceeds 100 MiB');
    final Json r;
    if(bytes.length>=2&&bytes[0]==0x50&&bytes[1]==0x4b){r=decode(bytes);}
    else {final value=jsonDecode(utf8.decode(bytes));if(value is! Map<String,dynamic>)throw const FormatException('Expected a Luna package or Nextcloud note JSON');r=value;}
    final id=r['id'];
    if(id is! String||r['deleted']==true||!['note','board'].contains(r['kind']))throw const FormatException('Expected an active note or board');
    validateRecord(r,id);
    return r;
  }
  static void restoreOriginal(Vault vault,Json record){
    final id=record['id'];
    if(id is! String||vault.records.containsKey(id)||vault.unreadableRecords.containsKey(id))throw const FormatException('Original already exists on this device; review the existing copy instead');
    validateRecord(record,id);
    if(record['deleted']==true||!['note','board'].contains(record['kind']))throw const FormatException('Expected an active note or board');
    for(final slot in mediaSlots(record)){if(slot.key[slot.value] is Map)throw const FormatException('Recovery attachments must be downloaded first');}
    vault.save(record);
  }
  static void importAsCopy(Vault vault,Uint8List bytes){
    importRecordAsCopy(vault,decodeRecovery(bytes));
  }
  static void importRecordAsCopy(Vault vault,Json record){
    final r=copyJson(record);
    for(final slot in mediaSlots(r)){if(slot.key[slot.value] is Map)throw const FormatException('Recovery attachments must be downloaded first');}
    if(r['kind']!='note'&&r['kind']!='board')throw const FormatException('Only native notes and boards can be imported');
    final old=r['id'];r['id']=newId();r['title']='${r['title']??'Imported note'}';
    r.remove('parentBoard');r['folder']='';r['trash']=false;r['deleted']=false;r.remove('rev');r.remove('modified');
    if(old==r['id'])throw const FormatException('Invalid document identity');
    vault.save(r);
  }
}
class LunaWordExport {
  static String escape(String s)=>s.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;').replaceAll("'",'&apos;');
  static String paragraph(String text,{bool bold=false}){if(text.isEmpty)return '<w:p/>';return '<w:p><w:r>${bold?'<w:rPr><w:b/></w:rPr>':''}<w:t xml:space="preserve">${escape(text)}</w:t></w:r></w:p>';}
  static String image(String id,int cx,int cy)=>'<w:p><w:r><w:drawing><wp:inline xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"><wp:extent cx="$cx" cy="$cy"/><wp:docPr id="1" name="Embedded image"/><a:graphic xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture"><pic:pic xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"><pic:nvPicPr><pic:cNvPr id="0" name="Picture"/><pic:cNvPicPr/></pic:nvPicPr><pic:blipFill><a:blip xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" r:embed="$id"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill><pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>';
  static String table(List<dynamic> rows){final sb=StringBuffer('<w:tbl><w:tblPr><w:tblBorders><w:bottom w:val="single"/><w:top w:val="single"/></w:tblBorders></w:tblPr>');for(final r in rows){if(r is! List)continue;sb.write('<w:tr>');for(final val in r){sb.write('<w:tc>${paragraph('$val')}</w:tc>');}sb.write('</w:tr>');}return '${sb.toString()}</w:tbl>';}
  static Uint8List encode(Json note){final archive=Archive(),body=StringBuffer();final relationships=StringBuffer();final defaultTypes=StringBuffer();var rid=1;
    final pages=note['pages'] as List? ?? [];
    body.write(paragraph('${note['title']??'Untitled note'}',bold:true));
    for(final (index,page) in pages.indexed){if(page is! Map)continue;if(index>0)body.write('<w:p><w:r><w:br w:type="page"/></w:r></w:p>');
      final delta=page['delta'] as List? ?? [];final paragraphText=StringBuffer();
      for(final op in delta){if(op is! Map)continue;final ins=op['insert'];if(ins is String){paragraphText.write(ins);}}
      final segments=paragraphText.toString().split('\n');for(final line in segments){body.write(paragraph(line));}
      for(final item in (page['tables'] as List? ?? [])){if(item is! Map)continue;final rows=item['rows'];if(rows is List){if(item['textBox']==true){for(final row in rows){if(row is List)body.write(paragraph(row.join(' ')));}}else{body.write(table(rows));}}}
      for(final item in (page['images'] as List? ?? [])){if(item is! Map||item['data'] is! String)continue;try{final bytes=base64Decode(item['data'] as String);if(bytes.length>15*1024*1024)continue;final jpeg=bytes.length>3&&bytes[0]==0xff&&bytes[1]==0xd8;final png=bytes.length>8&&bytes[0]==0x89&&bytes[1]==0x50;if(!jpeg&&!png)continue;final ext=jpeg?'jpeg':'png',filename='image$rid.$ext';archive.addFile(ArchiveFile('word/media/$filename',bytes.length,bytes));final id='rId$rid';relationships.write('<Relationship Id="$id" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/$filename"/>');defaultTypes.write('<Default Extension="$ext" ContentType="image/${jpeg?'jpeg':'png'}"/>');rid++;body.write(image(id,2800000,1900000));}catch(_){}}
    }
    archive.addFile(ArchiveFile.string('[Content_Types].xml','<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/>$defaultTypes<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>'));
    archive.addFile(ArchiveFile.string('_rels/.rels','<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>'));
    archive.addFile(ArchiveFile.string('word/_rels/document.xml.rels','<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">$relationships</Relationships>'));
    archive.addFile(ArchiveFile.string('word/document.xml','<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><w:body>$body<w:sectPr><w:pgSz w:w="12240" w:h="15840"/></w:sectPr></w:body></w:document>'));
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }
}
