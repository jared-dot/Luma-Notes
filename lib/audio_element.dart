import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

String encodeAudioFile(String path)=>base64Encode(File(path).readAsBytesSync());
void writeAudioFile(List<String> args)=>File(args[0]).writeAsBytesSync(base64Decode(args[1]));

/// Native Android player, created only when a user requests playback.
class AudioElement extends StatefulWidget {
  const AudioElement({super.key,required this.data,required this.name,this.initialDuration=0});
  final String data,name;final int initialDuration;
  @override State<AudioElement> createState()=>_AudioElementState();
}
class _AudioElementState extends State<AudioElement> with WidgetsBindingObserver {
  static const channel=MethodChannel('luna/audio');
  final id='audio-${DateTime.now().microsecondsSinceEpoch}-${identityHashCode(Object())}';
  File? temp;Timer? ticker;bool ready=false,busy=false,playing=false,refreshing=false;int position=0,duration=0;double speed=1;String? error;
  @override void initState(){super.initState();duration=widget.initialDuration;WidgetsBinding.instance.addObserver(this);}
  Future<dynamic> call(String method,[Map<String,dynamic> args=const {}])=>channel.invokeMethod(method,{'id':id,...args});
  Future<void> prepare()async{if(ready)return;final dir=await getTemporaryDirectory();final suffix=RegExp(r'\.[A-Za-z0-9]{1,8}$').firstMatch(widget.name)?.group(0)??'.audio';final f=File('${dir.path}/$id${Platform.isWindows?suffix:'.audio'}');temp=f;await compute(writeAudioFile,[f.path,widget.data]);if(!mounted){if(await f.exists())await f.delete();return;}final result=await call('prepare',{'path':f.path});if(!mounted){await call('release');return;}duration=(result as num).toInt().clamp(0,2147483647).toInt();ready=true;}
  Future<void> toggle()async{if(busy)return;setState((){busy=true;error=null;});try{await prepare();if(!mounted)return;if(playing){await call('pause');}else{if(position>=duration&&duration>0)await call('seek',{'position':0});await call('play',{'speed':speed});}await refresh();}catch(_){if(mounted)setState(()=>error='Unable to play this audio file.');}finally{if(mounted)setState(()=>busy=false);}}
  Future<void> refresh()async{if(!ready||!mounted||refreshing)return;refreshing=true;try{final result=await call('status') as Map;if(!mounted)return;setState((){position=(result['position'] as num).toInt();duration=(result['duration'] as num).toInt();playing=result['playing']==true;});if(playing){ticker??=Timer.periodic(const Duration(milliseconds:250),(_)=>unawaited(refresh()));}else{ticker?.cancel();ticker=null;}}catch(_){ticker?.cancel();ticker=null;if(mounted)setState(()=>playing=false);}finally{refreshing=false;}}
  Future<void> seek(double v)async{try{await call('seek',{'position':v.round()});await refresh();}catch(_){}}
  Future<void> changeSpeed()async{final options=[.5,1.0,1.25,1.5,2.0];setState(()=>speed=options[(options.indexOf(speed)+1)%options.length]);if(playing){try{await call('play',{'speed':speed});}catch(_){}}}
  String stamp(int ms){final seconds=ms~/1000;return '${seconds~/60}:${(seconds%60).toString().padLeft(2,'0')}';}
  @override void didChangeAppLifecycleState(AppLifecycleState state){if(state==AppLifecycleState.paused&&playing){unawaited(call('pause').then((_)=>refresh()).catchError((Object _){}));}}
  @override void dispose(){WidgetsBinding.instance.removeObserver(this);ticker?.cancel();final f=temp;unawaited(()async{try{await call('release');}catch(_){}finally{try{if(f!=null&&await f.exists())await f.delete();}catch(_){}}}());super.dispose();}
  @override Widget build(BuildContext context){final scheme=Theme.of(context).colorScheme;return Material(color:scheme.surfaceContainerHigh,borderRadius:BorderRadius.circular(10),child:LayoutBuilder(builder:(context,b)=>Padding(padding:const EdgeInsets.symmetric(horizontal:6,vertical:4),child:Row(children:[IconButton.filled(onPressed:busy?null:toggle,icon:Icon(playing?Icons.pause:Icons.play_arrow),style:IconButton.styleFrom(backgroundColor:scheme.primary,foregroundColor:scheme.onPrimary)),Expanded(child:Column(mainAxisAlignment:MainAxisAlignment.center,mainAxisSize:MainAxisSize.min,children:[Text(widget.name,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.w600,fontSize:12)),if(error!=null)Text(error!,maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(color:scheme.error,fontSize:10))else if(b.maxHeight>=75)...[SizedBox(height:26,child:Slider(value:position.clamp(0,duration).toDouble(),max:duration>0?duration.toDouble():1,onChanged:ready?(v)=>setState(()=>position=v.round()):null,onChangeEnd:ready?seek:null)),Row(children:[Text(stamp(position),style:const TextStyle(fontSize:10)),const Spacer(),Text(duration>0?stamp(duration):'—:—',style:const TextStyle(fontSize:10)),if(b.maxWidth>190)...[const SizedBox(width:6),InkWell(onTap:changeSpeed,child:Text('${speed}×',style:TextStyle(fontSize:10,color:scheme.primary)))]]),]else Text(stamp(position),style:const TextStyle(fontSize:10))]))]))));}
}
