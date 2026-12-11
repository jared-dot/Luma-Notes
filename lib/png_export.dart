import 'dart:typed_data';
import 'package:archive/archive.dart';

String pngExportTitle(String title) {
  final safe=title.trim().replaceAll(RegExp(r'[^a-zA-Z0-9 _-]'),'_').trim();
  return safe.isEmpty?'Notes':safe.length>100?safe.substring(0,100):safe;
}
String pngExportPageName(String title,int page,int count)=>
    '${pngExportTitle(title)}-page-${page.toString().padLeft(count.toString().length<3?3:count.toString().length,'0')}.png';

/// Preserve the original 1.5x export scale, never silently downscale Long pages.
/// Fail before allocating an oversized GPU image.
double pngExportRatio(double width,double height){
  const ratio=1.5;
  if(!width.isFinite||!height.isFinite||width<=0||height<=0||width*ratio>16384||height*ratio>16384||width*height*ratio*ratio>32*1024*1024){
    throw const FormatException('Page exceeds the full-resolution PNG render budget. Shorten the Long page or export PDF.');
  }
  return ratio;
}
Uint8List encodePngPages(Map<String,Uint8List> files){
  final archive=Archive();
  for(final e in files.entries){archive.addFile(ArchiveFile(e.key,e.value.length,e.value));}
  return Uint8List.fromList(ZipEncoder().encode(archive));
}
