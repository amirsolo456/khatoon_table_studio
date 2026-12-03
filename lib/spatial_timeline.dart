import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'spatial_caption.dart';

/// Separate speech and environment lanes. Splitting a region never splits
/// or rewrites the underlying speech cues.
class SpatialTimeline extends StatefulWidget {
 final SpatialTrack track;
 final double duration;
 final ValueListenable<double> clock;
 final int selected;
 final bool disabled;
 final ValueChanged<int> onSelect,onEdit;
 final ValueChanged<double> onSeek;
 const SpatialTimeline({super.key,required this.track,required this.duration,required this.clock,required this.selected,required this.disabled,required this.onSelect,required this.onEdit,required this.onSeek});
 @override State<SpatialTimeline> createState()=>_SpatialTimelineState();
}
class _SpatialTimelineState extends State<SpatialTimeline>{
 final scroll=ScrollController();
 double zoom=1,viewport=200,scale=50;
 bool follow=true;
 @override void initState(){super.initState();widget.clock.addListener(followClock);}
 @override void didUpdateWidget(covariant SpatialTimeline old){super.didUpdateWidget(old);if(old.clock!=widget.clock){old.clock.removeListener(followClock);widget.clock.addListener(followClock);}}
 @override void dispose(){widget.clock.removeListener(followClock);scroll.dispose();super.dispose();}
 void followClock(){
  if(!follow||!scroll.hasClients||!scroll.position.hasContentDimensions)return;
  final x=widget.clock.value*scale;
  if(x<scroll.offset||x>scroll.offset+viewport-8)scroll.jumpTo((x-viewport*.3).clamp(0.0,scroll.position.maxScrollExtent).toDouble());
 }
 void seek(double x){if(!widget.disabled)widget.onSeek((x/scale).clamp(0.0,widget.duration).toDouble());}
 @override Widget build(BuildContext context){
  return Directionality(textDirection:TextDirection.ltr,child:Container(
   decoration:BoxDecoration(color:const Color(0xff171c27),borderRadius:BorderRadius.circular(9)),clipBehavior:Clip.antiAlias,
   child:Column(children:[
    SizedBox(height:34,child:Row(children:[
     const SizedBox(width:8),const Text('زیرنویس',style:TextStyle(color:Colors.white,fontSize:12)),
     const Spacer(),IconButton(tooltip:'دنبال کردن زمان',onPressed:()=>setState(()=>follow=!follow),icon:Icon(Icons.my_location,color:follow?Colors.tealAccent:Colors.white54,size:17)),
     IconButton(tooltip:'کوچک‌نمایی زمان',onPressed:()=>setState(()=>zoom=math.max(.5,zoom/1.5)),icon:const Icon(Icons.remove,color:Colors.white,size:18)),
     IconButton(tooltip:'بزرگ‌نمایی زمان',onPressed:()=>setState(()=>zoom=math.min(24.0,zoom*1.5)),icon:const Icon(Icons.add,color:Colors.white,size:18)),
    ])),
    Expanded(child:LayoutBuilder(builder:(ctx,b){
     const labelWidth=68.0,ruler=30.0,lane=43.0;
     viewport=math.max(1.0,b.maxWidth-labelWidth);
     scale=math.max(viewport/math.max(.001,widget.duration),48*zoom);
     final width=math.max(viewport,widget.duration*scale),height=ruler+3*lane;
     return SingleChildScrollView(child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
      SizedBox(width:labelWidth,child:Column(children:[
       const SizedBox(height:ruler,child:Center(child:Text('زمان',style:TextStyle(color:Colors.white70,fontSize:11)))),
       for(final text in ['کل زیرنویس','محیط','گفتار'])Container(height:lane,alignment:Alignment.center,margin:const EdgeInsets.only(bottom:0),decoration:const BoxDecoration(border:Border(bottom:BorderSide(color:Colors.white12))),child:Text(text,style:const TextStyle(color:Colors.white70,fontSize:11))),
      ])),
      SizedBox(width:viewport,child:SingleChildScrollView(controller:scroll,scrollDirection:Axis.horizontal,child:SizedBox(width:width,height:height,child:Stack(children:[
       Positioned.fill(child:CustomPaint(painter:_CaptionRuler(scale,widget.duration))),
       Positioned(left:0,right:0,top:0,height:ruler,child:GestureDetector(behavior:HitTestBehavior.opaque,onTapDown:widget.disabled?null:(e)=>seek(e.localPosition.dx))),
       Positioned(left:0,top:ruler+4,width:widget.duration*scale,height:lane-8,child:GestureDetector(onTapDown:(e)=>seek(e.localPosition.dx),child:Container(alignment:Alignment.centerLeft,padding:const EdgeInsets.symmetric(horizontal:6),decoration:BoxDecoration(color:const Color(0xff087e83),borderRadius:BorderRadius.circular(4)),child:const Text('کل زیرنویس',style:TextStyle(color:Colors.white,fontSize:11))))),
       for(var i=0;i<widget.track.regions.length;i++)Positioned(
        left:widget.track.regions[i].start*scale,top:ruler+lane+3,width:math.max(1.0,(widget.track.regions[i].end-widget.track.regions[i].start)*scale),height:lane-6,
        child:GestureDetector(onTap:widget.disabled?null:()=>widget.onSelect(i),onDoubleTap:widget.disabled?null:()=>widget.onEdit(i),child:Container(
         clipBehavior:Clip.hardEdge,alignment:Alignment.centerLeft,padding:const EdgeInsets.symmetric(horizontal:4),
         decoration:BoxDecoration(color:const Color(0xffb67d29),border:Border.all(color:widget.selected==i?Colors.white:const Color(0xff171c27),width:widget.selected==i?2:1),borderRadius:BorderRadius.circular(4)),
         child:Text((i+1).toString()+' • '+(surfaceLabels[widget.track.regions[i].placement?.type]??'پیش‌فرض'),maxLines:1,overflow:TextOverflow.clip,style:const TextStyle(color:Colors.white,fontSize:11)),
        ))),
       for(final cue in widget.track.cues)Positioned(left:cue.start*scale,top:ruler+2*lane+4,width:math.max(1.0,(cue.end-cue.start)*scale),height:lane-8,child:GestureDetector(onTap:()=>seek(cue.start*scale),child:Container(clipBehavior:Clip.hardEdge,padding:const EdgeInsets.symmetric(horizontal:3),alignment:Alignment.centerLeft,decoration:BoxDecoration(color:const Color(0xff3569a5),border:Border.all(color:const Color(0xff171c27)),borderRadius:BorderRadius.circular(3)),child:Text(cue.text,maxLines:1,overflow:TextOverflow.clip,style:const TextStyle(color:Colors.white,fontSize:11))))),
       ValueListenableBuilder<double>(valueListenable:widget.clock,builder:(_,t,__)=>Positioned(left:(t*scale).clamp(0.0,math.max(0.0,width-2)).toDouble(),top:0,bottom:0,width:2,child:const IgnorePointer(child:ColoredBox(color:Color(0xffff6d79))))),
      ])))),
     ]));
    })),
    const Padding(padding:EdgeInsets.all(5),child:Text('خط زمان را جابه‌جا کنید • تقسیم در زمان فعلی • دوبار لمس بخش برای محیط',textDirection:TextDirection.rtl,style:TextStyle(color:Colors.white60,fontSize:10))),
   ])));
 }
}
class _CaptionRuler extends CustomPainter{
 final double scale,duration;_CaptionRuler(this.scale,this.duration);
 @override void paint(Canvas canvas,Size size){
  final line=Paint()..color=Colors.white24..strokeWidth=1;
  for(final y in [30.0,73.0,116.0,159.0])canvas.drawLine(Offset(0,y),Offset(size.width,y),line);
  double step=1;while(step*scale<48)step*=2;while(step*scale>140)step/=2;
  final count=math.min(10000,(duration/step).ceil());
  for(var i=0;i<=count;i++){final t=i*step,x=t*scale;if(x>size.width)break;
   canvas.drawLine(Offset(x,20),Offset(x,30),line);
   final p=TextPainter(text:TextSpan(text:t.toStringAsFixed(step<1?1:0)+'s',style:const TextStyle(color:Colors.white70,fontSize:10)),textDirection:TextDirection.ltr)..layout();p.paint(canvas,Offset(x+2,3));p.dispose();
  }
 }
 @override bool shouldRepaint(covariant _CaptionRuler old)=>old.scale!=scale||old.duration!=duration;
}
