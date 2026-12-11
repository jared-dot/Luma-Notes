import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

/// Canonical, process-independent digest. Never use Object.hash for disk keys.
Object? canonicalTileValue(Object? value) {
  if (value is Map) {
    final keys = value.keys.cast<String>().toList()..sort();
    return <String,Object?>{for (final key in keys) key: canonicalTileValue(value[key])};
  }
  if (value is List) return value.map(canonicalTileValue).toList(growable:false);
  return value;
}
String tileDigest(Object? value) => sha256.convert(utf8.encode(jsonEncode(canonicalTileValue(value)))).toString();

/// Derived, disposable files in the OS cache directory, never in Vault records,
/// backup, or WebDAV. One caller (the settled-tile scheduler) serializes I/O.
class LocalTileCache {
  LocalTileCache({Future<Directory> Function()? directory, this.maxBytes=192*1024*1024})
      : _directory=directory ?? _defaultDirectory;
  final Future<Directory> Function() _directory;
  final int maxBytes;
  static Future<Directory> _defaultDirectory() async => Directory('${(await getTemporaryDirectory()).path}/luna-render-tiles-v25');
  Directory? _root;
  final _files=<String,int>{};
  int bytes=0, hits=0, misses=0, writes=0;
  Future<Directory>? _opening;
  Future<Directory> _open() {
    if(_root!=null)return Future.value(_root!);
    return _opening??=_openRoot().whenComplete((){_opening=null;});
  }
  Future<Directory> _openRoot() async {
    final root=await _directory(); await root.create(recursive:true);
    final entries=<({File file,FileStat stat})>[];
    await for(final item in root.list(followLinks:false)) {
      if(item is! File) continue;
      final name=item.uri.pathSegments.last;
      if(name.endsWith('.pending')) { try { await item.delete(); } catch (_) {} continue; }
      if(!RegExp(r'^[a-f0-9]{64}\.png$').hasMatch(name))continue;
      final stat=await item.stat(); if(stat.type==FileSystemEntityType.file)entries.add((file:item,stat:stat));
    }
    entries.sort((a,b)=>a.stat.modified.compareTo(b.stat.modified));
    _files.clear();bytes=0;
    for(final entry in entries){_files[entry.file.uri.pathSegments.last]=entry.stat.size;bytes+=entry.stat.size;}
    await _trim(root);_root=root;return root;
  }
  Future<void> _remove(Directory root,String name) async {
    try{await File('${root.path}/$name').delete();}catch(_){}
    bytes-=_files.remove(name)??0;
  }
  Future<void> _trim(Directory root) async {
    while(bytes>maxBytes&&_files.isNotEmpty) { await _remove(root,_files.keys.first); }
  }
  Future<ui.Image?> read(String key,int width,int height,{bool Function()? canRead}) async {
    try{
      if(canRead?.call()==false)return null;
      final root=await _open(),name='$key.png';
      if(canRead?.call()==false)return null;
      final file=File('${root.path}/$name');
      if(!await file.exists()){bytes-=_files.remove(name)??0;misses++;return null;}
      final length=await file.length();
      if(length>8*1024*1024){await _remove(root,name);misses++;return null;}
      if(canRead?.call()==false)return null;
      final data=await file.readAsBytes();if(canRead?.call()==false)return null;
      final codec=await ui.instantiateImageCodec(data);
      try{
        final frame=await codec.getNextFrame();final image=frame.image;
        if(image.width!=width||image.height!=height){image.dispose();await _remove(root,name);misses++;return null;}
        final previous=_files.remove(name);bytes+=length-(previous??0);_files[name]=length;
        try{await file.setLastModified(DateTime.now());}catch(_){}
        hits++;return image;
      }finally{codec.dispose();}
    }catch(_){final root=_root;if(root!=null)await _remove(root,'$key.png');misses++;return null;}
  }
  Future<void> write(String key,ui.Image image,{bool Function()? canWrite}) async {
    File? pending;
    try{
      if(canWrite?.call()==false)return;
      final root=await _open(),name='$key.png';
      if(canWrite?.call()==false||_files.containsKey(name))return;
      final data=await image.toByteData(format:ui.ImageByteFormat.png);if(data==null||data.lengthInBytes>maxBytes||canWrite?.call()==false)return;
      pending=File('${root.path}/$name.pending');
      await pending.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes,data.lengthInBytes));
      if(canWrite?.call()==false)return;
      await pending.rename('${root.path}/$name');
      bytes-=_files.remove(name)??0;_files[name]=data.lengthInBytes;bytes+=data.lengthInBytes;writes++;
      await _trim(root);
    }catch(_){/* Cache loss is harmless. */}
    finally{if(pending!=null){try{if(await pending.exists())await pending.delete();}catch(_){}}}
  }
}
