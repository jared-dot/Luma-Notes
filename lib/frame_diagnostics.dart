import 'dart:ui' as ui;

/// Use the engine monotonic vsync timestamp instead of platform frame numbers.
/// Batched timings may arrive after recording stops; filter by their original
/// timestamps, not arrival time. No work is recorded before the first marker.
class FrameCaptureWindow {
  int? _start,_end;
  void reset(){_start=null;_end=null;}
  void begin(int micros){_start=micros;_end=null;}
  void end(int micros){_end=micros;}
  bool accepts(ui.FrameTiming timing){
    final start=_start;if(start==null)return false;
    final timestamp=timing.timestampInMicroseconds(ui.FramePhase.vsyncStart);
    return timestamp>=start&&(_end==null||timestamp<=_end!)&&timing.buildDuration.inMicroseconds>=0&&timing.rasterDuration.inMicroseconds>=0&&timing.totalSpan.inMicroseconds>=0;
  }
}

/// Framework frame callbacks are not swap-chain presentation events. Keep a
/// separate bounded series of active-frame intervals; idle gaps are excluded.
class FrameworkCadence {
  int? _last;
  final intervals=<double>[];
  int callbacks=0;
  void reset(){_last=null;intervals.clear();callbacks=0;}
  void add(int micros){
    callbacks++;final previous=_last;_last=micros;
    if(previous==null)return;
    final elapsed=(micros-previous)/1000;
    if(elapsed<=0||elapsed>250)return;
    intervals.add(elapsed);if(intervals.length>600)intervals.removeAt(0);
  }
  double? get medianMs {if(intervals.isEmpty)return null;final copy=List<double>.of(intervals)..sort();return copy[copy.length~/2];}
}
