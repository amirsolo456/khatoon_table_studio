import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'table_model.dart';

class TrackTimeline extends StatefulWidget {
  final TableDraft model;
  final ValueListenable<double> clock;
  final bool disabled;
  final TrackId? selected;
  final ValueChanged<TrackId> onSelect,onText;
  final void Function(TrackId,bool) onEdge;
  final void Function(TrackId,bool,double) onTrim;
  final ValueChanged<double> onSeek;
  final VoidCallback onTrimStart;
  const TrackTimeline({super.key,required this.model,required this.clock,required this.disabled,
    required this.selected,required this.onSelect,required this.onText,required this.onEdge,required this.onTrim,required this.onSeek,required this.onTrimStart});
  @override State<TrackTimeline> createState()=>_TrackTimelineState();
}
class _TrackTimelineState extends State<TrackTimeline>{
  final horizontal=ScrollController(),vertical=ScrollController();
  double zoom=52,scale=52,viewport=200;
  bool trimming=false,follow=true;
  static const laneH=44.0,rulerH=34.0,videoH=32.0,pad=12.0;
  @override void initState(){super.initState();widget.clock.addListener(followClock);}
  @override void didUpdateWidget(covariant TrackTimeline old){
    super.didUpdateWidget(old);
    if(old.clock!=widget.clock){old.clock.removeListener(followClock);widget.clock.addListener(followClock);}
  }
  @override void dispose(){widget.clock.removeListener(followClock);horizontal.dispose();vertical.dispose();super.dispose();}
  void followClock(){
    if(!follow||trimming||!horizontal.hasClients||!horizontal.position.hasContentDimensions)return;
    final x=pad+widget.clock.value*scale,offset=horizontal.offset;
    if(x<offset||x>offset+viewport-8){
      horizontal.jumpTo((x-viewport*.3).clamp(0.0,horizontal.position.maxScrollExtent).toDouble());
    }
  }
  String name(TrackId id)=>id.isTable?'کل جدول':id.isHeader?'ستون ${id.col+1}':'ر${id.row} / ستون ${id.col+1}';
  Color color(TrackId id)=>id.isTable?const Color(0xff168a86):id.isHeader?const Color(0xffc98420):const Color(0xff386fb3);
  void seek(double x)=>widget.onSeek(bounded((x-pad)/scale,0,widget.model.timelineDuration));
  @override Widget build(BuildContext context){
    final tracks=widget.model.tracks.toList(),duration=widget.model.timelineDuration;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Row(children:[
        const Expanded(child:Text('تایم‌لاین',style:TextStyle(fontWeight:FontWeight.bold))),
        IconButton(tooltip:'دنبال کردن نشانگر پخش',onPressed:()=>setState(()=>follow=!follow),
          icon:Icon(follow?Icons.my_location:Icons.location_searching)),
        IconButton(tooltip:'کوچک‌نمایی زمان',onPressed:zoom<=8?null:()=>setState(()=>zoom=math.max(8.0,zoom/1.5)),icon:const Icon(Icons.remove)),
        IconButton(tooltip:'بزرگ‌نمایی زمان',onPressed:zoom>=320?null:()=>setState(()=>zoom=math.min(320.0,zoom*1.5)),icon:const Icon(Icons.add)),
      ]),
      const Text('یک لمس: ابزارها • دو لمس: طرح یا متن • نگه‌داشتن لبه: تغییر زمان',style:TextStyle(fontSize:11)),
      const SizedBox(height:5),
      Expanded(child:ClipRRect(borderRadius:BorderRadius.circular(9),child:ColoredBox(color:const Color(0xff171c24),
        child:Directionality(textDirection:TextDirection.ltr,child:LayoutBuilder(builder:(context,b){
          const labelWidth=76.0;
          viewport=math.max(1.0,b.maxWidth-labelWidth);
          scale=math.max(zoom,(viewport-2*pad)/math.max(.001,duration));
          final width=duration*scale+2*pad;
          return Row(children:[
            SizedBox(width:labelWidth,child:Column(children:[
              const SizedBox(height:rulerH,child:Center(child:Text('لایه‌ها',style:TextStyle(color:Colors.white70,fontSize:11)))),
              const SizedBox(height:videoH,child:Center(child:Text('فیلم',style:TextStyle(color:Colors.white70,fontSize:11)))),
              Expanded(child:ClipRect(child:AnimatedBuilder(animation:vertical,builder:(context,_){
                final offset=vertical.hasClients?vertical.offset:0.0;
                return Stack(children:[Positioned(top:-offset,left:0,right:0,child:Column(children:[
                  for(final id in tracks)SizedBox(height:laneH,child:Padding(padding:const EdgeInsets.all(3),child:Material(
                    color:color(id).withAlpha(widget.selected==id?120:55),borderRadius:BorderRadius.circular(5),child:InkWell(
                    onTap:widget.disabled?null:()=>widget.onSelect(id),onDoubleTap:widget.disabled?null:()=>widget.onText(id),child:Center(child:Text(name(id),textDirection:TextDirection.rtl,style:TextStyle(color:color(id).withAlpha(255),fontSize:11,fontWeight:FontWeight.bold))))))),
                ]))]);
              }))),
            ])),
            Expanded(child:Scrollbar(controller:horizontal,thumbVisibility:true,notificationPredicate:(n)=>n.metrics.axis==Axis.horizontal,
              child:SingleChildScrollView(controller:horizontal,scrollDirection:Axis.horizontal,physics:trimming?const NeverScrollableScrollPhysics():const ClampingScrollPhysics(),
                child:SizedBox(width:width,height:b.maxHeight,child:Stack(children:[
                  Column(children:[
                    GestureDetector(behavior:HitTestBehavior.opaque,
                      onTapUp:widget.disabled?null:(e)=>seek(e.localPosition.dx),
                      onHorizontalDragUpdate:widget.disabled?null:(e)=>seek(e.localPosition.dx),
                      child:SizedBox(height:rulerH,width:width,child:CustomPaint(painter:_Ruler(duration,scale,pad)))),
                    GestureDetector(behavior:HitTestBehavior.opaque,
                      onTapUp:widget.disabled?null:(e)=>seek(e.localPosition.dx),
                      child:SizedBox(height:videoH,width:width,child:Stack(children:[
                        Positioned(left:pad,right:pad,top:2,bottom:3,child:DecoratedBox(decoration:BoxDecoration(
                          color:const Color(0xff414b58),borderRadius:BorderRadius.circular(4)),
                          child:const Align(alignment:Alignment.centerLeft,child:Padding(padding:EdgeInsets.only(left:8),child:Icon(Icons.movie_outlined,color:Colors.white70,size:19))))),
                      ]))),
                    Expanded(child:ListView.builder(controller:vertical,padding:const EdgeInsets.only(bottom:8),itemExtent:laneH,itemCount:tracks.length,
                      physics:trimming?const NeverScrollableScrollPhysics():const ClampingScrollPhysics(),
                      itemBuilder:(context,index){
                        final id=tracks[index];
                        return _Lane(key:ValueKey(id),id:id,model:widget.model,width:width,scale:scale,pad:pad,color:color(id),disabled:widget.disabled,
                          selected:widget.selected==id,onSelect:()=>widget.onSelect(id),onText:()=>widget.onText(id),onEdge:(entry){widget.onSelect(id);widget.onEdge(id,entry);},
                          onTrim:(entry,value)=>widget.onTrim(id,entry,value),
                          onActive:(v){if(v){widget.onSelect(id);widget.onTrimStart();}if(mounted)setState(()=>trimming=v);});
                      })),
                  ]),
                  ValueListenableBuilder<double>(valueListenable:widget.clock,builder:(context,t,_)=>
                    Positioned(left:pad+bounded(t,0,duration)*scale-1,top:0,bottom:0,width:2,
                      child:const IgnorePointer(child:ColoredBox(color:Color(0xfffd6767))))),
                ])),
              ),
            )),
          ]);
        }))),
      )),
    ]);
  }
}
class _Lane extends StatefulWidget{
  final TrackId id;final TableDraft model;final double width,scale,pad;final Color color;final bool disabled,selected;
  final VoidCallback onText,onSelect;final ValueChanged<bool> onEdge,onActive;final void Function(bool,double) onTrim;
  const _Lane({super.key,required this.id,required this.model,required this.width,required this.scale,required this.pad,required this.color,
    required this.disabled,required this.selected,required this.onSelect,required this.onText,required this.onEdge,required this.onTrim,required this.onActive});
  @override State<_Lane> createState()=>_LaneState();
}
class _LaneState extends State<_Lane>{
  double origin=0,base=0,dragScale=1;bool active=false;
  Widget handle(bool entry){
    return GestureDetector(behavior:HitTestBehavior.opaque,
      onTap:widget.disabled?null:()=>widget.onEdge(entry),
      onLongPressStart:widget.disabled?null:(e){
        origin=e.globalPosition.dx;base=entry?widget.model.trackStart(widget.id):widget.model.trackEnd(widget.id);
        dragScale=widget.scale;active=true;widget.onActive(true);
      },
      onLongPressMoveUpdate:widget.disabled?null:(e){
        if(active)widget.onTrim(entry,base+(e.globalPosition.dx-origin)/dragScale);
      },
      onLongPressEnd:widget.disabled?null:(_){if(active){active=false;widget.onActive(false);}},
      onLongPressCancel:widget.disabled?null:(){if(active){active=false;widget.onActive(false);}},
      child:SizedBox(width:22,height:32,child:Center(child:Icon(entry?Icons.first_page:Icons.last_page,color:Colors.white,size:16))),
    );
  }
  @override Widget build(BuildContext context){
    final m=widget.model,id=widget.id,window=m.window(id),start=widget.pad+window.start*widget.scale;
    final realWidth=math.max(0.0,(window.end-window.start)*widget.scale);
    final hitWidth=math.min(widget.width,math.max(68.0,realWidth));
    final left=bounded(start-(hitWidth-realWidth)/2,0,math.max(0.0,widget.width-hitWidth));
    final text=m.trackText(id),name=id.isTable?(text.isEmpty?'جدول':text):text.isEmpty?'متن خالی':text;
    return Stack(clipBehavior:Clip.hardEdge,children:[
      Positioned.fill(child:DecoratedBox(decoration:BoxDecoration(border:Border(bottom:BorderSide(color:Colors.white.withAlpha(20)))))),
      Positioned(left:start,top:6,width:math.max(1.0,realWidth),height:32,
        child:ClipRRect(borderRadius:BorderRadius.circular(5),child:Stack(children:[
          Positioned.fill(child:ColoredBox(color:widget.color)),
          if(window.entryDuration>0)Positioned(left:0,top:0,bottom:0,width:window.entryDuration*widget.scale,child:const ColoredBox(color:Color(0x44000000))),
          if(window.exitDuration>0)Positioned(right:0,top:0,bottom:0,width:window.exitDuration*widget.scale,child:const ColoredBox(color:Color(0x66000000))),
          if(!id.isTable&&window.end>m.end)Positioned(right:0,top:0,bottom:0,width:math.min(realWidth,(window.end-m.end)*widget.scale),child:const ColoredBox(color:Color(0x99000000))),
        ]))),
      Positioned(left:left,top:6,width:hitWidth,height:32,child:Row(children:[
        handle(true),
        Expanded(child:GestureDetector(key:ValueKey('track-body-${id.row}-${id.col}'),behavior:HitTestBehavior.opaque,onTap:widget.disabled?null:widget.onSelect,onDoubleTap:widget.disabled?null:widget.onText,
          child:Center(child:Text(name,maxLines:1,overflow:TextOverflow.ellipsis,textDirection:TextDirection.rtl,
            style:const TextStyle(color:Colors.white,fontSize:11,fontWeight:FontWeight.w500))))),
        handle(false),
      ])),
      if(widget.selected)Positioned(left:left,top:6,width:hitWidth,height:32,child:IgnorePointer(child:DecoratedBox(decoration:BoxDecoration(border:Border.all(color:Colors.white,width:2),borderRadius:BorderRadius.circular(5))))),
    ]);
  }
}
class _Ruler extends CustomPainter{
  final double duration,scale,pad;
  _Ruler(this.duration,this.scale,this.pad);
  @override void paint(Canvas canvas,Size size){
    final candidates=[.1,.2,.5,1.0,2.0,5.0,10.0,20.0,30.0,60.0,120.0,300.0];
    final step=candidates.firstWhere((s)=>s*scale>=48,orElse:()=>300.0);
    final paint=Paint()..color=const Color(0xff7c8795)..strokeWidth=1;
    for(double t=0;t<=duration+.00001;t+=step){
      final x=pad+t*scale;
      canvas.drawLine(Offset(x,size.height-10),Offset(x,size.height),paint);
      final label=step<1?t.toStringAsFixed(1):t.toStringAsFixed(0);
      final tp=TextPainter(text:TextSpan(text:'${label}s',style:const TextStyle(color:Color(0xffc6cdd6),fontSize:10)),textDirection:TextDirection.ltr)..layout();
      tp.paint(canvas,Offset(x-tp.width/2,4));tp.dispose();
    }
  }
  @override bool shouldRepaint(covariant _Ruler old)=>old.duration!=duration||old.scale!=scale||old.pad!=pad;
}
