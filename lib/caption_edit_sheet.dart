import 'dart:async';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'caption_text.dart';
import 'spatial_caption.dart';
import 'spatial_painter.dart';

/// Transactional transcript editor. Region styles and timing are never edited.
class CaptionEditSheet extends StatefulWidget {
 final SpatialTrack initial;
 final double duration,initialTime;
 final VideoPlayerController player;
 final ValueNotifier<double> clock;
 final Future<void> Function(double) seek;
 const CaptionEditSheet({super.key,required this.initial,required this.duration,required this.initialTime,required this.player,required this.clock,required this.seek});
 @override State<CaptionEditSheet> createState()=>_CaptionEditSheetState();
}
class _CaptionEditSheetState extends State<CaptionEditSheet>{
 late final SpatialTrack track=widget.initial.copy(widget.duration);
 final editor=TextEditingController();
 final focus=FocusNode();
 final sheet=DraggableScrollableController();
 final selectedKey=GlobalKey();
 int selected=-1,playingRow=-1;
 bool editing=false,closing=false;
 double previousKeyboard=0;
 String notice='';
 Future<void> pending=Future.value();
 @override void initState(){
  super.initState();
  selected=track.cues.indexWhere((c)=>widget.initialTime>=c.start&&widget.initialTime<c.end);
  if(selected<0)selected=track.cues.indexWhere((c)=>c.start>=widget.initialTime);
  if(selected<0&&track.cues.isNotEmpty)selected=track.cues.length-1;
  widget.clock.addListener(onClock);
  WidgetsBinding.instance.addPostFrameCallback((_)=>revealSelected());
 }
 @override void dispose(){widget.clock.removeListener(onClock);editor.dispose();focus.dispose();sheet.dispose();super.dispose();}
 void revealSelected(){
  final ctx=selectedKey.currentContext;
  if(mounted&&ctx!=null)unawaited(Scrollable.ensureVisible(ctx,alignment:.35,duration:const Duration(milliseconds:160)));
 }
 void onClock(){
  if(!mounted||!widget.player.value.isPlaying)return;
  final t=widget.clock.value;
  final next=track.cues.indexWhere((c)=>t>=c.start&&t<c.end);
  if(next!=playingRow)setState(()=>playingRow=next);
 }
 void queue(Future<void> Function() task){
  pending=pending.then((_)async{if(mounted&&!closing)await task();}).catchError((Object e){if(mounted&&!closing)setState(()=>notice='پخش ناموفق: $e');});
 }
 void commitText(){
  if(editing&&selected>=0&&selected<track.cues.length)track.cues[selected].text=editor.text;
 }
 void choose(int i){
  if(closing)return;
  if(editing&&selected==i){focus.requestFocus();return;}
  commitText();
  setState((){selected=i;editing=true;notice='';editor.text=track.cues[i].text;editor.selection=TextSelection.collapsed(offset:editor.text.length);});
  WidgetsBinding.instance.addPostFrameCallback((_){if(mounted&&editing&&selected==i){focus.requestFocus();revealSelected();if(sheet.isAttached)unawaited(sheet.animateTo(1,duration:const Duration(milliseconds:180),curve:Curves.easeOut).then((_)=>revealSelected()));}});
  final start=track.cues[i].start;
  queue(()=>widget.seek(start));
 }
 void endEdit(){commitText();focus.unfocus();setState(()=>editing=false);}
 void togglePlayback(){
  if(closing)return;
  if(editing)endEdit();
  queue(()async{
   final p=widget.player;
   if(p.value.isPlaying){await p.pause();return;}
   if(widget.clock.value>=widget.duration-.03)await widget.seek(0);
   if(mounted&&!closing)await p.play();
  });
 }
 void merge(bool previous){
  commitText();
  final i=previous?selected-1:selected;
  if(!mergeCaptionRows(track,i))return;
  focus.unfocus();setState((){editing=false;selected=i;notice='دو سطر ادغام شدند؛ بازه‌های عمق تغییر نکردند.';});
 }
 void split(){
  if(!editing||selected<0)return;
  commitText();
  final cursor=editor.selection.extentOffset;
  if(!splitCaptionRow(track,selected,cursor)){setState(()=>notice='نشانگر را بین دو واژه قرار دهید؛ سطر باید دست‌کم دو واژه داشته باشد.');return;}
  focus.unfocus();setState((){editing=false;notice='سطر تقسیم شد؛ زمان مرز بر اساس طول متن تخمین زده شده است.';});
 }
 void remove(){
  if(selected<0||selected>=track.cues.length)return;
  focus.unfocus();setState((){track.cues.removeAt(selected);selected=track.cues.isEmpty?-1:selected.clamp(0,track.cues.length-1).toInt();editing=false;notice='سطر حذف شد.';});
 }
 Future<void> finish(bool apply)async{
  if(closing)return;
  commitText();
  if(apply&&track.cues.any((c)=>c.text.trim().isEmpty)){setState(()=>notice='سطر خالی را حذف کنید یا متن آن را بنویسید.');return;}
  closing=true;focus.unfocus();
  await pending;
  try{await widget.player.pause();}catch(_){}
  if(!mounted)return;
  if(apply){for(final c in track.cues){c.text=c.text.trim();}}
  Navigator.pop(context,apply?track:null);
 }
 String stamp(double t){final s=t.floor();return (s~/60).toString().padLeft(2,'0')+':'+(s%60).toString().padLeft(2,'0')+'.'+((t-s)*100).floor().toString().padLeft(2,'0');}
 Widget action(IconData icon,String label,VoidCallback? run)=>Expanded(child:InkWell(onTap:run,child:Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Column(mainAxisSize:MainAxisSize.min,children:[Icon(icon,size:22,color:run==null?Colors.white24:Colors.white),const SizedBox(height:4),Text(label,style:TextStyle(fontSize:11,color:run==null?Colors.white24:Colors.white70))]))));
 @override Widget build(BuildContext context){
  final keyboard=MediaQuery.viewInsetsOf(context).bottom;
  if(keyboard!=previousKeyboard){previousKeyboard=keyboard;if(keyboard>0)WidgetsBinding.instance.addPostFrameCallback((_)=>revealSelected());}
  return AnimatedPadding(duration:const Duration(milliseconds:120),padding:EdgeInsets.only(bottom:keyboard),child:DraggableScrollableSheet(
   controller:sheet,expand:false,initialChildSize:.86,minChildSize:.45,maxChildSize:1,shouldCloseOnMinExtent:false,
   builder:(ctx,scroll)=>Material(color:const Color(0xff191d22),borderRadius:const BorderRadius.vertical(top:Radius.circular(22)),clipBehavior:Clip.antiAlias,child:SafeArea(top:false,child:Column(children:[
    const SizedBox(height:9),Container(width:34,height:3,decoration:BoxDecoration(color:Colors.white70,borderRadius:BorderRadius.circular(4))),
    Row(children:[
     IconButton(tooltip:'لغو',onPressed:()=>unawaited(finish(false)),icon:const Icon(Icons.close,color:Colors.white)),
     Expanded(child:ValueListenableBuilder<VideoPlayerValue>(valueListenable:widget.player,builder:(_,v,__)=>IconButton(tooltip:v.isPlaying?'توقف':'پخش',onPressed:togglePlayback,icon:Icon(v.isPlaying?Icons.pause:Icons.play_arrow,color:Colors.white)))),
     if(editing)IconButton(tooltip:'بستن کیبورد',onPressed:endEdit,icon:const Icon(Icons.keyboard_hide,color:Colors.white70)),
     IconButton(tooltip:'اعمال',onPressed:()=>unawaited(finish(true)),icon:const Icon(Icons.check,color:Colors.white)),
    ]),
    if(keyboard==0)Flexible(flex:3,child:Padding(padding:const EdgeInsets.only(bottom:8),child:Center(child:AspectRatio(aspectRatio:widget.player.value.aspectRatio>0?widget.player.value.aspectRatio:1,child:Stack(fit:StackFit.expand,children:[
     VideoPlayer(widget.player),
     ValueListenableBuilder<double>(valueListenable:widget.clock,builder:(_,t,__)=>CustomPaint(painter:_SheetPainter(track,t))),
    ]))))),
    const Divider(height:1,color:Colors.white12),
    Expanded(flex:4,child:SingleChildScrollView(controller:scroll,padding:const EdgeInsets.symmetric(horizontal:8,vertical:8),child:Column(children:List.generate(track.cues.length,(i){
     final c=track.cues[i],active=selected==i,focused=editing&&active,playing=widget.player.value.isPlaying&&playingRow==i;
     return Container(key:active?selectedKey:ObjectKey(c),margin:const EdgeInsets.symmetric(vertical:3),padding:const EdgeInsets.symmetric(horizontal:10,vertical:8),decoration:BoxDecoration(color:active||playing?const Color(0xff343b43):Colors.transparent,borderRadius:BorderRadius.circular(13)),child:Row(crossAxisAlignment:CrossAxisAlignment.center,children:[
      SizedBox(width:65,child:Text(stamp(c.start),textDirection:TextDirection.ltr,style:const TextStyle(color:Colors.white54,fontSize:11))),
      Expanded(child:focused?TextField(controller:editor,focusNode:focus,textDirection:TextDirection.rtl,minLines:1,maxLines:5,style:const TextStyle(color:Colors.white,fontSize:16),cursorColor:Colors.tealAccent,decoration:const InputDecoration(isDense:true,border:InputBorder.none,contentPadding:EdgeInsets.symmetric(vertical:4)),onChanged:(v)=>setState(()=>c.text=v)):InkWell(onTap:()=>choose(i),child:Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Text(c.text.isEmpty?'سطر خالی':c.text,textDirection:TextDirection.rtl,style:TextStyle(color:active?Colors.white:Colors.white70,fontSize:16))))),
     ]));
    })))),
    if(notice.isNotEmpty)Padding(padding:const EdgeInsets.symmetric(horizontal:12,vertical:4),child:Text(notice,style:const TextStyle(color:Colors.white70,fontSize:11))),
    const Divider(height:1,color:Colors.white12),
    Row(children:[
     action(Icons.vertical_align_top,'ادغام بالا',selected>0?()=>merge(true):null),
     action(Icons.vertical_align_bottom,'ادغام پایین',selected>=0&&selected+1<track.cues.length?()=>merge(false):null),
     action(Icons.content_cut,'تقسیم سطر',editing?split:null),
     action(Icons.delete_outline,'حذف',selected>=0?remove:null),
    ]),
   ]))),
  ));
 }
}
class _SheetPainter extends CustomPainter{
 final SpatialTrack track;final double time;
 _SheetPainter(this.track,this.time);
 @override void paint(Canvas canvas,Size size)=>drawSpatialCaption(canvas,size,track,track.at(time),time:time);
 @override bool shouldRepaint(covariant _SheetPainter oldDelegate)=>true;
}
