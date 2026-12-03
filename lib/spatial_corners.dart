import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'spatial_caption.dart';
import 'spatial_painter.dart';

bool surfaceContains(SurfacePlacement p,double x,double y){
 final q=p.quad;
 for(var i=0;i<4;i++){
  final a=i*2,b=((i+1)%4)*2;
  if((q[b]-q[a])*(y-q[a+1])-(q[b+1]-q[a+1])*(x-q[a])<0)return false;
 }
 return true;
}
class SurfaceGuidePainter extends CustomPainter{
 final List<SurfacePlacement> surfaces;
 SurfaceGuidePainter(this.surfaces);
 @override void paint(Canvas canvas,Size size){
  const colors={'table':Color(0xffffc65c),'wall':Color(0xff00e5c4),'ground':Color(0xff8be66a),'sky':Color(0xff79b9ff)};
  for(final p in surfaces){
   final q=p.quad,c=colors[p.type]??Colors.white;
   final path=Path()..moveTo(q[0]*size.width,q[1]*size.height);
   for(var i=1;i<4;i++){path.lineTo(q[2*i]*size.width,q[2*i+1]*size.height);}
   path.close();
   canvas.drawPath(path,Paint()..color=c.withAlpha(30));
   canvas.drawPath(path,Paint()..color=c..strokeWidth=1.8..style=PaintingStyle.stroke);
  }
 }
 @override bool shouldRepaint(covariant SurfaceGuidePainter oldDelegate)=>true;
}
class QuadGestureController {
 final Map<int,Offset> pointers={};
 SurfacePlacement? _base;
 Offset _anchor=Offset.zero,_vector=Offset.zero;
 int? corner;
 bool get active=>pointers.isNotEmpty;
 void reset(){pointers.clear();_base=null;corner=null;}
 void _rebase(SurfacePlacement p){
  _base=p;final v=pointers.values.toList();
  _anchor=v.length>=2?(v[0]+v[1])/2:v.first;
  _vector=v.length>=2?v[1]-v[0]:Offset.zero;
 }
 int? hitCorner(SurfacePlacement p,Offset at,Size size){
  int? hit;double best=27;
  for(var i=0;i<4;i++){final d=(at-Offset(p.quad[i*2]*size.width,p.quad[i*2+1]*size.height)).distance;if(d<best){best=d;hit=i;}}
  return hit;
 }
 void down(int id,Offset at,Size size,SurfacePlacement p){
  if(size.isEmpty||pointers.length>=2)return;
  if(pointers.isEmpty){corner=hitCorner(p,at,size);if(corner==null&&!surfaceContains(p,at.dx/size.width,at.dy/size.height))return;}
  pointers[id]=at;if(pointers.length==2)corner=null;_rebase(p);
 }
 SurfacePlacement move(int id,Offset at,Size size,SurfacePlacement current,{bool rotate=true}){
  if(!pointers.containsKey(id)||_base==null||size.isEmpty)return current;
  pointers[id]=at;final base=_base!,v=pointers.values.toList();
  if(v.length==1&&corner!=null){final i=corner!,delta=v.first-_anchor;return base.moveCorner(i,base.quad[i*2]+delta.dx/size.width,base.quad[i*2+1]+delta.dy/size.height);}
  final center=v.length>=2?(v[0]+v[1])/2:v.first,vector=v.length>=2?v[1]-v[0]:Offset.zero;
  final scale=v.length>=2&&_vector.distance>8?vector.distance/_vector.distance:1.0;
  final radians=rotate&&v.length>=2&&_vector.distance>8&&vector.distance>8?vector.direction-_vector.direction:0.0;
  return base.similarity(frameWidth:size.width,frameHeight:size.height,fromX:_anchor.dx,fromY:_anchor.dy,toX:center.dx,toY:center.dy,scale:scale,radians:radians);
 }
 void up(int id,SurfacePlacement current){if(pointers.remove(id)==null)return;if(pointers.isEmpty){reset();return;}corner=null;_rebase(current);}
}
class SpatialQuadTouch extends StatefulWidget {
 final SurfacePlacement place;
 final ValueChanged<SurfacePlacement> onChanged;
 final Widget child;
 final bool enabled,rotate;
 final ValueChanged<int?>? onCorner;
 final int? selectedCorner;
 const SpatialQuadTouch({super.key,required this.place,required this.onChanged,required this.child,this.enabled=true,this.rotate=true,this.onCorner,this.selectedCorner});
 @override State<SpatialQuadTouch> createState()=>_SpatialQuadTouchState();
}
class _SpatialQuadTouchState extends State<SpatialQuadTouch>{
 final gesture=QuadGestureController();
 SurfacePlacement? latest;
 @override void didUpdateWidget(covariant SpatialQuadTouch oldWidget){super.didUpdateWidget(oldWidget);if(!widget.enabled)gesture.reset();if(!gesture.active)latest=null;}
 @override Widget build(BuildContext context)=>LayoutBuilder(builder:(ctx,box){
  final size=Size(box.maxWidth,box.maxHeight);
  return Listener(behavior:HitTestBehavior.opaque,
   onPointerDown:widget.enabled?(e){if(!gesture.active)latest=widget.place;gesture.down(e.pointer,e.localPosition,size,latest??widget.place);if(gesture.active)widget.onCorner?.call(gesture.corner);}:null,
   onPointerMove:widget.enabled?(e){if(gesture.pointers.containsKey(e.pointer)){final next=gesture.move(e.pointer,e.localPosition,size,latest??widget.place,rotate:widget.rotate);latest=next;widget.onChanged(next);}}:null,
   onPointerUp:(e)=>gesture.up(e.pointer,latest??widget.place),
   onPointerCancel:(e)=>gesture.up(e.pointer,latest??widget.place),
   child:Stack(fit:StackFit.expand,children:[widget.child,IgnorePointer(child:CustomPaint(painter:_HandlesPainter(widget.place,widget.selectedCorner)))]));
 });
}
class _HandlesPainter extends CustomPainter{
 final SurfacePlacement place;final int? selected;
 _HandlesPainter(this.place,this.selected);
 @override void paint(Canvas canvas,Size size){
  for(var i=0;i<4;i++){
   final p=Offset(place.quad[i*2]*size.width,place.quad[i*2+1]*size.height);
   canvas.drawCircle(p,13,Paint()..color=Colors.white);
   canvas.drawCircle(p,11,Paint()..color=i==selected?const Color(0xffe28a19):const Color(0xff00695c));
   final t=TextPainter(text:TextSpan(text:(i+1).toString(),style:const TextStyle(color:Colors.white,fontSize:11,fontWeight:FontWeight.bold)),textDirection:TextDirection.ltr)..layout();
   t.paint(canvas,p-Offset(t.width/2,t.height/2));t.dispose();
  }
 }
 @override bool shouldRepaint(covariant _HandlesPainter oldDelegate)=>oldDelegate.place!=place||oldDelegate.selected!=selected;
}
class SpatialCornersPage extends StatefulWidget{
 final Uint8List image;final double aspect;final SurfacePlacement initial;final SpatialTrack track;final String text;
 const SpatialCornersPage({super.key,required this.image,required this.aspect,required this.initial,required this.track,required this.text});
 @override State<SpatialCornersPage> createState()=>_SpatialCornersPageState();
}
class _SpatialCornersPageState extends State<SpatialCornersPage>{
 late SurfacePlacement place=widget.initial;
 int? corner;bool rotate=true;double step=1;Size previewSize=Size.zero;
 void nudge(double dx,double dy){
  final size=previewSize;if(size.isEmpty)return;
  setState((){
   if(corner!=null){final i=corner!;place=place.moveCorner(i,place.quad[i*2]+dx*step/size.width,place.quad[i*2+1]+dy*step/size.height);}
   else{place=place.similarity(frameWidth:size.width,frameHeight:size.height,fromX:0,fromY:0,toX:dx*step,toY:dy*step);}
  });
 }
 @override Widget build(BuildContext context){
  return Scaffold(appBar:AppBar(title:const Text('پرسپکتیو چهار گوشه'),actions:[TextButton(onPressed:()=>Navigator.pop(context,place),child:const Text('اعمال'))]),
   body:SafeArea(child:Column(children:[
    const Padding(padding:EdgeInsets.fromLTRB(12,6,12,4),child:Text('یک انگشت: حرکت گوشه یا کل سطح. دو انگشت: جابه‌جایی، زوم و چرخش هم‌زمان.',style:TextStyle(fontSize:12))),
    Expanded(child:Center(child:AspectRatio(aspectRatio:widget.aspect>0?widget.aspect:1,child:LayoutBuilder(builder:(ctx,box){
     previewSize=Size(box.maxWidth,box.maxHeight);
     return SpatialQuadTouch(place:place,rotate:rotate,selectedCorner:corner,onCorner:(i)=>setState(()=>corner=i),onChanged:(v)=>setState(()=>place=v),
      child:Stack(fit:StackFit.expand,children:[Image.memory(widget.image,fit:BoxFit.fill),CustomPaint(painter:SpatialPreviewPainter(widget.track,SpatialCue(widget.text,0,1,placement:place))),CustomPaint(painter:SurfaceGuidePainter([place]))]));
    })))),
    Row(mainAxisAlignment:MainAxisAlignment.center,children:[
     Flexible(child:TextButton.icon(onPressed:()=>setState(()=>rotate=!rotate),icon:Icon(rotate?Icons.lock_open:Icons.lock_outline,size:17),label:Text(rotate?'چرخش آزاد':'قفل چرخش',style:const TextStyle(fontSize:11)))),
     Flexible(child:TextButton(onPressed:()=>setState(()=>corner=null),child:Text(corner==null?'کل سطح':'گوشه '+(corner!+1).toString(),style:const TextStyle(fontSize:11)))),
     TextButton(onPressed:()=>setState(()=>step=step==1?3:1),child:Text(step.toInt().toString()+' px')),
    ]),
    Row(mainAxisAlignment:MainAxisAlignment.center,children:[
     IconButton(tooltip:'چپ',onPressed:()=>nudge(-1,0),icon:const Icon(Icons.arrow_back)),
     IconButton(tooltip:'بالا',onPressed:()=>nudge(0,-1),icon:const Icon(Icons.arrow_upward)),
     IconButton(tooltip:'پایین',onPressed:()=>nudge(0,1),icon:const Icon(Icons.arrow_downward)),
     IconButton(tooltip:'راست',onPressed:()=>nudge(1,0),icon:const Icon(Icons.arrow_forward)),
    ]),
    Padding(padding:const EdgeInsets.all(8),child:Row(children:[TextButton(onPressed:()=>setState((){place=widget.initial;corner=null;}),child:const Text('بازنشانی')),Expanded(child:FilledButton(onPressed:()=>Navigator.pop(context,place),child:const Text('اعمال پرسپکتیو')))])),
   ])));
 }
}
