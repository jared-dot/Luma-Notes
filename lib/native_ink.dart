import 'dart:async';
import 'dart:io' show Platform;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'model.dart' show jsonValuesEqual;

/// Native samples arrive in the unscaled local coordinate system of the page
/// or board canvas. Only observed positions are persisted (never predictions).
List<List<double>> nativeInkPoints(List<double> samples, {required double pageWidth}) {
  if (!pageWidth.isFinite || pageWidth <= 0) return [];
  final result = <List<double>>[];
  for (var i = 0; i + 2 < samples.length; i += 3) {
    final x = samples[i], y = samples[i + 1], p = samples[i + 2];
    if (!x.isFinite || !y.isFinite || !p.isFinite) continue;
    result.add([x / pageWidth, y, p.clamp(.08, 1.0).toDouble()]);
  }
  return result;
}

typedef NativeStrokeCommit = void Function(List<double> points,{required bool heldAtEnd});

/// Marks a floating Flutter control surface that must receive S Pen events
/// rather than being claimed by Android's native wet-ink interceptor.
/// The rectangle tracks the *actual* laid out control, including any
/// expanded pen settings/color popup, and does not paint or change its UI.
class NativeInkUiShield extends StatefulWidget {
  const NativeInkUiShield({super.key, required this.child});
  final Widget child;
  @override State<NativeInkUiShield> createState() => _NativeInkUiShieldState();
}
class _NativeInkUiShieldState extends State<NativeInkUiShield> {
  final GlobalKey regionKey = GlobalKey();
  @override void initState() { super.initState(); _NativeInkUiShields.keys.add(regionKey); }
  @override void dispose() { _NativeInkUiShields.keys.remove(regionKey); super.dispose(); }
  @override Widget build(BuildContext context) => KeyedSubtree(key: regionKey, child: widget.child);
}
class _NativeInkUiShields {
  static final keys = <GlobalKey>{};
  static Iterable<Rect> get globalRects sync* {
    for (final key in keys) {
      final render = key.currentContext?.findRenderObject();
      if (render is! RenderBox || !render.attached || !render.hasSize || render.size.isEmpty) continue;
      final topLeft = render.localToGlobal(Offset.zero);
      final bottomRight = render.localToGlobal(render.size.bottomRight(Offset.zero));
      if (topLeft.dx.isFinite && topLeft.dy.isFinite && bottomRight.dx.isFinite && bottomRight.dy.isFinite) {
        yield Rect.fromPoints(topLeft, bottomRight).inflate(3);
      }
    }
  }
}


/// Registers a canvas, without embedding a platform view per document page.
/// Android owns the single transparent wet-ink surface over the Flutter view.
class NativeInkRegion extends StatefulWidget {
  const NativeInkRegion({super.key, required this.enabled, required this.width,
    required this.color, required this.pressure, required this.onBegin,
    required this.onCommit, required this.onCancel, required this.child,
    this.clipKey, this.exclusions = const [], this.style = const {}});
  final bool enabled, pressure;
  final double width;
  final int color;
  final VoidCallback onBegin, onCancel;
  final NativeStrokeCommit onCommit;
  final Widget child;
  final GlobalKey? clipKey;
  final List<Rect> exclusions;
  final Map<String,dynamic> style;
  @override State<NativeInkRegion> createState() => _NativeInkRegionState();
}
class _NativeInkRegionState extends State<NativeInkRegion> {
  late final String id = 'ink-region-${++_NativeInkRegistry.nextId}';
  ModalRoute<dynamic>? route;
  @override void initState() {
    super.initState();
    if (Platform.isAndroid) _NativeInkRegistry.instance.add(this);
  }
  @override void didChangeDependencies() { super.didChangeDependencies(); route = ModalRoute.of(context); }
  @override void dispose() {
    if (Platform.isAndroid) _NativeInkRegistry.instance.remove(this);
    super.dispose();
  }
  @override Widget build(BuildContext context) => widget.child;
  Rect? bounds(RenderObject? object) {
    if (object is! RenderBox || !object.attached || !object.hasSize || object.size.isEmpty) return null;
    final a = object.localToGlobal(Offset.zero), b = object.localToGlobal(Offset(object.size.width, object.size.height));
    if (!a.dx.isFinite || !a.dy.isFinite || !b.dx.isFinite || !b.dy.isFinite) return null;
    return Rect.fromPoints(a, b);
  }
  List<double> encode(Rect r) => [r.left,r.top,r.right,r.bottom];
  Map<String, dynamic>? config() {
    if (!mounted || route?.isCurrent != true ||
        (route?.animation != null && route!.animation!.status != AnimationStatus.completed)) return null;
    final box = context.findRenderObject();
    final r = bounds(box);
    if (r == null || box is! RenderBox) return null;
    final screen = View.of(context);
    final clip = r.intersect(Offset.zero & (screen.physicalSize / screen.devicePixelRatio));
    final viewport = widget.clipKey == null ? clip : bounds(widget.clipKey!.currentContext?.findRenderObject());
    if (viewport == null) return null;
    final visible = clip.intersect(viewport);
    if (visible.isEmpty) return null;
    final scale = r.width / box.size.width;
    if (!scale.isFinite || scale <= 0) return null;
    return {'id':id,'enabled':widget.enabled&&widget.style['highlight']!=true, 'rect':encode(r), 'clip':encode(visible), 'dpr':screen.devicePixelRatio,
      'scale':scale,'width':widget.width,'color':widget.color,'pressure':widget.pressure,
      'style':widget.style.isEmpty?{'color':widget.color,'width':widget.width,'pressureWidth':widget.pressure}:widget.style,
      'exclude':[for (final e in widget.exclusions) encode(Rect.fromPoints(box.localToGlobal(e.topLeft),box.localToGlobal(e.bottomRight))), for (final e in _NativeInkUiShields.globalRects) encode(e)]};
  }
}
enum _NativeHandoffPhase { capturing, awaitingRaster, cancelled, acknowledged }
class _NativeInkTransaction {
  _NativeInkTransaction(this.owner, this.commit, this.cancel);
  final _NativeInkRegionState owner;
  final NativeStrokeCommit commit;
  final VoidCallback cancel;
  _NativeHandoffPhase phase=_NativeHandoffPhase.capturing;
}

/// FrameTiming reports completed raster work, not a SurfaceFlinger present
/// fence. Wait for a frame produced after the document commit rather than
/// treating endOfFrame (UI work only) as the dry-ink acknowledgment.
Future<bool> _awaitCommittedRaster(VoidCallback commit) async {
  final binding=SchedulerBinding.instance;
  final done=Completer<bool>();
  int? target;
  void timings(List<ui.FrameTiming> frames) {
    final expected=target;
    if(expected==null||done.isCompleted)return;
    if(frames.any((f)=>f.timestampInMicroseconds(ui.FramePhase.vsyncStart)>=expected))done.complete(true);
  }
  binding.addTimingsCallback(timings);
  try {
    commit();
    binding.addPostFrameCallback((_){target=binding.currentSystemFrameTimeStamp.inMicroseconds;});
    binding.ensureVisualUpdate();
    return await done.future.timeout(const Duration(seconds:2),onTimeout:()=>false);
  } finally { binding.removeTimingsCallback(timings); }
}
class _NativeInkRegistry with WidgetsBindingObserver {
  _NativeInkRegistry() {
    WidgetsBinding.instance.addObserver(this);
    channel.setMethodCallHandler(receive);
    // This does not request additional frames. Regions are recomputed only
    // when Flutter actually lays out or paints a frame (including scrolling).
    SchedulerBinding.instance.addPersistentFrameCallback((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) => publish());
    });
  }
  static final instance = _NativeInkRegistry();
  static int nextId = 0;
  static const channel = MethodChannel('luna/native-ink');
  final regions = <String,_NativeInkRegionState>{};
  final transactions = <int,_NativeInkTransaction>{};
  List<Map<String,dynamic>>? last;
  bool foreground = true, unavailable = false;
  DateTime retryAt=DateTime.fromMillisecondsSinceEpoch(0);
  bool sending=false;
  List<Map<String,dynamic>>? queuedRegions;
  void add(_NativeInkRegionState state) { regions[state.id] = state; }
  void remove(_NativeInkRegionState state) {
    regions.remove(state.id);
    for (final key in transactions.keys.where((k)=>identical(transactions[k]?.owner,state)).toList()) {
      final removed=transactions.remove(key);
      if(removed!=null)removed.phase=_NativeHandoffPhase.cancelled;
    }
    WidgetsBinding.instance.addPostFrameCallback((_)=>publish());
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    last = null;
    if (!foreground) { unawaited(send(const [])); }
    else { WidgetsBinding.instance.addPostFrameCallback((_)=>publish()); SchedulerBinding.instance.ensureVisualUpdate(); }
  }
  void publish() {
    if (unavailable || DateTime.now().isBefore(retryAt) || (regions.isEmpty && last?.isEmpty == true)) return;
    final values = <Map<String,dynamic>>[];
    if (foreground) {
      for (final r in regions.values) {
        final c = r.config(); if (c != null) values.add(c);
      }
    }
    if (jsonValuesEqual(values,last)) return;
    last = values;
    unawaited(send(values));
  }
  Future<void> send(List<Map<String,dynamic>> values) async {
    if(!foreground)values=const [];
    if(sending){queuedRegions=values;return;}
    sending=true;
    try {
      final ok = await channel.invokeMethod<bool>('regions', values);
      if (ok != true) {last=null;retryAt=DateTime.now().add(const Duration(seconds:2));}
    } on MissingPluginException {unavailable=true;} catch (_) {last=null;retryAt=DateTime.now().add(const Duration(seconds:2));} finally {sending=false;final next=queuedRegions;queuedRegions=null;if(next!=null&&!unavailable){unawaited(send(next));}}
  }
  Future<dynamic> receive(MethodCall call) async {
    final args = call.arguments as Map?;
    if (args == null || args['token'] is! int) return false;
    final token = args['token'] as int;
    if (call.method == 'begin') {
      final owner = regions[args['id']];
      if (owner == null || !owner.mounted || !owner.widget.enabled || transactions.containsKey(token)) return false;
      transactions[token] = _NativeInkTransaction(owner,owner.widget.onCommit,owner.widget.onCancel);
      owner.widget.onBegin(); return true;
    }
    final transaction = transactions[token];
    if (transaction == null || !transaction.owner.mounted) return call.method=='awaitRaster'?null:false;
    if (call.method == 'awaitRaster') {
      if(transaction.phase!=_NativeHandoffPhase.awaitingRaster)return null;
      final rastered=await _awaitCommittedRaster((){});
      if(transaction.phase==_NativeHandoffPhase.cancelled||!transaction.owner.mounted)return null;
      if(rastered){transaction.phase=_NativeHandoffPhase.acknowledged;transactions.remove(token);}
      return rastered;
    }
    if (call.method == 'cancel') {
      transactions.remove(token);
      final wasCapturing=transaction.phase==_NativeHandoffPhase.capturing;
      transaction.phase=_NativeHandoffPhase.cancelled;
      if(wasCapturing)transaction.cancel();
      return true;
    }
    if (call.method == 'commit') {
      if(transaction.phase!=_NativeHandoffPhase.capturing)return false;
      transaction.phase=_NativeHandoffPhase.awaitingRaster;
      try {
        final raw = args['samples'];
        final samples = raw is Float64List ? raw : (raw as List).map((v)=>(v as num).toDouble()).toList();
        final rastered=await _awaitCommittedRaster(()=>transaction.commit(samples,heldAtEnd:args['heldAtEnd']==true));
        if(transaction.phase==_NativeHandoffPhase.cancelled)return false;
        if(rastered)transaction.phase=_NativeHandoffPhase.acknowledged;
        return rastered;
      } catch (_) { transaction.phase=_NativeHandoffPhase.cancelled; transaction.cancel(); rethrow; }
      finally { if(transaction.phase!=_NativeHandoffPhase.awaitingRaster)transactions.remove(token); }
    }
    return false;
  }
}

/// Android worker rasterizes one bounded batch. Callers own the returned image.
Future<ui.Image?> nativeRasterInk({required List<dynamic> strokes,required int pixelWidth,required int pixelHeight,required double density,required double pageWidth,required double left,required double top,required bool dark}) async{
  if(!Platform.isAndroid)return null;
  try{final png=await const MethodChannel('luna/native-ink').invokeMethod<Uint8List>('raster',{'pixelWidth':pixelWidth,'pixelHeight':pixelHeight,'density':density,'pageWidth':pageWidth,'left':left,'top':top,'dark':dark,'strokes':strokes});if(png==null)return null;final codec=await ui.instantiateImageCodec(png);try{return (await codec.getNextFrame()).image;}finally{codec.dispose();}}catch(_){return null;}
}
