import 'dart:ui' as ui;
import 'package:flutter/material.dart';

class GlassSettings extends ThemeExtension<GlassSettings> {
  const GlassSettings(this.blur, this.opacity, {this.reduceMotion = false,
    this.liquid = false});
  final double blur, opacity;
  final bool reduceMotion, liquid;
  double get sigma => blur.isFinite ? blur.clamp(0.0, 40.0).toDouble() : 18;
  double get alpha => opacity.isFinite
      ? opacity.clamp(liquid ? .32 : .45, 1.0).toDouble() : .55;
  @override GlassSettings copyWith({double? blur, double? opacity,
    bool? reduceMotion, bool? liquid}) => GlassSettings(blur ?? this.blur,
      opacity ?? this.opacity, reduceMotion: reduceMotion ?? this.reduceMotion,
      liquid: liquid ?? this.liquid);
  @override GlassSettings lerp(covariant GlassSettings? other, double t) =>
      other == null ? this : GlassSettings(ui.lerpDouble(blur, other.blur, t)!,
        ui.lerpDouble(opacity, other.opacity, t)!,
        reduceMotion: t < .5 ? reduceMotion : other.reduceMotion,
        liquid: t < .5 ? liquid : other.liquid);
  static GlassSettings of(BuildContext context) => Theme.of(context)
      .extension<GlassSettings>() ?? const GlassSettings(18,.55);
}

/// Bounded real backdrop blur with optical-looking highlights. This is a
/// Flutter approximation, not Apple's proprietary refractive material.
class Pill extends StatelessWidget {
  const Pill({super.key, required this.child, this.radius=28,
    this.padding=const EdgeInsets.symmetric(horizontal:4,vertical:2),
    this.tint, this.settings});
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final Color? tint;
  final GlassSettings? settings;
  static final _filters=<double,ui.ImageFilter>{};
  static ui.ImageFilter _blur(double sigma){
    final cached=_filters[sigma];if(cached!=null)return cached;
    if(_filters.length>=16)_filters.remove(_filters.keys.first);
    return _filters[sigma]=ui.ImageFilter.blur(sigmaX:sigma,sigmaY:sigma);
  }
  @override Widget build(BuildContext context) {
    final g=settings??GlassSettings.of(context);
    final dark=Theme.of(context).brightness==Brightness.dark;
    final r=BorderRadius.circular(radius);
    final base=tint??Theme.of(context).colorScheme.surfaceContainerHigh;
    final alpha=tint!=null ? g.alpha.clamp(.78,1.0).toDouble() : g.alpha;
    final optical=g.liquid&&alpha<1;
    final fill=base.withValues(alpha:alpha);
    final content=DecoratedBox(decoration:BoxDecoration(
      borderRadius:r,color:optical?null:fill,
      gradient:optical?LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,
        colors:[Color.alphaBlend(Colors.white.withValues(alpha:dark ? .11 : .27),fill),fill,
          Color.alphaBlend(Colors.black.withValues(alpha:dark ? .10 : .04),fill)],stops:const [0,.48,1]):null,
      border:Border.all(color:optical?Colors.white.withValues(alpha:dark ? .30 : .66):
        Theme.of(context).colorScheme.outlineVariant.withValues(alpha:.35))),
      child:Padding(padding:padding,child:child));
    return DecoratedBox(decoration:BoxDecoration(borderRadius:r,boxShadow:[
      BoxShadow(color:Colors.black.withValues(alpha:dark ? .22 : .10),
        blurRadius:optical?16:12,offset:const Offset(0,3))]),
      child:ClipRRect(borderRadius:r,child:g.sigma>0&&alpha<1
        ?BackdropFilter(filter:_blur(g.sigma),child:content)
        :content));
  }
}

/// Native Material hit testing, focus, keyboard activation and semantics;
/// no layout animation or blur animation during a press.
class LunaCreateButton extends StatefulWidget {
  const LunaCreateButton({super.key,required this.color,required this.onPressed,this.size=56,this.tooltip='Create note or board'});
  final Color color;
  final VoidCallback onPressed;
  final double size;final String tooltip;
  @override State<LunaCreateButton> createState()=>_LunaCreateButtonState();
}
class _LunaCreateButtonState extends State<LunaCreateButton> {
  bool pressed=false;
  @override Widget build(BuildContext context) {
    final g=GlassSettings.of(context);
    final foreground=widget.color.computeLuminance()>.18?Colors.black87:Colors.white;
    return AnimatedScale(scale:pressed ? .94 : 1.0,
      duration:g.reduceMotion||MediaQuery.of(context).disableAnimations?Duration.zero:const Duration(milliseconds:180),
      curve:pressed?Curves.easeOutCubic:Curves.easeOutBack,
      child:SizedBox.square(dimension:widget.size,child:Pill(radius:widget.size/2,padding:EdgeInsets.zero,
        tint:widget.color,child:Material(type:MaterialType.transparency,
          child:InkWell(customBorder:const CircleBorder(),
            onHighlightChanged:(value)=>setState(()=>pressed=value),
            onTap:widget.onPressed,child:Tooltip(message:widget.tooltip,
              child:Icon(Icons.add,size:28,color:foreground)))))));
  }
}

/// A clipped, stable-width panel. Implicit animation retargets from its current
/// interpolated width rather than restarting when the user reverses direction.
class LunaAnimatedSidebar extends StatelessWidget {
  const LunaAnimatedSidebar({super.key,required this.open,required this.width,
    required this.child,this.collapsedWidth=0,this.resizing=false});
  final bool open,resizing;
  final double width,collapsedWidth;
  final Widget child;
  @override Widget build(BuildContext context){
    final reduced=GlassSettings.of(context).reduceMotion||MediaQuery.of(context).disableAnimations;
    final hidden=!open&&collapsedWidth==0;
    return AnimatedContainer(duration:reduced||resizing?Duration.zero:const Duration(milliseconds:300),
      curve:Curves.easeInOutCubic,width:open?width:collapsedWidth,
      decoration:const BoxDecoration(),clipBehavior:Clip.hardEdge,
      child:IgnorePointer(ignoring:hidden,child:ExcludeFocus(excluding:hidden,
        child:ExcludeSemantics(excluding:hidden,child:OverflowBox(
          alignment:Alignment.centerLeft,minWidth:width,maxWidth:width,
          child:Material(type:MaterialType.transparency,child:child))))));
  }
}

/// Shared inset navigation material. True black is intentionally opaque in
/// AMOLED mode, so blur cannot reveal a lighter surface beneath the pane.
class LunaFloatingPane extends StatelessWidget {
  const LunaFloatingPane({super.key,required this.child,this.inset=const EdgeInsets.fromLTRB(8,8,4,8)});
  final Widget child;
  final EdgeInsets inset;
  @override Widget build(BuildContext context){
    final theme=Theme.of(context),g=GlassSettings.of(context);
    final black=theme.brightness==Brightness.dark&&theme.scaffoldBackgroundColor==Colors.black;
    return Padding(padding:inset,child:Pill(radius:22,padding:const EdgeInsets.all(3),
      settings:black?g.copyWith(blur:0,opacity:1,liquid:false):g,
      tint:black?Colors.black:null,
      child:Material(type:MaterialType.transparency,child:child)));
  }
}

/// Width is calculated from the stable expanded viewport, not animation ticks.
int lunaGalleryColumns(double width,double maxExtent,double gap){
  if(!width.isFinite||width<=0)return 1;
  return ((width+gap)/(maxExtent+gap)).ceil().clamp(1,12).toInt();
}

double lunaBlurPercent(double sigma)=>sigma.clamp(0.0,40.0).toDouble()*2.5;
double lunaBlurRadius(double percent)=>percent.clamp(0.0,100.0).toDouble()*.4;
double lunaTransparencyPercent(double opacity,bool liquid)=>
  (1-opacity.clamp(liquid ? .32 : .45,1.0).toDouble())/(liquid ? .68 : .55)*100;
double lunaOpacity(double percent,bool liquid)=>1-percent.clamp(0.0,100.0).toDouble()/100*(liquid ? .68 : .55);

Color lunaWorkspaceBackground(BuildContext context){
  final theme=Theme.of(context);
  if(theme.brightness==Brightness.dark)return theme.scaffoldBackgroundColor;
  return const Color(0xffefeff2);
}

/// On Windows the entire row (including the switch graphic) is one native
/// Flutter tap/keyboard target. No thumb drag is required to activate it.
class LunaSettingSwitch extends StatelessWidget {
  const LunaSettingSwitch({super.key,required this.title,this.subtitle,this.dense=false,required this.value,required this.onChanged,this.desktop=false});
  final Widget title;final Widget? subtitle;final bool dense,value,desktop;final ValueChanged<bool>? onChanged;
  @override Widget build(BuildContext context){
    if(!desktop)return SwitchListTile(dense:dense,title:title,subtitle:subtitle,value:value,onChanged:onChanged);
    return Semantics(toggled:value,enabled:onChanged!=null,child:ListTile(dense:dense,title:title,subtitle:subtitle,enabled:onChanged!=null,onTap:onChanged==null?null:()=>onChanged!(!value),trailing:ExcludeSemantics(child:ExcludeFocus(child:IgnorePointer(child:Switch(value:value,onChanged:onChanged))))));
  }
}
