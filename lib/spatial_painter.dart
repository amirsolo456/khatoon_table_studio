import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'spatial_caption.dart';
import 'persian_fonts.dart';

void drawSpatialCaption(Canvas canvas,Size size,SpatialTrack track,SpatialCue? cue,{bool outline=false,double? time}){
  if(cue==null||cue.text.trim().isEmpty||size.isEmpty)return;
  final region=time==null?null:track.regionAt(time);
  final p=region?.placement??cue.placement??track.placement,q=p.quad;
  final opacity=region?.opacity??track.opacity;
  if(opacity<=0)return;
  double length(int i,int j)=>math.sqrt(math.pow((q[i]-q[j])*size.width,2)+math.pow((q[i+1]-q[j+1])*size.height,2));
  final w=math.max(1.0,(length(0,2)+length(6,4))/2),h=math.max(1.0,(length(0,6)+length(2,4))/2);
  final mat=p.transform(size.width,size.height,w,h);
  if(mat==null)return;
  canvas.save();canvas.clipRect(Offset.zero&size);canvas.transform(mat);
  final rect=Rect.fromLTWH(0,0,w,h);
  final style=region?.style??track.style,texture=style=='spray'||style=='chalk';
  final a=(255*opacity*(style=='spray' ? .84 : style=='chalk' ? .88 : 1)).round().clamp(0,255).toInt();
  final color=Color(region?.color??track.color).withAlpha(a);
  final family=persianFont(region?.font??track.font);
  final tp=TextPainter(textDirection:TextDirection.rtl,textAlign:TextAlign.center,maxLines:2,ellipsis:'…');
  var fontSize=h*.68;
  for(var i=0;i<24;i++){
    tp.text=TextSpan(text:cue.text,style:TextStyle(color:color,fontFamily:family.id,fontWeight:FontWeight.w700,
      fontVariations:family.variable?const [ui.FontVariation('wght',700)]:null,fontSize:fontSize,
      shadows:style=='shadow'||style=='clean'?[Shadow(color:Colors.black.withAlpha((a*.65).round()),offset:Offset(0,fontSize*.035),blurRadius:fontSize*.08)]:null));
    tp.layout(maxWidth:w*.94);
    if((!tp.didExceedMaxLines&&tp.height<=h*.95)||i==23)break;
    fontSize*=.88;
  }
  canvas.clipRect(rect);
  if(texture)canvas.saveLayer(rect,Paint());
  tp.paint(canvas,Offset((w-tp.width)/2,(h-tp.height)/2));
  if(texture){
    var seed=342;
    double random(){seed=(1664525*seed+1013904223)&0xffffffff;return seed/4294967296.0;}
    final erase=Paint()..blendMode=BlendMode.dstOut..color=Color.fromARGB(style=='spray'?95:75,0,0,0);
    final count=style=='spray'?180:100;
    for(var i=0;i<count;i++){
      canvas.drawCircle(Offset(random()*w,random()*h),math.max(.15,h*(.003+random()*.009)),erase);
    }
    canvas.restore();
  }
  if(outline)canvas.drawRect(rect,Paint()..style=PaintingStyle.stroke..strokeWidth=1..color=const Color(0xff00e5c4));
  tp.dispose();canvas.restore();
}
class SpatialPreviewPainter extends CustomPainter{
  final SpatialTrack track;final SpatialCue cue;
  SpatialPreviewPainter(this.track,this.cue);
  @override void paint(Canvas canvas,Size size)=>drawSpatialCaption(canvas,size,track,cue,outline:true);
  @override bool shouldRepaint(covariant SpatialPreviewPainter oldDelegate)=>true;
}
