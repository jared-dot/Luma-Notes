import 'dart:async';
import 'dart:io';
import 'local_tile_cache.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Pixel caches are disposable accelerators; the document remains vector data.
/// One image job at a time, bounded memory, and no new jobs during interaction.
/// Hold the rendering scale until the gesture has settled. A small deadband
/// prevents repeatedly crossing LOD and tile-grid thresholds.
class TileZoomLatch {
  double? _scale;
  // Zooming out can reveal many fine tiles at once. Coarsen during the
  // gesture only after a substantial change; zoom-in refinement waits.
  double navigate(double actual,{bool hold=false}) {
    final old=update(actual,settle:false);
    if(!hold&&actual<old*.60){_scale=actual;SettledTiles.overviewTransitions++;}
    return _scale??actual;
  }
  double update(double actual,{required bool settle}) {
    final old=_scale??actual;
    if(_scale==null||(settle&&(actual<old*.85||actual>old*1.15)))_scale=actual;
    return _scale??actual;
  }
}
class SettledTiles {
  static int _maxBytes=64*1024*1024;
  static int get maxBytes=>_maxBytes;
  // Approximate four screen-sized RGBA buffers, with conservative bounds.
  // This adapts to physical pixels, not a claimed measurement of free GPU RAM.
  static int memoryBudgetFor(Size physicalSize){
    if(physicalSize.isEmpty||!physicalSize.width.isFinite||!physicalSize.height.isFinite)return 64*1024*1024;
    return (physicalSize.width*physicalSize.height*16).round().clamp(32*1024*1024,96*1024*1024).toInt();
  }
  static void configureMemoryBudget(Size physicalSize){_maxBytes=memoryBudgetFor(physicalSize);_trimDetached(0);}
  static const maxEdge = 768;
  // Guard pixels let bilinear sampling see real neighboring ink, not transparent
  // pixels at the edge of a texture. They are never composited twice.
  static const gutter = 2;
  static int textureEdge(double logicalEdge, double resolution) =>
      pixelEdge(logicalEdge, resolution) + 2 * gutter;
  static Rect textureBounds(Size size, int width, int height) {
    final dx = size.width * gutter / (width - 2 * gutter);
    final dy = size.height * gutter / (height - 2 * gutter);
    return Rect.fromLTRB(-dx, -dy, size.width + dx, size.height + dy);
  }
  /// The allocation and its estimate must use identical integer dimensions.
  static int pixelEdge(double logicalEdge, double resolution) =>
      (logicalEdge * resolution).ceil().clamp(1, maxEdge).toInt();
  static int estimatedBytes(Size size, double resolution) =>
      textureEdge(size.width, resolution) * textureEdge(size.height, resolution) * 4;
  static final _resident = <_SettledTileState, int>{};
  static final disk = LocalTileCache();
  static final _detached = <String,ui.Image>{};
  static int detachedBytes=0, detachedHits=0;
  static int _imageBytes(ui.Image image)=>image.width*image.height*4;
  // Session-local hierarchy: only pixels from the exact same immutable
  // content/style snapshot can substitute for a different world tile.
  // References are borrowed from the existing resident/detached budget.
  static int _previewGeometryRevision=0;
  static final _sceneRevisions=Map<Object,int>.identity();
  static int _sceneRevision(Object? scene)=>scene==null?0:_sceneRevisions[scene]??0;
  static void _geometryChanged(Object scene){_sceneRevisions[scene]=++_previewGeometryRevision;}
  @visibleForTesting static int debugSceneRevision(Object scene)=>_sceneRevision(scene);
  static final _previewOwners=Map<ui.Image,Object>.identity();
  static final _previews=Map<Object,Map<ui.Image,Rect>>.identity();
  static final _previewDirty=Map<ui.Image,List<Rect>>.identity();
  static final _previewDeltas=Map<ui.Image,List<_PreviewDelta>>.identity();
  static int _deltaBytes=0;
  static const _deltaBudget=8*1024*1024;
  static void _releaseDeltas(ui.Image image){
    final deltas=_previewDeltas.remove(image);if(deltas==null)return;
    for(final delta in deltas){if(--delta.references==0){_deltaBytes-=delta.bytes;delta.picture.dispose();}}
  }
  /// Append-only world-space ink can be composited over an older parent or
  /// child tile without erasing the base texture. Destructive edits still use
  /// dirty holes; their old pixels must never be displayed as current content.
  static void appendPreviewRegion(Object scene,Rect region,void Function(Canvas) paint){
    final entries=_previews[scene];if(entries==null||region.isEmpty)return;
    final targets=entries.entries.where((e)=>e.value.overlaps(region)).map((e)=>e.key).toList();
    if(targets.isEmpty)return;
    final recorder=ui.PictureRecorder();
    try{paint(Canvas(recorder,region));}catch(_){recorder.endRecording().dispose();invalidatePreviewRegion(scene,region);return;}
    final picture=recorder.endRecording(),bytes=picture.approximateBytesUsed;
    if(bytes+_deltaBytes>_deltaBudget){picture.dispose();invalidatePreviewRegion(scene,region);return;}
    final delta=_PreviewDelta(region,picture,bytes);
    for(final image in targets){
      final list=_previewDeltas.putIfAbsent(image,()=>[]);
      if(list.length>=32){_forgetPreview(image);continue;}
      list.add(delta);delta.references++;
    }
    if(delta.references==0){picture.dispose();}else{_deltaBytes+=bytes;}
  }
  static void _paintPreviewDeltas(Canvas canvas,ui.Image image,Rect coverage,Offset origin){
    final deltas=_previewDeltas[image];if(deltas==null)return;
    canvas.save();canvas.clipRect(coverage.shift(-origin),doAntiAlias:false);canvas.translate(-origin.dx,-origin.dy);
    for(final delta in deltas){if(delta.region.overlaps(coverage)){canvas.drawPicture(delta.picture);deltaReplays++;}}
    canvas.restore();
  }
  static void _forgetPreview(ui.Image image){
    _releaseDeltas(image);
    _previewDirty.remove(image);
    final scene=_previewOwners.remove(image);
    if(scene==null)return;
    final entries=_previews[scene];entries?.remove(image);
    if(entries?.isEmpty==true){_previews.remove(scene);_sceneRevisions.remove(scene);}else{_geometryChanged(scene);}
  }
  static void _rememberPreview(ui.Image image,Object? scene,Rect? world){
    if(scene==null||world==null||world.isEmpty){_forgetPreview(image);return;}
    if(identical(_previewOwners[image],scene)&&_previews[scene]?[image]==world)return;
    _forgetPreview(image);
    _previewOwners[image]=scene;
    final entries=_previews.putIfAbsent(scene,()=>Map<ui.Image,Rect>.identity());
    entries[image]=world;_geometryChanged(scene);
    while(entries.length>512){_forgetPreview(entries.keys.first);}
  }
  static void invalidatePreviewRegion(Object scene,Rect region){
    final entries=_previews[scene];if(entries==null)return;
    final dirty=entries.entries.where((e)=>e.value.overlaps(region)).map((e)=>e.key).toList();
    for(final image in dirty){
      final world=entries[image]!;
      final holes=_previewDirty.putIfAbsent(image,()=>[]);
      final hit=world.intersect(region);
      if(!holes.any((r)=>r.intersect(hit)==hit)){holes.add(hit);_geometryChanged(scene);}
      // Bound metadata and fragment count. Fully dirty textures must not be used.
      if(holes.length>8||uncoveredRegions(world,holes).isEmpty)_forgetPreview(image);
    }
  }
  static void _disposeImage(ui.Image image){_forgetPreview(image);image.dispose();}
  static Rect previewSourceRect(Rect world,Rect part,int width,int height){
    final sx=(width-2*gutter)/world.width,sy=(height-2*gutter)/world.height;
    final g=gutter.toDouble();
    return Rect.fromLTRB(g+(part.left-world.left)*sx,g+(part.top-world.top)*sy,
      g+(part.right-world.left)*sx,g+(part.bottom-world.top)*sy);
  }
  /// Rectangular difference for the uncached part of a parent. Regions are
  /// disjoint, so translucent graphite is never painted twice.
  static List<Rect> uncoveredRegions(Rect core,Iterable<Rect> covered){
    var remaining=<Rect>[core];
    for(final part in covered){
      final next=<Rect>[];
      for(final r in remaining){
        if(!r.overlaps(part)){next.add(r);continue;}
        final hit=r.intersect(part);
        for(final piece in [Rect.fromLTRB(r.left,r.top,r.right,hit.top),
          Rect.fromLTRB(r.left,hit.bottom,r.right,r.bottom),
          Rect.fromLTRB(r.left,hit.top,hit.left,hit.bottom),
          Rect.fromLTRB(hit.right,hit.top,r.right,hit.bottom)]){
          if(!piece.isEmpty)next.add(piece);
        }
      }
      remaining=next;
      if(remaining.isEmpty)break;
    }
    return remaining;
  }
  // A parent or disjoint children can be used immediately. Paint only the
  // uncovered area with the vector fallback, never blend cached ink twice.
  static List<({ui.Image image,Rect world,Rect coverage})> _previewParts(Object? scene,Rect? world){
    if(scene==null||world==null)return [];
    final entries=_previews[scene];if(entries==null)return [];
    final candidates=entries.entries.where((e)=>e.value.overlaps(world)).toList();
    MapEntry<ui.Image,Rect>? parent;double parentArea=double.infinity;
    for(final entry in candidates){final r=entry.value,area=r.width*r.height;if(area<parentArea&&r.intersect(world)==world&&!(_previewDirty[entry.key]??const <Rect>[]).any((hole)=>hole.overlaps(world))){parent=entry;parentArea=area;}}
    if(parent!=null)return [(image:parent.key,world:parent.value,coverage:world)];
    candidates.sort((a,b)=>(b.value.width*b.value.height).compareTo(a.value.width*a.value.height));
    final selected=<({ui.Image image,Rect world,Rect coverage})>[];
    // The unchanged-scene path retains Build 31's fast disjoint selection.
    if(!candidates.any((e)=>_previewDirty.containsKey(e.key))){
      for(final e in candidates){
        if(selected.any((other)=>other.world.overlaps(e.value)))continue;
        selected.add((image:e.key,world:e.value,coverage:e.value.intersect(world)));
        if(selected.length>=32)break;
      }
      return selected;
    }
    for(final e in candidates){
      final valid=uncoveredRegions(e.value.intersect(world),_previewDirty[e.key]??const <Rect>[]);
      for(final rect in valid){
        final uncovered=uncoveredRegions(rect,selected.map((p)=>p.coverage));
        for(final piece in uncovered){
          selected.add((image:e.key,world:e.value,coverage:piece));
          if(selected.length>=32)return selected;
        }
      }
      if(uncoveredRegions(world,selected.map((p)=>p.coverage)).isEmpty)break;
    }
    return selected;
  }
  @visibleForTesting
  static void debugRegisterPreview(ui.Image image,Object scene,Rect world)=>_rememberPreview(image,scene,world);
  @visibleForTesting
  static void debugForgetPreview(ui.Image image)=>_forgetPreview(image);
  @visibleForTesting
  static void debugPaintHierarchy(Canvas canvas,Object scene,Rect world)=>_paintPreviewParts(canvas,_previewParts(scene,world),world.topLeft);
  static final _previewPaint=Paint()..filterQuality=FilterQuality.low..isAntiAlias=false;
  static void _paintPreviewParts(Canvas canvas,List<({ui.Image image,Rect world,Rect coverage})> parts,Offset origin){
    for(final entry in parts){
      final part=entry.coverage,image=entry.image;
      canvas.drawImageRect(image,previewSourceRect(entry.world,part,image.width,image.height),part.shift(-origin),_previewPaint);
      _paintPreviewDeltas(canvas,image,part,origin);
    }
  }
  static void _trimDetached(int incoming){
    while(_detached.isNotEmpty&&bytes+detachedBytes+incoming>maxBytes){
      final image=_detached.remove(_detached.keys.first)!;detachedBytes-=_imageBytes(image);_disposeImage(image);
    }
  }
  static void _park(String key,ui.Image image){
    final old=_detached.remove(key);if(old!=null){detachedBytes-=_imageBytes(old);_disposeImage(old);}
    final n=_imageBytes(image);_trimDetached(n);
    if(bytes+detachedBytes+n>maxBytes){_disposeImage(image);return;}
    _detached[key]=image;detachedBytes+=n;peakDetached=math.max(peakDetached,detachedBytes);
  }
  static ui.Image? _take(String key){final image=_detached.remove(key);if(image!=null)detachedBytes-=_imageBytes(image);return image;}
  static final _queue = <_SettledTileState>{};
  static Timer? _timer;
  static bool _running = false;
  static bool _diskWriting=false;
  // Persistence is best effort. Never hold up a second GPU tile waiting for
  // PNG encoding. One outstanding handle bounds extra memory and disk work.
  static void _persist(String key,ui.Image image,{required bool Function() canWrite}){
    if(_diskWriting||interacting||!canWrite())return;
    final handle=image.clone();_diskWriting=true;
    unawaited(() async {
      try{await disk.write(key,handle,canWrite:()=>!interacting&&canWrite());}finally{handle.dispose();_diskWriting=false;}
    }());
  }
  static bool _frameHook = false;
  static int _epoch = 0;
  static DateTime _lastInteraction = DateTime.fromMillisecondsSinceEpoch(0);
  static DateTime _rasterBusyUntil=DateTime.fromMillisecondsSinceEpoch(0);
  static bool isPrefix<T>(List<T> old,List<T> next,bool Function(T,T) equal){
    if(old.length>next.length)return false;
    for(var i=0;i<old.length;i++){if(!equal(old[i],next[i]))return false;}
    return true;
  }
  static int bytes = 0, hits = 0, misses = 0, generated = 0, incremental = 0, evictions = 0, discarded = 0, failures = 0;
  static int mountedTiles=0,visibleTiles=0,peakMounted=0,peakVisible=0;
  static int visibleFallbackDraws=0,offscreenFallbackDraws=0,offscreenRecordings=0;
  static int strokeHits=0,strokePreviewHits=0,strokeRecordings=0,strokeEvictions=0,strokeLodRuns=0,strokeLodSamples=0;
  static int noteGridTransitions=0,noteDetailTransitions=0;
  static int strokeRecordedSamples=0,strokeRedundantEvictions=0;
  static int offscreenPaintSkips=0,offscreenRestoreSkips=0,gridRebuilds=0,gridReuses=0,zoomPictureDrops=0;
  static void _tileCount(int mountedChange,int visibleChange){
    mountedTiles+=mountedChange;visibleTiles+=visibleChange;
    peakMounted=math.max(peakMounted,mountedTiles);peakVisible=math.max(peakVisible,visibleTiles);
  }
  static int fullFallback=0, fallbackRecordings=0, fallbackReuses=0, fallbackBakeReuses=0, deltaReplays=0, deltaChunkDraws=0;
  static int identityPreparations=0, identityReuses=0, identityMicros=0;
  static int peakResident=0, peakDetached=0, interactionDeferrals=0, rasterDeferrals=0, admissionDeferrals=0;
  static int overviewTransitions=0, hierarchyHits=0, hierarchyPartial=0;
  static String scene='No dense document sampled';
  static void recordScene(String name,int strokes,int points,int tiles){scene='$name: $strokes strokes / $points samples / $tiles occupied or visible tiles';}
  static String get report => 'Settled tile cache: ${_resident.length} images · ${(bytes / 1048576).toStringAsFixed(1)} MiB\nDraws: $hits resident / $hierarchyHits hierarchy / $hierarchyPartial partial hierarchy + vector / $fullFallback full vector\nTiles visible / mounted: $visibleTiles / $mountedTiles (peaks $peakVisible / $peakMounted)\nFallback draws visible / offscreen: $visibleFallbackDraws / $offscreenFallbackDraws; recordings: ${fallbackRecordings-offscreenRecordings} / $offscreenRecordings\nOffscreen paint skips: $offscreenPaintSkips · detached lookup skips: $offscreenRestoreSkips · tile grids rebuilt / reused: $gridRebuilds / $gridReuses · zoom-associated picture invalidations: $zoomPictureDrops\nNotes stroke pictures: $strokeHits hits ($strokePreviewHits alternate-tier), $strokeRecordings cold recordings, $strokeEvictions budget evictions ($strokeRedundantEvictions redundant) · $strokeRecordedSamples retained samples recorded\nNotes stroke LOD: $strokeLodRuns preparations / $strokeLodSamples input samples · $noteGridTransitions grid / $noteDetailTransitions idle detail transitions\nFallback pictures: $fallbackRecordings recorded / $fallbackReuses replayed / $fallbackBakeReuses reused for generation · $deltaReplays vector delta submissions / $deltaChunkDraws retained delta chunk draws\nTile identities: $identityPreparations prepared / $identityReuses reused · ${(identityMicros/1000).toStringAsFixed(1)} ms elapsed while recording\nPeak texture bytes: $peakResident resident / $peakDetached detached\nScheduler deferrals: $interactionDeferrals interaction / $rasterDeferrals raster / $admissionDeferrals admission\nTile builds: ${generated-incremental} full / $incremental incremental, $evictions evicted, $discarded stale, $failures failed\nLocal tile disk: ${disk.hits} hits / ${disk.misses} misses / ${disk.writes} writes · ${(disk.bytes/1048576).toStringAsFixed(1)} MiB\nDetached tile RAM: ${(detachedBytes/1048576).toStringAsFixed(1)} MiB · $detachedHits reuses\n$zoomReport\nHierarchy previews: $hierarchyHits complete / $hierarchyPartial partial · $overviewTransitions zoom-out transitions\nTile jobs queued: ${_queue.length}\nLast dense scene: $scene';
  static void resetMetrics() {
    strokeHits=strokePreviewHits=strokeRecordings=strokeEvictions=strokeLodRuns=strokeLodSamples=0;
    noteGridTransitions=noteDetailTransitions=0;
    strokeRecordedSamples=strokeRedundantEvictions=0;
    peakMounted=mountedTiles;peakVisible=visibleTiles;
    visibleFallbackDraws=offscreenFallbackDraws=offscreenRecordings=offscreenPaintSkips=offscreenRestoreSkips=gridRebuilds=gridReuses=zoomPictureDrops=0;
    fullFallback=fallbackRecordings=fallbackReuses=fallbackBakeReuses=deltaReplays=deltaChunkDraws=0;
    identityPreparations=identityReuses=identityMicros=0;
    peakResident=bytes;peakDetached=detachedBytes;
    interactionDeferrals=rasterDeferrals=admissionDeferrals=0;
    _pendingZoomOut=null;_zoomFrames.clear();_zoomOutSpans.clear();_zoomInSpans.clear();_unmatchedZoom=0;
    _resetFrame=ui.PlatformDispatcher.instance.frameData.frameNumber;
    _metricsEpoch++;
    detachedHits=hits=misses=generated=incremental=evictions=discarded=failures=overviewTransitions=hierarchyHits=hierarchyPartial=0;disk.hits=disk.misses=disk.writes=0;scene='No dense document sampled'; }
  static void interaction() { _lastInteraction = DateTime.now(); if(_coarse.isNotEmpty&&_queue.isEmpty)_request(_coarse.first); }
  static int _unmatchedZoom=0,_metricsEpoch=0,_resetFrame=-1;
  static bool inSampleWindow(ui.FrameTiming timing)=>timing.frameNumber>_resetFrame;
  static void _markZoomFrame(int number,bool direction){
    if(number<0){_unmatchedZoom++;return;}
    _zoomFrames[number]=direction;
    if(_zoomFrames.length>1200){_zoomFrames.remove(_zoomFrames.keys.first);_unmatchedZoom++;}
  }
  @visibleForTesting
  static void debugMarkZoomFrame(int number,bool direction)=>_markZoomFrame(number,direction);

  static bool _zoomMetrics=false,_zoomHook=false;
  static bool? _pendingZoomOut;
  static final _zoomFrames=<int,bool>{};
  static final _zoomOutSpans=<double>[],_zoomInSpans=<double>[];
  static void setZoomMetrics(bool enabled){
    if(!enabled)_unmatchedZoom+=_zoomFrames.length+(_pendingZoomOut==null?0:1);
    _zoomMetrics=enabled;_pendingZoomOut=null;_zoomFrames.clear();
    if(enabled)resetMetrics();
    if(enabled&&!_zoomHook){
      _zoomHook=true;
      SchedulerBinding.instance.addPersistentFrameCallback((_){
        final direction=_pendingZoomOut;_pendingZoomOut=null;
        if(!_zoomMetrics||direction==null)return;
        _markZoomFrame(ui.PlatformDispatcher.instance.frameData.frameNumber,direction);
      });
    }
  }
  static void zoomInteraction(bool zoomOut){interaction();if(_zoomMetrics)_pendingZoomOut=zoomOut;}
  static void recordZoomFrames(List<ui.FrameTiming> frames){
    if(!_zoomMetrics)return;
    for(final f in frames){
      if(!inSampleWindow(f))continue;
      // Engine timings arrive in frame order. A skipped tagged frame has no
      // corresponding measurement in this recording.
      while(_zoomFrames.isNotEmpty&&_zoomFrames.keys.first<f.frameNumber){
        _zoomFrames.remove(_zoomFrames.keys.first);_unmatchedZoom++;
      }
      final direction=_zoomFrames.remove(f.frameNumber);
      if(direction==null)continue;
      final list=direction?_zoomOutSpans:_zoomInSpans;
      list.add(f.totalSpan.inMicroseconds/1000);
      if(list.length>600)list.removeAt(0);
    }
  }
  static String _zoomSummary(String label,List<double> values){
    if(values.isEmpty)return '$label: no matched frames';
    final sorted=List<double>.of(values)..sort();
    return '$label: ${sorted.length} frames · p95 ${sorted[((sorted.length-1)*.95).round()].toStringAsFixed(2)} ms · over 8.33 ms ${sorted.where((v)=>v>8.33).length}';
  }
  static String get zoomReport=>'Zoom samples by engine frame number: $_unmatchedZoom unmatched / ${_zoomFrames.length} awaiting timing\n${_zoomSummary("Pinch/zoom out",_zoomOutSpans)}\n${_zoomSummary("Pinch/zoom in",_zoomInSpans)}';
  static bool get interacting => DateTime.now().difference(_lastInteraction).inMilliseconds < 120;
  /// Power-of-two world tiles, keeping high-zoom physical textures bounded.
  static double span(double physicalScale) {
    var s = 256.0;
    while (s * resolution(physicalScale) > maxEdge && s > 16) { s /= 2; }
    return s;
  }
  /// Quantized resolution, never downsample full-detail visible ink intentionally.
  // Power-of-two hierarchy in document coordinates. A zoom-out combines
  // fine cells into larger parents rather than exposing hundreds of nodes.
  // Keep the typical core at <=512 physical pixels to limit cache pressure.
  static double settledSpan(double physicalScale){
    final res=resolution(physicalScale);var world=2048.0;
    while(world*res>512&&world>16){world/=2;}
    return world;
  }
  static double retainedResolution(double physicalScale,double previous){
    if(previous>0&&physicalScale>=previous*.40&&physicalScale<=previous*1.20)return previous;
    return resolution(physicalScale);
  }
  static double resolution(double physicalScale) {
    if (!physicalScale.isFinite || physicalScale <= 0) return 1;
    return math.pow(2.0, (math.log(physicalScale) / math.ln2).ceil()).toDouble().clamp(.125, 32.0).toDouble();
  }
  static void _touch(_SettledTileState s) {
    final n = _resident.remove(s);
    if(n != null) _resident[s] = n;
  }
  static final _coarse=<_SettledTileState>{};
  static void _forget(_SettledTileState s) { _coarse.remove(s);bytes -= _resident.remove(s) ?? 0; }
  static bool _canAdmit(_SettledTileState s,int incoming){
    var available=maxBytes-bytes+(_resident[s]??0);
    if(available>=incoming)return true;
    for(final entry in _resident.entries){
      if(entry.key!=s&&!entry.key._visible)available+=entry.value;
      if(available>=incoming)return true;
    }
    return false;
  }
  static void _retain(_SettledTileState s, ui.Image image) {
    _forget(s);
    final n = image.width * image.height * 4;
    _trimDetached(n);
    while (_resident.isNotEmpty && bytes + n > maxBytes) {
      // Every caller checked admission immediately before this transfer.
      final old = _resident.keys.firstWhere((state)=>!state._visible);
      evictions++;
      old._invalidate();
      if(old.mounted)old._repaint.invalidate();
    }
    if(s._resolution<s._desiredResolution)_coarse.add(s);
    _resident[s] = n; bytes += n;peakResident=math.max(peakResident,bytes);
  }
  static void clear() {
    _rasterBusyUntil=DateTime.fromMillisecondsSinceEpoch(0);
    _epoch++; _queue.clear();_coarse.clear();
    for(final image in _detached.values){_disposeImage(image);}_detached.clear();detachedBytes=0;
    _timer?.cancel(); _timer=null;
    for (final s in _resident.keys.toList()) { s._invalidate(); if(s.mounted)s._repaint.invalidate(); }
    for(final image in _previewDeltas.keys.toList()){_releaseDeltas(image);}
    _previews.clear();_previewDirty.clear();_previewOwners.clear();_sceneRevisions.clear();_previewGeometryRevision++;
  }
  static void _request(_SettledTileState s) {
    _queue.add(s);
    if (!_frameHook) {
      _frameHook=true;
      SchedulerBinding.instance.addTimingsCallback((frames){
        // Back off after a raster spike; still allow the cache to warm once idle.
        if(frames.any((f)=>f.rasterDuration.inMicroseconds>16667)){
          _rasterBusyUntil=DateTime.now().add(const Duration(milliseconds:48));
        }
      });
      WidgetsBinding.instance.addPersistentFrameCallback((_) { if(_queue.isNotEmpty) _schedule(); });
    }
    _schedule();
  }
  static void _schedule() {
    if (_timer != null || _running || _queue.isEmpty) return;
    _timer = Timer(const Duration(milliseconds: 32), () {
      _timer = null; unawaited(_run());
    });
  }
  @visibleForTesting
  static Future<void> debugRunQueuedJob() async {
    // A real raster spike may defer a job even during a manually pumped frame.
    // Wait out the same cooldown as the scheduler before counting this attempt.
    final delay = _rasterBusyUntil.difference(DateTime.now());
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    await _run();
  }
  // Price the visible working set, including guarded edge pixels. Only
  // inspect geometry when the worst-case queue could exhaust the budget.
  static ({bool pressure,int available}) _planCoverage(int Function(_SettledTileState) visibility){
    const largest=(maxEdge+2*gutter)*(maxEdge+2*gutter)*4;
    if(_coarse.isEmpty&&bytes+_queue.length*largest<=maxBytes)return (pressure:false,available:maxBytes-bytes);
    final visible=<_SettledTileState>[
      for(final s in {..._resident.keys,..._queue})if(visibility(s)==2)s,
    ];
    int cost(int divisor)=>visible.fold(0,(n,s)=>n+estimatedBytes(s.widget.size,s._desiredResolution/divisor));
    final desired=cost(1);
    final divisor=desired<=maxBytes?1:cost(2)<=maxBytes?2:4;
    final available=maxBytes-visible.fold<int>(0,(n,s)=>n+(_resident[s]??0));
    _SettledTileState? donor;
    var savings=0,blocked=false;
    for(final s in visible){
      final tier=s._desiredResolution/divisor;
      final owned=_resident[s]??0;
      if(owned==0){
        s._admissionTarget(tier);
        if(s._estimatedBytes>available)blocked=true;
      }else if(divisor>1){
        // Keep useful high-resolution pixels unless an uncovered tile
        // actually needs the space. Replacing a donor never blanks it.
        final released=owned-estimatedBytes(s.widget.size,tier);
        if(released>savings){donor=s;savings=released;}
        if(s._resolution>s._imageResolution){
          s._admissionTarget(math.min(s._resolution,math.max(s._imageResolution,tier)));
        }
      }else if(desired<=maxBytes*0.8&&s._resolution<s._desiredResolution){
        s._admissionTarget(s._desiredResolution);
        _queue.add(s);
      }
    }
    if(blocked&&donor!=null){
      donor._admissionTarget(donor._desiredResolution/divisor);
      _queue.add(donor);
    }
    return (pressure:divisor>1,available:available);
  }
  static Future<void> _run() async {
    if (_running) return;
    if (interacting) { interactionDeferrals++; _schedule(); return; }
    if (DateTime.now().isBefore(_rasterBusyUntil)) { rasterDeferrals++; _schedule(); return; }
    _SettledTileState? job;
    var busyVisible=false;
    _SettledTileState? neighbor;
    _queue.removeWhere((s)=>!s.mounted);
    if(_queue.isNotEmpty&&_queue.every((s)=>s.widget.isBusy?.call()==true)){
      interactionDeferrals++;_schedule();return;
    }
    final visibilityCache=<_SettledTileState,int>{};
    int classify(_SettledTileState s)=>visibilityCache.putIfAbsent(s,()=>s._currentRoute?s._visibility():0);
    final plan=_planCoverage(classify);
    _queue.removeWhere((s)=>!s._needsImage);
    for (final s in _queue) {
      final visibility=classify(s);
      final visible=visibility==2;
      if(!visible&&(plan.pressure||!s.widget.prefetch||visibility==0))continue;
      final estimated=s._estimatedBytes;
      if(!visible&&bytes+estimated>maxBytes){admissionDeferrals++;continue;}
      if (s.widget.isBusy?.call() == true) { busyVisible=true; interactionDeferrals++; continue; }
      // Do not evict a visible tile just to bake another visible tile.
      // Detached and offscreen images may be reclaimed first.
      if(!s._canCompactTail&&estimated>plan.available+(_resident[s]??0)){admissionDeferrals++;continue;}
      if(!visible){neighbor??=s;continue;}
      job = s; break;
    }
    job??=neighbor;
    if (job == null) { if(busyVisible) _schedule(); return; }
    // One group per idle turn. During input paint continues replaying the
    // unconsolidated tail. Retained chunks share the hierarchy delta budget.
    if(job._compactTail()){_schedule();return;}
    _queue.remove(job);
    _running = true;
    try { await job._bake(); } finally { _running = false; _schedule(); }
  }
}

/// Optional append-only delta; must return null for removals, edits, blend
/// changes, reorderings or any non-prefix update. The same painter is used for
/// vector fallback and image creation to avoid brush thickness compensation.
abstract class AppendableTilePainter extends CustomPainter {
  const AppendableTilePainter();
  /// Stable content/style identity for optional local persistence.
  String? get persistentIdentity => null;
  // Membership keys are immutable bin lists. Style keys contain only scalar
  // rendering parameters, so probing a prepared key never walks the bin.
  Object get identityMembership => this;
  Object get identityStyle => runtimeType;
  Future<String?> prepareIdentity(bool Function() current) async => persistentIdentity;
  bool get cacheSnapshotValid => true;
  /// Reuse old pixels only when content and non-LOD styles are unchanged.
  bool canReusePreview(covariant AppendableTilePainter previous) => false;
  CustomPainter? appendedSince(covariant AppendableTilePainter previous);
  // Tile subclasses can paint outside the nominal core for texture filtering.
  void paintRegion(Canvas canvas, Size size, Rect region) => paint(canvas, size);
  /// False when display used a compatible preview that cannot supply a bake.
  bool paintFallbackRegion(Canvas canvas,Size size,Rect region){
    paintRegion(canvas,size,region);return true;
  }
}

class SettledTile extends StatefulWidget {
  const SettledTile({super.key, required this.painter, required this.size,
    required this.physicalScale, this.isBusy,this.prefetch=false,this.previewScene,this.worldRect,this.worldViewport,this.viewportKey,this.gridReplaced});
  final bool Function()? gridReplaced;
  bool get inPaintWindow=>worldRect==null||worldViewport==null||(!worldViewport!.isEmpty&&worldViewport!.overlaps(worldRect!));
  final CustomPainter painter;
  final Size size;
  final double physicalScale;
  final bool Function()? isBusy;
  final bool prefetch;
  final Object? previewScene;
  final Rect? worldRect,worldViewport;
  final GlobalKey? viewportKey;
  @override State<SettledTile> createState() => _SettledTileState();
}
class _PreviewDelta {
  _PreviewDelta(this.region,this.picture,this.bytes);
  final Rect region;final ui.Picture picture;final int bytes;int references=0;
}
class _SettledTileState extends State<SettledTile> {
  final _repaint = _TileRepaint();
  final _imagePaint=Paint()..filterQuality=FilterQuality.low..isAntiAlias=false;
  ui.Image? _image;
  ui.Picture? _fallbackPicture;
  int _fallbackRevision=-1;
  bool _fallbackPreview=false;
  Rect? _fallbackBounds;
  Size? _fallbackSize;
  final _fallbackTail=_TileTail();
  void _clearFallback(){_fallbackPicture?.dispose();_fallbackPicture=null;_fallbackBounds=null;_fallbackSize=null;_fallbackRevision=-1;_fallbackPreview=false;_fallbackTail.clear();}
  void _paintFallback(Canvas canvas,Size size,Rect core){
    if(widget.inPaintWindow){SettledTiles.visibleFallbackDraws++;}else{SettledTiles.offscreenFallbackDraws++;}
    if(_fallbackRevision!=_revision||_fallbackPicture==null||_fallbackSize!=size){
      SettledTiles.fallbackRecordings++;
      if(!widget.inPaintWindow)SettledTiles.offscreenRecordings++;
      _clearFallback();final recorder=ui.PictureRecorder();
      // Record the same guarded commands as a full bake. Display callers
      // clip to the core or the uncovered holes.
      final bounds=SettledTiles.textureBounds(size,SettledTiles.textureEdge(size.width,_resolution),
          SettledTiles.textureEdge(size.height,_resolution));
      final target=Canvas(recorder,bounds);
      final painter=widget.painter;
      if(painter is AppendableTilePainter){
        _fallbackPreview=!painter.paintFallbackRegion(target,size,bounds);
      }else{_paintRegion(painter,target,size,bounds);}
      _fallbackBounds=bounds;_fallbackSize=size;
      _fallbackPicture=recorder.endRecording();_fallbackRevision=_revision;
    }else{SettledTiles.fallbackReuses++;}
    canvas.drawPicture(_fallbackPicture!);_fallbackTail.draw(canvas,size,core,_paintRegion);
  }
  final _tail = _TileTail();
  bool get _canCompactTail=>_tail.canCompact||_fallbackTail.canCompact;
  bool _compactTail(){
    final painter=widget.painter;
    if(painter is AppendableTilePainter&&!painter.cacheSnapshotValid)return false;
    final tail=_tail.canCompact?_tail:_fallbackTail;
    return tail.compact(widget.size,_paintRegion);
  }
  int _revision = 0;
  int _failedRevision = -1;
  double _imageResolution = 0;
  bool _imageStale = false;
  String? _imageKey;
  String? _currentKey;
  bool _keyComputed=false;
  static final _prepared=Expando<Map<Object,String?>>('settled tile keys');
  Object _variant(AppendableTilePainter p)=>(p.identityStyle,widget.size,_resolution);
  void _bindKey(){
    final p=widget.painter;
    _keyComputed=p is! AppendableTilePainter;
    _currentKey=null;
    if(p is! AppendableTilePainter)return;
    final variants=_prepared[p.identityMembership],variant=_variant(p);
    if(variants!=null&&variants.containsKey(variant)){
      _currentKey=variants[variant];_keyComputed=true;
      SettledTiles.identityReuses++;
    }
  }
  Future<void> _prepareKey(AppendableTilePainter p) async {
    final revision=_revision,variant=_variant(p),epoch=SettledTiles._metricsEpoch;
    final watch=SettledTiles._zoomMetrics?(Stopwatch()..start()):null;
    final cacheEpoch=SettledTiles._epoch;
    bool current()=>mounted&&cacheEpoch==SettledTiles._epoch&&revision==_revision&&p.cacheSnapshotValid&&!SettledTiles.interacting&&widget.isBusy?.call()!=true;
    String? identity;
    try {
      identity=await p.prepareIdentity(current);
    } catch (_) {
      // A persistence-key failure must still allow a memory-only texture.
      if(current()){_keyComputed=true;SettledTiles.failures++;}
      return;
    }
    if(!current())return;
    final key=identity==null?null:tileDigest(['v44-core',Platform.operatingSystem,identity,widget.size.width,widget.size.height,_resolution]);
    final variants=_prepared[p.identityMembership]??=<Object,String?>{};
    if(variants.length>=8)variants.remove(variants.keys.first);
    variants[variant]=key;_currentKey=key;_keyComputed=true;
    if(epoch==SettledTiles._metricsEpoch){
      SettledTiles.identityPreparations++;
      SettledTiles.identityMicros+=watch?.elapsedMicroseconds??0;
    }
  }
  late double _desiredResolution,_targetResolution;
  void _admissionTarget(double target){
    if(_targetResolution==target)return;
    // Only the serial idle scheduler changes the allocation tier. The
    // current picture, image, hierarchy registration and append tail survive.
    _targetResolution=target;_bindKey();
  }
  double get _resolution => _targetResolution;
  double _boundedResolution(double requested)=>math.min(requested,SettledTiles.maxEdge/math.max(1.0,math.max(widget.size.width,widget.size.height)));
  bool get _needsImage => _failedRevision != _revision && (_image == null || _tail.isNotEmpty || _imageResolution != _resolution || _imageStale);
  bool get _currentRoute=>ModalRoute.of(context)?.isCurrent!=false;
  int get _estimatedBytes => SettledTiles.estimatedBytes(widget.size, _resolution);
  bool get _visible => mounted && _currentRoute && _visibility()==2;
  int _visibility(){
    final world=widget.worldRect,view=widget.worldViewport;
    if(world!=null&&view!=null)return _classify(world,view);
    final box=context.findRenderObject();
    if(box is! RenderBox||!box.attached||!box.hasSize)return 0;
    final display=View.of(context);
    var viewport=Offset.zero&(display.physicalSize/display.devicePixelRatio);
    final key=widget.viewportKey;
    if(key!=null){
      final canvas=key.currentContext?.findRenderObject();
      if(canvas is! RenderBox||!canvas.attached||!canvas.hasSize)return 0;
      viewport=viewport.intersect(MatrixUtils.transformRect(canvas.getTransformTo(null),Offset.zero&canvas.size));
    }
    return _classify(MatrixUtils.transformRect(box.getTransformTo(null),Offset.zero&box.size),viewport);
  }
  static int _classify(Rect bounds,Rect viewport){
    if(viewport.isEmpty||bounds.isEmpty)return 0;
    if(viewport.overlaps(bounds))return 2;
    return viewport.inflate(viewport.shortestSide).overlaps(bounds)?1:0;
  }
  Timer? _persistTimer;
  void _persistWhenStable(String key,ui.Image image,int revision,{int retries=4}){
    _persistTimer?.cancel();_persistTimer=Timer(const Duration(milliseconds:1500),(){
      if(!mounted||_revision!=revision||!identical(_image,image)||!_currentRoute)return;
      if(SettledTiles.interacting||widget.isBusy?.call()==true||SettledTiles._diskWriting){if(retries>0)_persistWhenStable(key,image,revision,retries:retries-1);return;}
      SettledTiles._persist(key,image,canWrite:()=>mounted&&_revision==revision&&identical(_image,image)&&_currentRoute&&widget.isBusy?.call()!=true);
    });
  }
  void _dropImage({bool park=false}) {
    _persistTimer?.cancel();
    SettledTiles._forget(this);
    final image=_image,key=_imageKey;
    if(image!=null){if(park&&key!=null){SettledTiles._park(key,image);}else{SettledTiles._disposeImage(image);}}
    _image = null; _tail.clear(); _imageResolution = 0;_imageKey=null;_imageStale=false;
  }
  void _invalidate() { _revision++; _clearFallback(); _dropImage(); }
  bool _prefetchPending=false;
  void _prefetchAfterLayout(){
    if(!widget.prefetch||(!_needsImage&&!SettledTiles._coarse.contains(this))||_prefetchPending)return;
    _prefetchPending=true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _prefetchPending=false;
      if (!mounted || (!_needsImage&&!SettledTiles._coarse.contains(this))) return;
      if (SettledTiles._detached.isNotEmpty && _visible && _restoreDetached()) {
        _repaint.invalidate();
      } else {
        SettledTiles._request(this);
      }
    });
  }
  @override void didChangeDependencies(){super.didChangeDependencies();SettledTiles.configureMemoryBudget(View.of(context).physicalSize);}
  @override void initState(){super.initState();SettledTiles._tileCount(1,widget.inPaintWindow?1:0);_desiredResolution=_targetResolution=_boundedResolution(SettledTiles.resolution(widget.physicalScale));_bindKey();_prefetchAfterLayout();}
  @override void didUpdateWidget(covariant SettledTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if(widget.inPaintWindow!=oldWidget.inPaintWindow)SettledTiles._tileCount(0,widget.inPaintWindow?1:-1);
    final old=oldWidget.painter, next=widget.painter;
    final sameSize=widget.size==oldWidget.size;
    final changed=!sameSize || next.runtimeType!=old.runtimeType || next.shouldRepaint(old);
    final previousResolution=_resolution;
    final desired=_boundedResolution(SettledTiles.retainedResolution(widget.physicalScale,_desiredResolution));
    if(desired!=_desiredResolution){_desiredResolution=desired;_targetResolution=desired;}
    final resolutionChanged=_resolution!=previousResolution;
    if(changed||resolutionChanged){
      _persistTimer?.cancel();_revision++;_bindKey();
      CustomPainter? append;
      if(changed&&sameSize&&_fallbackPicture!=null&&!_fallbackPreview&&_fallbackTail.length<32&&next.runtimeType==old.runtimeType&&next is AppendableTilePainter&&old is AppendableTilePainter){append=next.appendedSince(old);}
      if(append!=null){_fallbackTail.add(append);_fallbackRevision=_revision;}
      else if(!changed&&_fallbackPicture!=null){_fallbackRevision=_revision;}
      else if(sameSize&&_fallbackPicture!=null&&next.runtimeType==old.runtimeType&&
          next is AppendableTilePainter&&old is AppendableTilePainter&&next.canReusePreview(old)){
        // Same ink and style at another detail tier. Display the retained
        // commands until the new texture is ready; bake from the new painter.
        _fallbackRevision=_revision;_fallbackPreview=true;
      }
      else {
        if(_fallbackPicture!=null&&widget.physicalScale!=oldWidget.physicalScale)SettledTiles.zoomPictureDrops++;
        _clearFallback();
      }
    }
    if (changed) {
      CustomPainter? delta;
      if (sameSize && !_imageStale && _image!=null && next.runtimeType==old.runtimeType && next is AppendableTilePainter && old is AppendableTilePainter) {
        delta=next.appendedSince(old);
      }
      if (delta!=null && _tail.length<32) {
        // The Notes scene marks dirty pixels before rebuilding tiles. Retain
        // unaffected pixels in the old image until a new texture is available.
        if(!identical(widget.previewScene,oldWidget.previewScene)||(!SettledTiles._previewDirty.containsKey(_image!)&&!SettledTiles._previewDeltas.containsKey(_image!)))SettledTiles._forgetPreview(_image!);
        _tail.add(delta);
      }
      else if(sameSize&&_image!=null&&next.runtimeType==old.runtimeType&&next is AppendableTilePainter&&old is AppendableTilePainter&&next.canReusePreview(old)) { _imageStale=true; }
      else { _dropImage(park:true); }
    }
    if(_image!=null&&_tail.isEmpty)SettledTiles._rememberPreview(_image!,widget.previewScene,widget.worldRect);
    _prefetchAfterLayout();
  }
  void _drawImage(Canvas canvas, Size size, ui.Image image) {
    canvas.drawImageRect(image,Rect.fromLTWH(0,0,image.width.toDouble(),image.height.toDouble()),
      SettledTiles.textureBounds(size,image.width,image.height),
      _imagePaint);
  }
  void _paintRegion(CustomPainter painter,Canvas canvas,Size size,Rect region) {
    if(painter is AppendableTilePainter){painter.paintRegion(canvas,size,region);}else{painter.paint(canvas,size);}
  }
  static Path _missingRegionPath(Iterable<Rect> regions){final path=Path();for(final region in regions){path.addRect(region);}return path;}
  int _hierarchyRevision=-1;
  Object? _hierarchyScene;Rect? _hierarchyWorld;
  List<({ui.Image image,Rect world,Rect coverage})> _hierarchyParts=const [];
  Path? _hierarchyHoles;bool _hierarchyIncomplete=false;
  bool _drawHierarchy(Canvas canvas,Size size,Rect core){
    final world=widget.worldRect;
    if(world==null||(world.width-size.width).abs()>1e-6||(world.height-size.height).abs()>1e-6)return false;
    final scene=widget.previewScene;final revision=SettledTiles._sceneRevision(scene);
    if(_hierarchyRevision!=revision||!identical(_hierarchyScene,scene)||_hierarchyWorld!=world){
      _hierarchyRevision=revision;_hierarchyScene=scene;_hierarchyWorld=world;
      _hierarchyParts=SettledTiles._previewParts(scene,world);
      final remaining=SettledTiles.uncoveredRegions(core,_hierarchyParts.map((entry)=>entry.coverage.shift(-world.topLeft)));
      _hierarchyIncomplete=remaining.isNotEmpty;
      _hierarchyHoles=_hierarchyIncomplete?_missingRegionPath(remaining):null;
    }
    if(_hierarchyParts.isEmpty)return false;
    if(_hierarchyIncomplete){
      SettledTiles.hierarchyPartial++;
      // Missing rectangles are disjoint. Clip their union and replay once,
      // instead of replaying the same retained display list for every hole.
      canvas.save();canvas.clipPath(_hierarchyHoles!,doAntiAlias:false);
      _paintFallback(canvas,size,core);canvas.restore();
    }else{SettledTiles.hierarchyHits++;}
    SettledTiles._paintPreviewParts(canvas,_hierarchyParts,world.topLeft);
    return true;
  }
  bool _restoreDetached() {
    if (!_keyComputed || SettledTiles._detached.isEmpty || !_needsImage) return false;
    final key = _currentKey;
    if (key == null || !SettledTiles._detached.containsKey(key)) return false;
    final painter = widget.painter;
    if (painter is AppendableTilePainter && !painter.cacheSnapshotValid) return false;

    final candidate=SettledTiles._detached[key]!;
    // A parked allocation already fits unless a later budget shrink left
    // residents over budget. Never evict visible ink during paint.
    if(SettledTiles.bytes+SettledTiles._imageBytes(candidate)-(SettledTiles._resident[this]??0)>SettledTiles.maxBytes){
      SettledTiles.admissionDeferrals++;return false;
    }
    final cached = SettledTiles._take(key)!;
    // Its exact key describes the raw pixels. Dirty holes and append overlays
    // belonged to the previous hierarchy (including before an undo).
    SettledTiles._forgetPreview(cached);
    _clearFallback();
    _dropImage(park: true);
    _image = cached;
    _imageKey = key;
    _imageResolution = _resolution;
    SettledTiles._retain(this, cached);
    SettledTiles._rememberPreview(cached, widget.previewScene, widget.worldRect);
    SettledTiles.detachedHits++;
    return true;
  }
  void _draw(Canvas canvas,Size size) {
    // The display delegate includes this bit in shouldRepaint. An overscan
    // tile crossing into view is painted even when its ink is unchanged.
    if(!widget.inPaintWindow){
      SettledTiles.offscreenPaintSkips++;
      if(_needsImage&&SettledTiles._detached.isNotEmpty)SettledTiles.offscreenRestoreSkips++;
      return;
    }
    _restoreDetached();
    final image=_image;
    final core=Offset.zero&size;
    if (image!=null) {
      SettledTiles.hits++; SettledTiles._touch(this);
      canvas.drawImageRect(image,Rect.fromLTRB(SettledTiles.gutter.toDouble(),SettledTiles.gutter.toDouble(),(image.width-SettledTiles.gutter).toDouble(),(image.height-SettledTiles.gutter).toDouble()),core,_imagePaint);
      if(_tail.isNotEmpty){canvas.save();canvas.clipRect(core,doAntiAlias:false);
      _tail.draw(canvas,size,core,_paintRegion);
      canvas.restore();}
    } else {
      SettledTiles.misses++;
      // Match Build 30's seam-free core compositing: do not clip cached
      // image draws to independently rounded physical tile edges.
      if(!_drawHierarchy(canvas,size,core)){
        SettledTiles.fullFallback++;
        canvas.save();canvas.clipRect(core,doAntiAlias:false);_paintFallback(canvas,size,core);canvas.restore();
      }
      if(_needsImage)SettledTiles._request(this);
      return;
    }
    if(_needsImage) SettledTiles._request(this);
  }
  Future<void> _bake() async {
    if (!mounted || !_needsImage || !_currentRoute) return;
    if(SettledTiles.interacting||widget.isBusy?.call()==true){SettledTiles._request(this);return;}
    final revision=_revision, resolution=_resolution, size=widget.size, epoch=SettledTiles._epoch;
    if(size.isEmpty || !size.width.isFinite || !size.height.isFinite) return;
    final w=SettledTiles.textureEdge(size.width,resolution);
    final h=SettledTiles.textureEdge(size.height,resolution);
    final region=SettledTiles.textureBounds(size,w,h);
    final painter=widget.painter;
    if(painter is AppendableTilePainter){
      if(!painter.cacheSnapshotValid)return;
      if(!_keyComputed){
        _bindKey();
        if(!_keyComputed)await _prepareKey(painter);
      }
      if(!mounted||revision!=_revision||epoch!=SettledTiles._epoch||!painter.cacheSnapshotValid||!_needsImage||!_currentRoute)return;
    }
    if(!_keyComputed){SettledTiles._request(this);return;}
    final key=_currentKey;
    if(!widget.inPaintWindow&&key!=null&&SettledTiles._detached.containsKey(key)){
      // Already prefetched. Parked ownership is sufficient until reveal.
      SettledTiles.offscreenRestoreSkips++;
      return;
    }
    if (_restoreDetached()) { _repaint.invalidate(); return; }
    if(SettledTiles.interacting||widget.isBusy?.call()==true){SettledTiles._request(this);return;}
    if(!SettledTiles._canAdmit(this,_estimatedBytes)){SettledTiles.admissionDeferrals++;SettledTiles._request(this);return;}
    if(key!=null && !SettledTiles._diskWriting && !(_image!=null && !_imageStale && _imageResolution==resolution && _tail.isNotEmpty)){
      final cached=await SettledTiles.disk.read(key,w,h,canRead:()=>mounted&&revision==_revision&&epoch==SettledTiles._epoch&&_currentRoute&&!SettledTiles.interacting&&widget.isBusy?.call()!=true);
      if(!mounted||revision!=_revision||epoch!=SettledTiles._epoch||!_needsImage||(painter is AppendableTilePainter&&!painter.cacheSnapshotValid)){cached?.dispose();return;}
      if(cached!=null&&!SettledTiles._canAdmit(this,SettledTiles._imageBytes(cached))){SettledTiles.admissionDeferrals++;cached.dispose();SettledTiles._request(this);return;}
      if(cached!=null){_clearFallback();_dropImage(park:true);_image=cached;_imageKey=key;_imageResolution=resolution;SettledTiles._retain(this,cached);SettledTiles._rememberPreview(cached,widget.previewScene,widget.worldRect);_repaint.invalidate();return;}
      if(!_currentRoute)return;
      if(SettledTiles.interacting||widget.isBusy?.call()==true){SettledTiles._request(this);return;}
    }
    final recorder=ui.PictureRecorder();
    final canvas=Canvas(recorder,Rect.fromLTWH(0,0,w.toDouble(),h.toDouble()));
    final append=_image!=null && !_imageStale && _imageResolution==resolution && _tail.isNotEmpty;
    ui.Picture? picture;
    try {
      canvas.translate(SettledTiles.gutter.toDouble(),SettledTiles.gutter.toDouble());
      canvas.scale((w-2*SettledTiles.gutter)/size.width,(h-2*SettledTiles.gutter)/size.height);
      canvas.clipRect(region,doAntiAlias:false);
      if(append) {
        _drawImage(canvas,size,_image!);
        for(final p in _tail.painters) { _paintRegion(p,canvas,size,region); }
      } else if(!_fallbackPreview&&_fallbackRevision==revision&&_fallbackSize==size&&
          _fallbackBounds?.intersect(region)==region&&_fallbackPicture!=null){
        canvas.drawPicture(_fallbackPicture!);
        for(final p in _fallbackTail.painters){_paintRegion(p,canvas,size,region);}
        SettledTiles.fallbackBakeReuses++;
      } else { _paintRegion(painter,canvas,size,region); }
      picture=recorder.endRecording();
      final image=await picture.toImage(w,h);
      if(!mounted || revision!=_revision || epoch!=SettledTiles._epoch || !_needsImage || (painter is AppendableTilePainter&&!painter.cacheSnapshotValid)) { image.dispose(); SettledTiles.discarded++; return; }
      if(!SettledTiles._canAdmit(this,SettledTiles._imageBytes(image))){SettledTiles.admissionDeferrals++;image.dispose();SettledTiles._request(this);return;}
      _clearFallback();_dropImage(park:true); _image=image; _imageResolution=resolution;_imageKey=key;
      SettledTiles._retain(this,image);SettledTiles._rememberPreview(image,widget.previewScene,widget.worldRect);
      SettledTiles.generated++; if(append) SettledTiles.incremental++;
      _repaint.invalidate();
      if(key!=null&&!SettledTiles.interacting&&widget.isBusy?.call()!=true&&(painter is! AppendableTilePainter||painter.cacheSnapshotValid)){
        _persistWhenStable(key,image,revision);
      }
    } catch (_) {
      if(mounted && revision==_revision) _failedRevision=revision;
      SettledTiles.failures++;
    } finally {
      if(recorder.isRecording) { recorder.endRecording().dispose(); }
      picture?.dispose();
    }
  }
  @override void dispose() {
    SettledTiles._tileCount(-1,widget.inPaintWindow?-1:0);
    if(_fallbackPicture!=null&&widget.gridReplaced?.call()==true)SettledTiles.zoomPictureDrops++;
    _revision++; SettledTiles._queue.remove(this);
    if(SettledTiles._queue.isEmpty) { SettledTiles._timer?.cancel(); SettledTiles._timer=null; }
    _clearFallback();_dropImage(park:true); _repaint.dispose();
    if(SettledTiles._queue.isEmpty&&SettledTiles._coarse.isNotEmpty){
      SettledTiles._request(SettledTiles._coarse.first);
    }
    super.dispose();
  }
  @override Widget build(BuildContext context) => CustomPaint(
    isComplex:true,painter:_TileDisplay(this,widget.size,_resolution,_revision,widget.inPaintWindow),size:widget.size);
}
// Record completed groups once during idle turns. The unfinished group stays
// live. Baking still paints the original commands into the guarded region.
class _TileTail {
  final painters=<CustomPainter>[];
  final _chunks=<ui.Picture>[];
  int get length=>painters.length;
  bool get isEmpty=>painters.isEmpty;
  bool get isNotEmpty=>painters.isNotEmpty;
  void add(CustomPainter p)=>painters.add(p);
  static const group=4;
  bool _tooLarge=false;
  int _bytes=0;
  bool get canCompact=>!_tooLarge&&(_chunks.length+1)*group<=length&&
      SettledTiles._deltaBytes<SettledTiles._deltaBudget;
  void clear(){
    for(final picture in _chunks){picture.dispose();}
    SettledTiles._deltaBytes-=_bytes;_bytes=0;_tooLarge=false;
    _chunks.clear();painters.clear();
  }
  bool compact(Size size,void Function(CustomPainter,Canvas,Size,Rect) paint){
    if(!canCompact)return false;
    final recorder=ui.PictureRecorder(),start=_chunks.length*group;
    final core=Offset.zero&size,target=Canvas(recorder,core);
    try {
      for(var i=start;i<start+group;i++){paint(painters[i],target,size,core);}
      final picture=recorder.endRecording(),bytes=picture.approximateBytesUsed;
      if(bytes+SettledTiles._deltaBytes>SettledTiles._deltaBudget){
        picture.dispose();_tooLarge=true;return false;
      }
      _chunks.add(picture);SettledTiles._deltaBytes+=bytes;_bytes+=bytes;
      return true;
    } finally {
      if(recorder.isRecording)recorder.endRecording().dispose();
    }
  }
  void draw(Canvas canvas,Size size,Rect core,void Function(CustomPainter,Canvas,Size,Rect) paint){
    for(final chunk in _chunks){canvas.drawPicture(chunk);}
    SettledTiles.deltaChunkDraws+=_chunks.length;
    for(var i=_chunks.length*group;i<painters.length;i++){
      paint(painters[i],canvas,size,core);SettledTiles.deltaReplays++;
    }
  }
}
class _TileRepaint extends ChangeNotifier {
  void invalidate() => notifyListeners();
}

class _TileDisplay extends CustomPainter {
  _TileDisplay(this.state,this.size,this.resolution,this.revision,this.inPaintWindow):super(repaint:state._repaint);
  final bool inPaintWindow;
  final _SettledTileState state;
  final Size size;
  final double resolution;
  final int revision;
  @override void paint(Canvas canvas,Size size) { state._draw(canvas,size); }
  @override bool shouldRepaint(covariant _TileDisplay old) => inPaintWindow!=old.inPaintWindow || revision!=old.revision || size!=old.size || resolution!=old.resolution || state!=old.state;
}
