import 'luna_glass.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'model.dart';

/// A cover is only metadata; never decode note pages or board assets here.
enum CoverStyle { journal, hardcover, spiral }
CoverStyle coverStyleOf(Json record) => switch (record['coverStyle']) {
  'hardcover' => CoverStyle.hardcover,
  'spiral' => CoverStyle.spiral,
  _ => CoverStyle.journal,
};
String coverStyleLabel(CoverStyle style, bool board) => switch (style) {
  CoverStyle.journal => board ? 'Studio portfolio' : 'Classic journal',
  CoverStyle.hardcover => board ? 'Hardcover project board' : 'Hardcover',
  CoverStyle.spiral => board ? 'Spiral sketchboard' : 'Spiral bound',
};
bool hasCustomStationeryColor(Json record) {
  final value=record['cover'];
  if(value is! int)return false;
  if(record['coverCustom'] is bool)return record['coverCustom']==true;
  // Legacy releases did not always store a custom-color flag. Preserve any
  // non-factory color; the old factory blues are the only ambiguous cases.
  final oldDefault=record['kind']=='board'?0xff647fa8:0xff224a9f;
  return value!=oldDefault;
}
Color stationeryColor(Json record,int accent)=>Color(hasCustomStationeryColor(record)?record['cover'] as int:accent);
Json stationerySettingsRecord(Json record,{required CoverStyle style,required int color,required bool custom})=>{
  ...record,'coverStyle':style.name,'coverCustom':custom,'cover':custom?color:defaultAccentColor,
};

/// All library views use this metadata-only cover. A portrait notebook and a
/// square board fit inside the same existing card constraints.
class StationeryCover extends StatelessWidget {
  const StationeryCover({super.key, required this.title, required this.color, required this.style, this.board=false, this.folder=false});
  final String title;
  final Color color;
  final CoverStyle style;
  final bool board, folder;
  bool get portfolio=>board&&!folder;
  @override Widget build(BuildContext context) => RepaintBoundary(child: FittedBox(fit: BoxFit.contain, child: SizedBox(width: portfolio?164:120, height: 164, child: CustomPaint(isComplex:true, painter: _CoverPainter(color,style,portfolio), child: Stack(children:[
    if(!portfolio) Positioned(left: 29, right: 22, top: 46, height: 49, child: _label(folder?'FOLDER':'NOTEBOOK', title)),
    if(portfolio) Positioned(left: 46, right: 44, top: 126, height: 19, child: _label(null,title)),
  ])))));
  Widget _label(String? heading, String title) => DecoratedBox(
    decoration: BoxDecoration(color: const Color(0xfff1ede2),
      borderRadius: BorderRadius.circular(heading==null?2.5:2)),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      // The label is part of fixed-size cover artwork. Measure its natural
      // text height at the available width, then scale down only if needed.
      // This accommodates font metrics, long titles and system text scaling
      // without resizing the physical cover or overflowing its title plaque.
      child: LayoutBuilder(builder: (context, constraints) => FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(width: constraints.maxWidth, child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (heading!=null) Text(heading, style: const TextStyle(fontSize:7,letterSpacing:1,color:Color(0xff736f64)), maxLines:1,overflow:TextOverflow.ellipsis),
            if (heading!=null) const SizedBox(height:3),
            Text(title,style:const TextStyle(fontSize:10.5,fontWeight:FontWeight.w600,color:Color(0xff38372f)),textAlign:TextAlign.center,maxLines:heading==null?1:2,overflow:TextOverflow.ellipsis),
            if (heading!=null) ...[const SizedBox(height:4), Container(height:.7,width:40,color:const Color(0xffc1bcb0))],
          ],
        )),
      )),
    ),
  );
}

class _CoverPainter extends CustomPainter {
  const _CoverPainter(this.color,this.style,this.portfolio);
  final Color color; final CoverStyle style; final bool portfolio;
  @override bool shouldRepaint(covariant _CoverPainter old)=>color!=old.color||style!=old.style||portfolio!=old.portfolio;
  // Generate the decorative leather grain once, not on every library repaint.
  static (Path,Path) _makeGrain(double width){
    final light=Path(),dark=Path(),rng=math.Random(46);
    for(var i=0;i<520;i++){
      final point=Offset(5+rng.nextDouble()*width,4+rng.nextDouble()*151);
      (i.isEven?light:dark).addOval(Rect.fromCircle(center:point,radius:.22+(i%4)*.065));
    }
    return (light,dark);
  }
  static final _noteGrain=_makeGrain(106),_boardGrain=_makeGrain(150);
  @override void paint(Canvas c,Size s){
    final paint=Paint();
    void rr(double x,double y,double w,double h,double radius,Color value){c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x,y,w,h),Radius.circular(radius)),paint..color=value..style=PaintingStyle.fill);}
    void line(double x,double y,double x2,double y2,Color value,[double width=.8]){c.drawLine(Offset(x,y),Offset(x2,y2),paint..color=value..strokeWidth=width..strokeCap=StrokeCap.round);}
    void dot(double x,double y,double r,Color value){c.drawCircle(Offset(x,y),r,paint..color=value..style=PaintingStyle.fill);}
    final front=Rect.fromLTWH(5,4,s.width-14,151);
    final right=front.right;
    // Warm paper edges and low, physical book shadow, as in the reference.
    rr(10,9,front.width,152,6,const Color(0x22000000));
    rr(8,7,front.width,151,5,const Color(0xffded9cc));
    for(var y=21.0;y<151;y+=6){line(right+.5,y,right+2,y,const Color(0xffc6bfb1),.4);}
    final body=RRect.fromRectAndRadius(front,const Radius.circular(5));
    c.drawRRect(body,paint..shader=LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Color.lerp(color,Colors.white,.12)!,color,Color.lerp(color,Colors.black,.14)!]).createShader(front));paint.shader=null;
    c.save();c.clipRRect(body);
    final grain=portfolio?_boardGrain:_noteGrain;
    c.drawPath(grain.$1,paint..color=const Color(0x10ffffff)..style=PaintingStyle.fill);
    c.drawPath(grain.$2,paint..color=const Color(0x12000000));
    if(style==CoverStyle.journal){
      const stitch=Color(0xa0e7e3d8);
      final stitchRight=right-18;
      for(var x=13.0;x<stitchRight-1;x+=5){line(x,12,x+2,12,stitch);line(x,147,x+2,147,stitch);}
      for(var y=14.0;y<146;y+=5){line(13,y,13,y+2,stitch);line(stitchRight,y,stitchRight,y+2,stitch);}
      rr(right-12,4,7,151,1,Color.lerp(color,Colors.black,.61)!);
      line(right-11.5,5,right-11.5,154,const Color(0x26ffffff),.6);
    }else if(style==CoverStyle.hardcover){rr(5,4,12,151,3,Color.lerp(color,Colors.black,.27)!);line(19,6,19,153,const Color(0x38ffffff),.9);}
    c.restore();
    if(style==CoverStyle.spiral){
      if(portfolio){for(var x=15.0;x<right-2;x+=11){dot(x,10,2.3,const Color(0xff3e4143));c.drawArc(Rect.fromLTWH(x-3,0,6,11),math.pi,math.pi*1.75,false,paint..color=const Color(0xffc5c9ca)..style=PaintingStyle.stroke..strokeWidth=2.2);}}
      else{for(var y=15.0;y<151;y+=12){dot(10,y,2.4,const Color(0xff3e4143));c.drawArc(Rect.fromLTWH(0,y-3,13,6),0,math.pi*1.8,false,paint..color=const Color(0xffc5c9ca)..style=PaintingStyle.stroke..strokeWidth=2.2);}}
      paint.style=PaintingStyle.fill;
    }
    if(portfolio){
      // Static artwork only. No board contents, image decoding, thumbnails,
      // canvas captures or revision-dependent preview jobs in the library.
      rr(27,28,111,87,2,const Color(0x30000000));rr(26,26,111,87,2,const Color(0xffd4b99a));
      c.save();c.translate(51,54);c.rotate(-.12);rr(-17,-18,34,34,1,const Color(0xffead28a));for(var y=-8.0;y<10;y+=7){line(-10,y,y==6?3:11,y,const Color(0xff9a895c));}dot(0,-16,2.3,const Color(0xffb76f5c));c.restore();
      c.save();c.translate(104,53);c.rotate(.09);rr(-19,-20,38,39,1,const Color(0xfffaf7ef));rr(-15,-16,30,27,0,const Color(0xffa7b3b8));c.drawPath(Path()..moveTo(-15,10)..lineTo(-4,-4)..lineTo(4,5)..lineTo(10,-2)..lineTo(15,10)..close(),paint..color=const Color(0xff607b70)..style=PaintingStyle.fill);dot(0,-19,2.3,const Color(0xff75838d));c.restore();
      // Curved dashed connector, then the green note card below.
      for(var i=0;i<8;i++){final t=i/8;final a=t+.055;line(54+34*t,72+13*(1-math.pow(1-t,2).toDouble()),54+34*a,72+13*(1-math.pow(1-a,2).toDouble()),const Color(0xff89785f),.85);}
      rr(67,86,48,19,2,const Color(0xffb9cab5));line(76,93,105,93,const Color(0xff7a8d73));line(76,98,97,98,const Color(0xff7a8d73));
    }
  }
}

Future<({CoverStyle style,int color,bool custom})?> showStationerySettings(BuildContext context,{required Json record,required int accent,required List<int> palette}) {
  var style=coverStyleOf(record), color=stationeryColor(record,accent).toARGB32();
  var custom=hasCustomStationeryColor(record);
  final board=record['kind']=='board',folder=record['boardFolder']==true;
  return showDialog<({CoverStyle style,int color,bool custom})>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh)=>LunaAlertDialog(title:const Text('Customize cover'),content:SizedBox(width:350,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
    SizedBox(height:154,child:StationeryCover(title:titleOf(record),color:Color(color),style:style,board:board,folder:folder)),
    const SizedBox(height:12),
    for(final option in CoverStyle.values) ListTile(dense:true,contentPadding:EdgeInsets.zero,title:Text(coverStyleLabel(option,board&&!folder)),trailing:Icon(style==option?Icons.check_circle:Icons.radio_button_unchecked),onTap:()=>refresh(()=>style=option)),
    const Divider(), const Align(alignment:Alignment.centerLeft,child:Text('Cover color')),
    ListTile(dense:true,contentPadding:EdgeInsets.zero,leading:CircleAvatar(radius:17,backgroundColor:Color(accent)),title:const Text('Follow app accent'),trailing:Icon(!custom?Icons.check_circle:Icons.radio_button_unchecked),onTap:()=>refresh((){custom=false;color=accent;})),
    const SizedBox(height:8),
    Wrap(spacing:8,runSpacing:8,children:[for(final value in {defaultAccentColor,...palette,color}) Tooltip(message:value==defaultAccentColor?'Yellow':'Cover color',child:InkWell(key:ValueKey(value),borderRadius:BorderRadius.circular(24),onTap:()=>refresh((){custom=true;color=value;}),child:CircleAvatar(radius:19,backgroundColor:Color(value),child:custom&&color==value?Icon(Icons.check,color:Color(value).computeLuminance()>.45?Colors.black:Colors.white):null)))]),
  ]))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,(style:style,color:color,custom:custom)),child:const Text('Apply'))])));
}
