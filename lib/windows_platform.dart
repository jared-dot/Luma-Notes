import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

/// The Windows runner supplies WM_POINTER pen history. Flutter still owns
/// hit testing, gesture routing, brush geometry, live ink and commit history.
class WindowsPlatform {
  static const _pen=MethodChannel('luna/windows-pen');
  static const _window=MethodChannel('luna/window');
  static final _active=<int,Offset>{};
  static final _kinds=<int,ui.PointerDeviceKind>{};
  static final _clock=Stopwatch()..start();
  static final _drops=StreamController<List<String>>.broadcast();
  static Stream<List<String>> get drops=>_drops.stream;
  static bool _installed=false;
  static int _downs=0,_moves=0,_ups=0,_cancels=0;
  static String get penReport=>'Windows pen bridge: $_downs down / $_moves move / $_ups up / $_cancels cancel\nLive ink: shared Flutter renderer (no separate Windows front buffer).';
  static void resetPenMetrics(){_downs=_moves=_ups=_cancels=0;}
  static void install(){
    if(!Platform.isWindows||_installed)return;
    _installed=true;
    _pen.setMethodCallHandler((call) async {
      if(call.method=='samples'&&call.arguments is List){
        final views=ui.PlatformDispatcher.instance.views;
        if(views.isEmpty)return;
        final view=views.first;
        for(final sample in call.arguments as List){
          if(sample is! Map)continue;
          final id=sample['id'],x=sample['x'],y=sample['y'];
          if(id is! int||x is! num||y is! num||!x.isFinite||!y.isFinite)continue;
          final pointer=0x10000000+id;
          final position=Offset(x.toDouble(),y.toDouble())/view.devicePixelRatio;
          final last=_active[pointer];
          final reportedKind=sample['inverted']==true?ui.PointerDeviceKind.invertedStylus:ui.PointerDeviceKind.stylus;
          final kind=sample['phase']=='down'?reportedKind:(_kinds[pointer]??reportedKind);
          final pressure=normalizedPenPressure(sample['pressure']);
          final tilt=finiteAngle(sample['tilt']);
          final orientation=finiteAngle(sample['orientation']);
          final stamp=_clock.elapsed;
          PointerEvent? event;
          switch(sample['phase']){
            case 'down':
              if(last!=null)GestureBinding.instance.handlePointerEvent(PointerCancelEvent(viewId:view.viewId,pointer:pointer,device:pointer,kind:_kinds[pointer]??kind,position:last,timeStamp:stamp));
              _active[pointer]=position;_kinds[pointer]=kind;
              event=PointerDownEvent(viewId:view.viewId,pointer:pointer,device:pointer,kind:kind,position:position,pressure:pressure,pressureMin:0,pressureMax:1,tilt:tilt,orientation:orientation,timeStamp:stamp,buttons:kPrimaryButton);
              break;
            case 'move':
              if(last==null)continue;
              _active[pointer]=position;
              event=PointerMoveEvent(viewId:view.viewId,pointer:pointer,device:pointer,kind:kind,position:position,delta:position-last,pressure:pressure,pressureMin:0,pressureMax:1,tilt:tilt,orientation:orientation,timeStamp:stamp,buttons:kPrimaryButton);
              break;
            case 'up':
              if(last==null)continue;
              _active.remove(pointer);_kinds.remove(pointer);
              event=PointerUpEvent(viewId:view.viewId,pointer:pointer,device:pointer,kind:kind,position:position,timeStamp:stamp);
              break;
            case 'cancel':
              if(last==null)continue;
              _active.remove(pointer);_kinds.remove(pointer);
              event=PointerCancelEvent(viewId:view.viewId,pointer:pointer,device:pointer,kind:kind,position:last,timeStamp:stamp);
              break;
          }
          if(event!=null){
            if(event is PointerDownEvent)_downs++;
            if(event is PointerMoveEvent)_moves++;
            if(event is PointerUpEvent)_ups++;
            if(event is PointerCancelEvent)_cancels++;
            GestureBinding.instance.handlePointerEvent(event);
          }
        }
      }
    });
    _window.setMethodCallHandler((call) async {
      if(call.method=='filesDropped'&&call.arguments is List){
        _drops.add((call.arguments as List).whereType<String>().where((s)=>s.isNotEmpty).toList(growable:false));
      }
    });
    HardwareKeyboard.instance.addHandler((event){
      if(event is KeyDownEvent&&event.logicalKey==LogicalKeyboardKey.f11){
        unawaited(_window.invokeMethod<void>('toggleFullscreen').catchError((Object e){debugPrint('Fullscreen: $e');}));return true;
      }
      return false;
    });
  }
  static Future<void> updateTitleBar(bool dark,int argb)async{if(!Platform.isWindows)return;try{await _window.invokeMethod<void>('appearance',{'dark':dark,'argb':argb});}catch(e){debugPrint('Title bar appearance: $e');}}
  static double normalizedPenPressure(Object? value)=>value is num&&value.isFinite?(value.toDouble()/1024).clamp(0.0,1.0).toDouble():.5;
  static double finiteAngle(Object? value)=>value is num&&value.isFinite?value.toDouble().clamp(-math.pi,math.pi).toDouble():0;
  static Future<Directory> vaultDirectory() async {
    if(!Platform.isWindows)return getApplicationDocumentsDirectory();
    final directory=Directory(p.join((await getApplicationSupportDirectory()).path,'Luna Notes'));
    await directory.create(recursive:true);
    return directory;
  }
}

enum NotesDropKind { image, audio, video, pdf, note, other }
NotesDropKind notesDropKind(String path) {
  final ext=p.extension(path).toLowerCase();
  if(const {'.png','.jpg','.jpeg','.webp','.bmp','.gif'}.contains(ext))return NotesDropKind.image;
  if(const {'.mp3','.wav','.m4a','.aac','.flac','.ogg','.wma'}.contains(ext))return NotesDropKind.audio;
  if(const {'.mp4','.mov','.avi','.mkv','.wmv','.webm'}.contains(ext))return NotesDropKind.video;
  if(ext=='.pdf')return NotesDropKind.pdf;
  if(ext=='.luna')return NotesDropKind.note;
  return NotesDropKind.other;
}

/// file_picker 8.x returns a destination on desktop; write bytes explicitly.
/// Android owns its SAF write and must not be written a second time.
Future<String?> saveNotesFile({required String fileName,required Uint8List bytes}) async {
  if(!Platform.isWindows)return FilePicker.platform.saveFile(fileName:fileName,bytes:bytes);
  final path=await FilePicker.platform.saveFile(fileName:fileName);
  if(path==null)return null;
  await File(path).writeAsBytes(bytes,flush:true);
  return path;
}
