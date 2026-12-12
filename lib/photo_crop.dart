import 'luna_glass.dart';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

/// Optional crop before inserting a photo. Decode only once, keep the source
/// bytes unchanged unless the user explicitly applies the crop.
Future<Uint8List?> cropPhoto(BuildContext context,Uint8List bytes) async {
  final codec=await ui.instantiateImageCodec(bytes);
  late ui.Image image;
  try{image=(await codec.getNextFrame()).image;}finally{codec.dispose();}
  try{
    if(!context.mounted)return null;
    var x=const RangeValues(0,1),y=const RangeValues(0,1);
    final crop=await showDialog<Rect>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,update)=>LunaAlertDialog(
      title:const Text('Crop photo'),content:SizedBox(width:440,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        AspectRatio(aspectRatio:(image.width/image.height).clamp(.6,2.0).toDouble(),child:CustomPaint(painter:_CropPreview(image,Rect.fromLTRB(x.start,y.start,x.end,y.end)))),
        const Text('Left / right'),RangeSlider(values:x,onChanged:(v){if(v.end-v.start>=.05)update(()=>x=v);}),
        const Text('Top / bottom'),RangeSlider(values:y,onChanged:(v){if(v.end-v.start>=.05)update(()=>y=v);}),
        TextButton(onPressed:()=>update((){x=const RangeValues(0,1);y=const RangeValues(0,1);}),child:const Text('Reset crop')),
      ]))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),TextButton(onPressed:()=>Navigator.pop(ctx,const Rect.fromLTWH(0,0,1,1)),child:const Text('Use full photo')),FilledButton(onPressed:()=>Navigator.pop(ctx,Rect.fromLTRB(x.start,y.start,x.end,y.end)),child:const Text('Apply crop'))])));
    if(crop==null)return null;if(crop==const Rect.fromLTWH(0,0,1,1))return bytes;
    final source=Rect.fromLTRB((crop.left*image.width).floorToDouble(),(crop.top*image.height).floorToDouble(),(crop.right*image.width).ceilToDouble(),(crop.bottom*image.height).ceilToDouble());
    final scale=math.min(1.0,1800/math.max(source.width,source.height));
    final width=math.max(1,(source.width*scale).round()),height=math.max(1,(source.height*scale).round());
    final recorder=ui.PictureRecorder(),canvas=Canvas(recorder);
    canvas.drawImageRect(image,source,Rect.fromLTWH(0,0,width.toDouble(),height.toDouble()),Paint()..filterQuality=FilterQuality.high);
    final picture=recorder.endRecording();try{final result=await picture.toImage(width,height);try{final data=await result.toByteData(format:ui.ImageByteFormat.png);if(data==null)throw StateError('Could not encode crop');return data.buffer.asUint8List(data.offsetInBytes,data.lengthInBytes);}finally{result.dispose();}}finally{picture.dispose();}
  }finally{image.dispose();}
}
class _CropPreview extends CustomPainter{
  _CropPreview(this.image,this.crop);final ui.Image image;final Rect crop;
  @override void paint(Canvas canvas,Size size){final fit=applyBoxFit(BoxFit.contain,Size(image.width.toDouble(),image.height.toDouble()),size);final dst=Alignment.center.inscribe(fit.destination,Offset.zero&size);canvas.drawImageRect(image,Rect.fromLTWH(0,0,image.width.toDouble(),image.height.toDouble()),dst,Paint());final r=Rect.fromLTRB(dst.left+crop.left*dst.width,dst.top+crop.top*dst.height,dst.left+crop.right*dst.width,dst.top+crop.bottom*dst.height);final mask=Path()..fillType=PathFillType.evenOdd..addRect(dst)..addRect(r);canvas.drawPath(mask,Paint()..color=Colors.black54);canvas.drawRect(r,Paint()..color=Colors.white..strokeWidth=2..style=PaintingStyle.stroke);}
  @override bool shouldRepaint(covariant _CropPreview old)=>image!=old.image||crop!=old.crop;
}
