import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'attachment_layout.dart';
import 'clipboard_tables.dart';
import 'model.dart';
import 'page_flow.dart';
import 'spatial_editor.dart';

/// Compute without the current page's clipping/fit constraints. Measured
/// frames can increase (never decrease) the model-derived safe minimum.
/// Unknown/oversize content is handled conservatively by the caller.
double minimumLongPaperHeight(Map page, TextStyle style, TextDirection direction,
    {Map<String, Rect> measured = const {}, int orderedSeed=0, bool continuesParagraph=false}) {
  final width=(page['paperWidth'] as num? ?? defaultDocumentPaperWidth).toDouble();
  final current=(page['height'] as num? ?? letterPageHeight(width)).toDouble();
  if(page['pdfBackground']!=null)return current;
  final inner=math.max(40.0,width-30);
  final delta=page['delta'] as List? ?? const [{'insert':'\n'}];
  double bottom=letterPageHeight(width);
  for(final stroke in page['ink'] as List? ?? const []){
    final pad=math.max(2.0,(stroke['width'] as num? ?? 2.5).toDouble()*2+2);
    for(final p in stroke['points'] as List? ?? const []){
      if(p is List&&p.length>=2&&p[1] is num&&(p[1] as num).isFinite){bottom=math.max(bottom,(p[1] as num).toDouble()+pad+15);}
    }
  }
  final objects=spatialObjects(page,delta);
  final data=<String,({Map item,String kind})>{};
  for(final kind in attachmentKinds){for(final item in page[kind] as List? ?? const []){if(item is Map&&item['id'] is String){data[item['id'] as String]=(item:item,kind:kind);}}}
  final obstacles=<Rect>[];
  final base=SpatialTextLayout(delta,style,direction,orderedSeed:orderedSeed,continuesParagraph:continuesParagraph);
  try{
    final limit=math.max(16000.0,current+1000);
    base.layout(inner,const [],maxHeight:limit);
    for(final o in [...objects.where((o)=>!o.flowAnchored),...objects.where((o)=>o.flowAnchored)]){
      final entry=data[o.id];if(entry==null)continue;
      var estimate=estimatedFrame(entry.item,entry.kind,inner);
      if(entry.kind=='tables')estimate=Size(estimate.width,math.max(estimate.height,_tableHeight(entry.item,estimate.width,style,direction)));
      final factor=math.min(1.0,inner/math.max(1.0,estimate.width));
      final actual=measured[o.id];
      final frame=Size(math.min(inner,math.max(estimate.width*factor,actual?.width??0.0)),math.max(estimate.height*factor,actual?.height??0.0));
      final r=o.flowAnchored?flowFrameRect(delta,o.anchor,frame,inner,limit,obstacles,style,direction,x:o.x,orderedSeed:orderedSeed,continuesParagraph:continuesParagraph):spatialPlace(inner,frame,Offset(o.x*math.max(0.0,inner-frame.width),o.y??base.anchorY(o.anchor)),obstacles);
      obstacles.add(r);
      bottom=math.max(bottom,math.max(r.bottom,actual?.bottom??0.0)+30);
    }
    // Orphaned legacy objects must not become clipped by a shrink operation.
    for(final e in data.entries){if(!objects.any((o)=>o.id==e.key)){final r=measured[e.key];if(r!=null){bottom=math.max(bottom,r.bottom+30);}else{return math.max(current,bottom);}}}
    base.layout(inner,obstacles,maxHeight:limit);
    if(base.overflowOffset!=null)return math.max(current,limit+30);
    bottom=math.max(bottom,base.height+30);
    return bottom.ceilToDouble();
  } finally {base.dispose();}
}

double boundedLongPaperHeight(double requested,double minimum,double previous){
  if(!requested.isFinite||!minimum.isFinite)return previous;
  // Do not force a pre-existing oversized page into the ordinary growth cap.
  return requested.clamp(minimum,math.max(minimum,math.max(16000.0,previous))).toDouble();
}

// Lazy tables and text boxes may be taller than their stored minimum row size.
// Use their rich cell spans plus conservative input decoration/margins.
double _tableHeight(Map item,double width,TextStyle style,TextDirection direction){
  final rows=item['rows'] as List? ?? const [];
  if(rows.isEmpty)return (item['h'] as num? ?? 140).toDouble()+2;
  final columns=rows.whereType<List>().fold<int>(1,(n,r)=>math.max(n,r.length));
  final cellWidth=math.max(1.0,(width-2)/columns-16);
  final minRow=((item['h'] as num? ?? 140)/rows.length).clamp(35.0,300.0).toDouble();
  var height=2.0;
  for(var r=0;r<rows.length;r++){
    final row=rows[r];if(row is! List)continue;var rowHeight=minRow;
    for(var c=0;c<row.length;c++){
      final format=cellFormatting(item,r,c);
      final text=row[c]?.toString()??'';
      final painter=TextPainter(text:styledCellSpan(text.isEmpty?' ':text,format,base:style.merge(clipboardCellStyle(format))),textDirection:direction,textAlign:clipboardCellAlign(format))..layout(maxWidth:cellWidth);
      try{rowHeight=math.max(rowHeight,painter.height+32);}finally{painter.dispose();}
    }
    height+=rowHeight;
  }
  return height;
}

/// Logical pixels per second, bounded even if pointer is outside viewport.
double paperResizeEdgeVelocity(double y,double top,double bottom){
  final band=math.min(64.0,(bottom-top)/3);if(band<=0)return 0;
  if(y<top+band)return -720*((top+band-y)/band).clamp(0.0,1.0).toDouble();
  if(y>bottom-band)return 720*((y-bottom+band)/band).clamp(0.0,1.0).toDouble();
  return 0;
}
