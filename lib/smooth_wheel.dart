import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'luna_glass.dart';

/// Flutter 3.38.5 Windows maps a full WM_MOUSEWHEEL notch to the system's
/// scroll-lines multiplier in physical pixels. Query it once at startup and
/// on resume; obtain the current view DPR for each event. If settings are
/// unavailable or ambiguous, preserve direct input rather than guessing.
class LunaWheelInput {
  static double? physicalNotch;
  static Future<void> refresh()async{
    if(!Platform.isWindows)return;
    try{final n=await const MethodChannel('luna/graphics').invokeMethod<num>('wheelNotch');physicalNotch=n!=null&&n.isFinite&&n>0?n.toDouble():null;}
    catch(_){physicalNotch=null;}
  }
}
bool discreteWheel(PointerScrollEvent event,{double? physicalNotch,double? devicePixelRatio}){
  if(event.kind!=PointerDeviceKind.mouse||event.buttons!=0||!event.scrollDelta.dx.isFinite||!event.scrollDelta.dy.isFinite||
      (event.scrollDelta.dx!=0&&event.scrollDelta.dy!=0))return false;
  final notch=physicalNotch??LunaWheelInput.physicalNotch;
  if(notch==null||!notch.isFinite||notch<=0)return false;
  var ratio=devicePixelRatio;
  if(ratio==null){for(final view in ui.PlatformDispatcher.instance.views){if(view.viewId==event.viewId){ratio=view.devicePixelRatio;break;}}}
  if(ratio==null||!ratio.isFinite||ratio<=0)return false;
  final turns=event.scrollDelta.distance*ratio/notch;
  // Whole-notch multiples only. Fractional high-resolution signals and
  // trackpad pan/zoom are direct; coalesced legacy signals remain ambiguous.
  return turns>=.96&&turns<=64&&(turns-turns.round()).abs()<=.04;
}

bool wheelMotionAllowed(BuildContext context) =>
    Platform.isWindows && !MediaQuery.of(context).disableAnimations &&
    !GlassSettings.of(context).reduceMotion;

/// A bounded, critically damped target. Actual elapsed frame time is used,
/// not a 60-Hz tick. Reverse immediately; never retain old-direction backlog.
class WheelAxisTarget {
  WheelAxisTarget(double initial):target=initial;
  double target,velocity=0;
  void add(double current,double delta,double min,double max,double lead){
    if(!delta.isFinite||delta==0)return;
    if((target-current)*delta<0){target=current;velocity=0;}
    target=(target+delta).clamp(current-lead,current+lead).toDouble().clamp(min,max).toDouble();
  }
  double advance(double current,double seconds,double min,double max){
    target=target.clamp(min,max).toDouble();
    if(seconds<=0)return current;
    final error=current-target;
    if(error.abs()<=.15){velocity=0;return target;}
    const omega=30.0;
    final dt=seconds.clamp(0.0,.15).toDouble();
    final term=velocity+omega*error;
    final decay=math.exp(-omega*dt);
    final next=target+(error+term*dt)*decay;
    velocity=(velocity-omega*term*dt)*decay;
    final bounded=next.clamp(math.min(current,target),math.max(current,target)).toDouble().clamp(min,max).toDouble();
    if((bounded-target).abs()<=.15){velocity=0;return target;}
    return bounded;
  }
}

/// One activity per scroll position. Flutter owns scroll notifications,
/// interruption by direct drag/jump, disposal and the viewport offset.
class LunaWheelMotion {
  static final _active=<ScrollPositionWithSingleContext,_WheelActivity>{};
  static final _cameraCancels=<VoidCallback>{};
  static int animatedSignals=0,directSignals=0,cancelled=0;
  static String get report=>'Windows app-routed wheel signals: animated $animatedSignals · direct $directSignals · interrupted $cancelled · physical notch ${LunaWheelInput.physicalNotch?.toStringAsFixed(1)??'unavailable'}';
  static void resetMetrics(){animatedSignals=directSignals=cancelled=0;}
  static void cancelPosition(ScrollPosition position){
    final activity=_active[position];if(activity!=null){cancelled++;activity.delegate.goIdle();}
  }
  static void cancelAll(){
    for(final activity in _active.values.toList()){cancelled++;activity.delegate.goIdle();}
    for(final cancel in _cameraCancels.toList()){cancel();}
  }
  static bool canMove(ScrollPosition position,double delta){
    if(!position.hasPixels||!position.hasContentDimensions||!delta.isFinite||delta==0)return false;
    return (position.pixels+delta).clamp(position.minScrollExtent,position.maxScrollExtent)!=position.pixels;
  }
  static void scroll(ScrollPosition position,double delta,{required bool smooth}){
    if(!delta.isFinite||delta==0)return;
    if(!smooth||position is! ScrollPositionWithSingleContext){cancelPosition(position);if(canMove(position,delta)){directSignals++;position.pointerScroll(delta);}return;}
    if(!canMove(position,delta))return;
    // A newly selected wheel destination supersedes any previous one.
    for(final other in _active.keys.toList()){if(!identical(other,position))cancelPosition(other);}
    for(final cancel in _cameraCancels.toList()){cancel();}
    animatedSignals++;
    final existing=_active[position];
    if(existing!=null){existing.add(delta);return;}
    final activity=_WheelActivity(position);
    position.beginActivity(activity);
    _active[position]=activity;
    activity.add(delta);activity.start();
  }
  static void controller(ScrollController controller,double delta,{required bool smooth}){
    if(controller.hasClients&&controller.positions.length==1)scroll(controller.position,delta,smooth:smooth);
  }
}

class _WheelActivity extends ScrollActivity {
  _WheelActivity(ScrollPositionWithSingleContext position):axis=WheelAxisTarget(position.pixels),super(position){
    ticker=position.context.vsync.createTicker(tick);
  }
  ScrollPositionWithSingleContext get position=>delegate as ScrollPositionWithSingleContext;
  final WheelAxisTarget axis;
  late final Ticker ticker;
  Duration last=Duration.zero;
  void add(double delta){final p=position;axis.add(p.pixels,delta,p.minScrollExtent,p.maxScrollExtent,math.max(120.0,math.min(720.0,p.viewportDimension*1.25)));}
  void start(){ticker.start();}
  void tick(Duration elapsed){
    final p=position,dt=(elapsed-last).inMicroseconds/1000000;last=elapsed;
    if(!p.hasContentDimensions||!p.hasPixels){delegate.goIdle();return;}
    final next=axis.advance(p.pixels,dt,p.minScrollExtent,p.maxScrollExtent);
    if(next!=p.pixels&&delegate.setPixels(next)!=0){delegate.goIdle();return;}
    if((p.pixels-axis.target).abs()<=.15){delegate.goIdle();}
  }
  @override void updateDelegate(ScrollActivityDelegate value){
    final old=position;LunaWheelMotion._active.remove(old);super.updateDelegate(value);
    LunaWheelMotion._active[position]=this;
  }
  @override bool get shouldIgnorePointer=>false;
  @override bool get isScrolling=>true;
  @override double get velocity=>axis.velocity;
  @override void dispose(){LunaWheelMotion._active.remove(position);ticker.dispose();super.dispose();}
}

/// Board panning uses the same target integrator without inventing a scrollable
/// or changing its world-coordinate model. Only the existing camera is moved.
class LunaWheelCamera {
  LunaWheelCamera({required this.read,required this.write,required this.allowed,required this.onSettled});
  final Offset Function() read;
  final ValueChanged<Offset> write;
  final bool Function() allowed;
  final VoidCallback onSettled;
  late final Ticker _ticker=Ticker(_tick);
  WheelAxisTarget? _x,_y;
  Duration _last=Duration.zero;
  void add(Offset delta){
    if(!allowed()||!delta.dx.isFinite||!delta.dy.isFinite)return;
    final now=read();
    if(!_ticker.isActive){LunaWheelMotion.cancelAll();_x=WheelAxisTarget(now.dx);_y=WheelAxisTarget(now.dy);_last=Duration.zero;LunaWheelMotion._cameraCancels.add(cancel);_ticker.start();}
    _x!.add(now.dx,delta.dx,double.negativeInfinity,double.infinity,720);
    _y!.add(now.dy,delta.dy,double.negativeInfinity,double.infinity,720);
    LunaWheelMotion.animatedSignals++;
  }
  void _tick(Duration elapsed){
    if(!allowed()){cancel();return;}
    final dt=(elapsed-_last).inMicroseconds/1000000;_last=elapsed;
    final current=read();
    final next=Offset(_x!.advance(current.dx,dt,double.negativeInfinity,double.infinity),_y!.advance(current.dy,dt,double.negativeInfinity,double.infinity));
    if(current!=next)write(next);
    if(next==Offset(_x!.target,_y!.target)){cancel();onSettled();}
  }
  void cancel(){if(_ticker.isActive)_ticker.stop();LunaWheelMotion._cameraCancels.remove(cancel);_x=_y=null;}
  void dispose(){cancel();_ticker.dispose();}
}

/// The stock Scrollable listener registers with the pointer signal resolver
/// before an outer Listener. Use the binding's hit-test path, not a competing
/// ancestor Listener or recursive widget-tree scans. No engine/SDK patch.
class LunaWheelRegion extends SingleChildRenderObjectWidget {
  const LunaWheelRegion({super.key,required super.child,this.controller,this.onWheel,this.blockSmooth=false,this.smooth=true,this.modifiers=const <LogicalKeyboardKey>{}});
  final ScrollController? controller;
  final VoidCallback? Function(PointerScrollEvent)? onWheel;
  final bool blockSmooth,smooth;
  final Set<LogicalKeyboardKey> modifiers;
  @override _WheelRegionRender createRenderObject(BuildContext context)=>_WheelRegionRender(this);
  @override void updateRenderObject(BuildContext context,_WheelRegionRender renderObject){renderObject.region=this;}
}
class _WheelRegionRender extends RenderProxyBox {
  _WheelRegionRender(this.region);
  LunaWheelRegion region;
}

class LunaWheelBehavior extends MaterialScrollBehavior {
  const LunaWheelBehavior();
  @override Widget buildScrollbar(BuildContext context,Widget child,ScrollableDetails details){
    final result=super.buildScrollbar(context,child,details);
    if(!Platform.isWindows)return result;
    return LunaWheelRegion(controller:details.controller,smooth:wheelMotionAllowed(context),modifiers:pointerAxisModifiers,child:result);
  }
}

/// Select the innermost eligible position; let an outer scrollable take over
/// only at the inner boundary. Explicit editor zoom/ink overrides win first.
class LunaWheelRouter {
  static VoidCallback? action(PointerScrollEvent event,HitTestResult result){
    final regions=result.path.where((entry)=>entry.target is _WheelRegionRender).toList(growable:false);
    for(final entry in regions){
      final region=(entry.target as _WheelRegionRender).region;
      final callback=region.onWheel?.call(event.transformed(entry.transform) as PointerScrollEvent);
      if(callback!=null)return callback;
      if(region.blockSmooth)return null;
    }
    if(HardwareKeyboard.instance.isControlPressed||!discreteWheel(event))return null;
    for(final entry in regions){
      final render=entry.target as _WheelRegionRender,region=render.region,c=region.controller;
      if(c==null||!c.hasClients||c.positions.length!=1)continue;
      final p=c.position;
      if(!p.hasContentDimensions||!p.hasPixels||!p.physics.shouldAcceptUserOffset(p))continue;
      final a=axisDirectionToAxis(p.axisDirection);
      final flip=HardwareKeyboard.instance.logicalKeysPressed.any(region.modifiers.contains);
      final axis=flip?(a==Axis.vertical?Axis.horizontal:Axis.vertical):a;
      // Scroll deltas are view-space; transform to the logical viewport so
      // zoomed Notes pages retain their cursor/scroll coordinate relationship.
      final local=render.globalToLocal(event.position+event.scrollDelta)-render.globalToLocal(event.position);
      final delta=(axis==Axis.vertical?local.dy:local.dx)*(axisDirectionIsReversed(p.axisDirection)?-1:1);
      if(!LunaWheelMotion.canMove(p,delta))continue;
      if(!region.smooth||p is! ScrollPositionWithSingleContext)return null;
      return ()=>LunaWheelMotion.scroll(p,delta,smooth:true);
    }
    return null;
  }
}

/// Windows-only binding installed before runApp. Normal dispatch still runs;
/// registering first only changes which existing pointer signal is consumed.
class LunaWheelBinding extends WidgetsFlutterBinding {
  @override void dispatchEvent(PointerEvent event,HitTestResult? hitTestResult){
    if(event is PointerDownEvent||event is PointerPanZoomStartEvent||event is PointerScrollInertiaCancelEvent){LunaWheelMotion.cancelAll();}
    if(event is PointerScrollEvent&&hitTestResult!=null){
      final callback=LunaWheelRouter.action(event,hitTestResult);
      if(callback!=null){pointerSignalResolver.register(event,(_)=>callback());}
      else if(!discreteWheel(event)||HardwareKeyboard.instance.isControlPressed){LunaWheelMotion.cancelAll();}
    }
    super.dispatchEvent(event,hitTestResult);
  }
}

bool cancelWheelOnKey(KeyEvent event){if(event is KeyDownEvent||event is KeyRepeatEvent)LunaWheelMotion.cancelAll();return false;}
class LunaWheelRouteObserver extends NavigatorObserver {
  @override void didPush(Route<dynamic> route,Route<dynamic>? previousRoute){LunaWheelMotion.cancelAll();}
  @override void didPop(Route<dynamic> route,Route<dynamic>? previousRoute){LunaWheelMotion.cancelAll();}
  @override void didReplace({Route<dynamic>? newRoute,Route<dynamic>? oldRoute}){LunaWheelMotion.cancelAll();}
}
