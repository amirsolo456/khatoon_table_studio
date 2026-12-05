import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'table_model.dart';
import 'timeline_snap.dart';

class TrackTimeline extends StatefulWidget {
  final TableDraft model;
  final ValueListenable<double> clock;
  final bool disabled,snapEnabled;
  final double initialZoom;
  final ValueChanged<bool> onSnapChanged;
  final ValueChanged<double> onZoomChanged;
  final TrackId? selected;
  final ValueChanged<TrackId> onSelect,onText;
  final void Function(TrackId,bool) onEdge;
  final void Function(TrackId,bool,double) onTrim;
  final ValueChanged<double> onSeek;
  final VoidCallback onTrimStart;
  const TrackTimeline({super.key,required this.model,required this.clock,required this.disabled,
    required this.selected,required this.snapEnabled,required this.initialZoom,required this.onSnapChanged,required this.onZoomChanged,required this.onSelect,required this.onText,required this.onEdge,required this.onTrim,required this.onSeek,required this.onTrimStart});
  @override State<TrackTimeline> createState()=>_TrackTimelineState();
}
class _TrackTimelineState extends State<TrackTimeline>{
  final horizontal=ScrollController(),vertical=ScrollController();
  late double zoom;
  double scale=52,viewport=200;
  SnapResult? snapGuide;
  List<SnapAnchor> anchors=[];
  bool trimming=false,follow=true;
  static const laneH=44.0,rulerH=34.0,videoH=32.0,pad=12.0;
  @override void initState(){super.initState();zoom=widget.initialZoom;widget.clock.addListener(followClock);WidgetsBinding.instance.addPostFrameCallback((_) {if(mounted)followClock();});}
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
  void changeZoom(double next){
    if(trimming||widget.disabled)return;
    final oldOffset=horizontal.hasClients?horizontal.offset:0.0;
    final playX=pad+widget.clock.value*scale-oldOffset;
    final anchorX=playX>=0&&playX<=viewport?playX:viewport/2;
    final anchorTime=(oldOffset+anchorX-pad)/scale;
    final value=next.clamp(TimelineScale.minZoom,TimelineScale.maxZoom).toDouble();
    setState(()=>zoom=value);widget.onZoomChanged(value);
    WidgetsBinding.instance.addPostFrameCallback((_){
      if(!mounted||!horizontal.hasClients||!horizontal.position.hasContentDimensions)return;
      horizontal.jumpTo((pad+anchorTime*scale-anchorX).clamp(0.0,horizontal.position.maxScrollExtent).toDouble());
    });
  }
  void beginTrim(TrackId id,bool entry){
    final m=widget.model;
    final points=<SnapAnchor>[SnapAnchor(widget.clock.value,'نشانگر پخش')];
    for(final other in m.tracks){
      if(other==id)continue;
      final linkedStart=entry&&id.isHeader&&!other.isTable&&!other.isHeader&&other.col==id.col&&m.rows[other.row-1][other.col].followsHeader;
      final linkedEnd=!entry&&id.isTable&&!other.isTable&&m.textClip(other).end==null;
      if(!linkedStart)points.add(SnapAnchor(m.trackStart(other),'لبه نوار دیگر'));
      if(!linkedEnd)points.add(SnapAnchor(m.trackEnd(other),'لبه نوار دیگر'));
    }
    anchors=points;
    widget.onSelect(id);widget.onTrimStart();
    setState((){trimming=true;snapGuide=null;});
  }
  void endTrim(){
    if(!mounted)return;
    setState((){trimming=false;snapGuide=null;anchors=[];});
  }
  void trim(TrackId id,bool entry,double raw){
    final range=widget.model.trackBoundaryRange(id,entry);
    final result=resolveSnap(raw:raw,min:range.min,max:range.max,scale:TimelineScale(scale),enabled:widget.snapEnabled,anchors:anchors);
    final previous=entry?widget.model.trackStart(id):widget.model.trackEnd(id);
    if((result.time-previous).abs()>1e-8)widget.onTrim(id,entry,result.time);
    if(mounted)setState(()=>snapGuide=result);
  }
  String name(TrackId id)=>id.isTable?'کل جدول':id.isHeader?'ستون ${id.col+1}':'ر${id.row} / ستون ${id.col+1}';
  Color color(TrackId id)=>id.isTable?const Color(0xff168a86):id.isHeader?const Color(0xffc98420):const Color(0xff386fb3);
  void seek(double x)=>widget.onSeek(bounded((x-pad)/scale,0,widget.model.timelineDuration));
  @override Widget build(BuildContext context){
    final tracks=widget.model.tracks.toList(),duration=widget.model.timelineDuration;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Expanded(child:ClipRRect(borderRadius:BorderRadius.circular(9),child:ColoredBox(color:const Color(0xff171c24),
        child:Directionality(textDirection:TextDirection.ltr,child:LayoutBuilder(builder:(context,b){
          const labelWidth=76.0;
          viewport=math.max(1.0,b.maxWidth-labelWidth);
          scale=math.max(zoom,(viewport-2*pad)/math.max(.001,duration));
          final width=duration*scale+2*pad;
          return Row(children:[
            SizedBox(width:labelWidth,child:Column(children:[
              SizedBox(height:rulerH,child:PopupMenuButton<String>(
                tooltip:'ابزار تایم‌لاین: اسنپ، زوم و دقت',enabled:!trimming&&!widget.disabled,
                onSelected:(v){
                  if(v=='snap'){widget.onSnapChanged(!widget.snapEnabled);}
                  else if(v=='follow'){setState(()=>follow=!follow);}
                  else if(v=='plus'){changeZoom(zoom*1.8);}
                  else if(v=='minus'){changeZoom(zoom/1.8);}
                  else if(v=='help'){showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:const Text('راهنمای تایم‌لاین'),content:const Text('یک لمس وسط نوار: ابزار عنصر. دو لمس: ویرایش یا طرح. لمس لبه: انیمیشن. نگه داشتن و کشیدن لبه: تغییر زمان. خط‌کش: جابه‌جایی زمان پخش.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('بستن'))]));}
                  else{final step=double.tryParse(v);if(step!=null)changeZoom(16/step);}
                },itemBuilder:(_)=>[
                  PopupMenuItem(enabled:false,child:Text('دقت: ${TimelineScale.label(TimelineScale(scale).step)}')),
                  PopupMenuItem(value:'snap',child:Text(widget.snapEnabled?'خاموش کردن Snap':'روشن کردن Snap')),
                  PopupMenuItem(value:'follow',child:Text(follow?'توقف دنبال کردن پخش':'دنبال کردن پخش')),
                  const PopupMenuItem(value:'plus',child:Text('بزرگ‌نمایی +')),
                  const PopupMenuItem(value:'minus',child:Text('کوچک‌نمایی −')),
                  const PopupMenuDivider(),
                  const PopupMenuItem(value:'1',child:Text('دقت ۱ ثانیه')),
                  const PopupMenuItem(value:'.1',child:Text('دقت ۱۰۰ میلی‌ثانیه')),
                  const PopupMenuItem(value:'.01',child:Text('دقت ۱۰ میلی‌ثانیه')),
                  const PopupMenuItem(value:'.001',child:Text('دقت ۱ میلی‌ثانیه')),
                  const PopupMenuItem(value:'help',child:Text('راهنمای لمس نوارها')),
                ],child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[
                  Icon(Icons.tune,color:widget.snapEnabled?const Color(0xfff9d65c):Colors.white70,size:16),
                  const SizedBox(width:3),const Text('زمان',style:TextStyle(color:Colors.white70,fontSize:10)),
                ]))),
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
                      child:SizedBox(height:rulerH,width:width,child:CustomPaint(painter:_Ruler(duration,scale,pad,horizontal,viewport)))),
                    GestureDetector(behavior:HitTestBehavior.opaque,
                      onTapUp:widget.disabled?null:(e)=>seek(e.localPosition.dx),
                      child:SizedBox(height:videoH,width:width,child:Stack(children:[
                        Positioned(left:pad,right:pad,top:2,bottom:3,child:DecoratedBox(decoration:BoxDecoration(
                          color:const Color(0xff414b58),borderRadius:BorderRadius.circular(4)),
                          child:const Align(alignment:Alignment.centerLeft,child:Padding(padding:EdgeInsets.only(left:8),child:Icon(Icons.movie_outlined,color:Colors.white70,size:19))))),
                      ]))),
                    Expanded(child:ListView.builder(controller:vertical,padding:const EdgeInsets.only(bottom:8),itemExtent:laneH,itemCount:tracks.length,addRepaintBoundaries:false,
                      physics:trimming?const NeverScrollableScrollPhysics():const ClampingScrollPhysics(),
                      itemBuilder:(context,index){
                        final id=tracks[index];
                        return _Lane(key:ValueKey(id),id:id,model:widget.model,width:width,scale:scale,pad:pad,color:color(id),disabled:widget.disabled,
                          selected:widget.selected==id,onSelect:()=>widget.onSelect(id),onText:()=>widget.onText(id),onEdge:(entry){widget.onSelect(id);widget.onEdge(id,entry);},
                          onTrim:(entry,value)=>trim(id,entry,value),
                          onActive:(v,entry){if(v){beginTrim(id,entry);}else{endTrim();}});
                      })),
                  ]),
                  if(snapGuide!=null&&widget.snapEnabled)Positioned(left:pad+snapGuide!.time*scale-1,top:0,bottom:0,width:2,
                    child:const IgnorePointer(child:ColoredBox(color:Color(0xfff9d65c)))),
                  if(snapGuide!=null)Positioned(left:pad+snapGuide!.time*scale+3,top:2,child:IgnorePointer(child:DecoratedBox(decoration:BoxDecoration(color:const Color(0xff171c24),borderRadius:BorderRadius.circular(3)),child:Padding(padding:const EdgeInsets.all(3),child:Text(TimelineScale.time(snapGuide!.time),style:const TextStyle(color:Color(0xfff9d65c),fontSize:10)))))),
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
  final VoidCallback onText,onSelect;final ValueChanged<bool> onEdge;final void Function(bool,bool) onActive;final void Function(bool,double) onTrim;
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
        dragScale=widget.scale;active=true;widget.onActive(true,entry);
      },
      onLongPressMoveUpdate:widget.disabled?null:(e){
        if(active)widget.onTrim(entry,base+(e.globalPosition.dx-origin)/dragScale);
      },
      onLongPressEnd:widget.disabled?null:(_){if(active){active=false;widget.onActive(false,entry);}},
      onLongPressCancel:widget.disabled?null:(){if(active){active=false;widget.onActive(false,entry);}},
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
  final double duration,scale,pad,viewport;
  final ScrollController scroll;
  _Ruler(this.duration,this.scale,this.pad,this.scroll,this.viewport):super(repaint:scroll);
  @override void paint(Canvas canvas,Size size){
    final division=TimelineScale(scale),step=division.step,major=division.majorEvery;
    final offset=scroll.hasClients?scroll.offset:0.0;
    // At millisecond zoom the full timeline can be extremely wide.
    // Paint only visible ticks instead of iterating over the entire video.
    final first=math.max(0,((offset-pad-60)/(scale*step)).floor());
    final last=math.min((duration/step+1e-8).floor(),((offset+viewport-pad+60)/(scale*step)).ceil());
    final paint=Paint()..color=const Color(0xff7c8795)..strokeWidth=1;
    for(var i=first;i<=last;i++){
      final t=i*step,x=pad+t*scale,big=i%major==0;
      canvas.drawLine(Offset(x,size.height-(big?12:5)),Offset(x,size.height),paint);
      if(big){
        final label=t.toStringAsFixed(step<.01?3:step<.1?2:step<1?1:0);
        final tp=TextPainter(text:TextSpan(text:'${label}s',style:const TextStyle(color:Color(0xffc6cdd6),fontSize:10)),textDirection:TextDirection.ltr)..layout();
        tp.paint(canvas,Offset(x-tp.width/2,4));tp.dispose();
      }
    }
  }
  @override bool shouldRepaint(covariant _Ruler old)=>old.duration!=duration||old.scale!=scale||old.pad!=pad||old.viewport!=viewport||old.scroll!=scroll;
}
