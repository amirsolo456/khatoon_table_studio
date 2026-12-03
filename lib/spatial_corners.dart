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
class SpatialCornersPage extends StatefulWidget{
 final Uint8List image;
 final double aspect;
 final SurfacePlacement initial;
 final SpatialTrack track;
 final String text;
 const SpatialCornersPage({super.key,required this.image,required this.aspect,required this.initial,required this.track,required this.text});
 @override State<SpatialCornersPage> createState()=>_SpatialCornersPageState();
}
class _SpatialCornersPageState extends State<SpatialCornersPage>{
 late SurfacePlacement place=widget.initial;
 @override Widget build(BuildContext context){
  return Scaffold(appBar:AppBar(title:const Text('پرسپکتیو چهار گوشه'),actions:[TextButton(onPressed:()=>Navigator.pop(context,place),child:const Text('اعمال'))]),
   body:SafeArea(child:Column(children:[
    const Padding(padding:EdgeInsets.all(12),child:Text('چهار دستگیره را روی گوشه‌های محل نوشته بکشید. ضلع دور و نزدیک را با خطوط واقعی میز یا دیوار هماهنگ کنید.')),
    Expanded(child:Center(child:AspectRatio(aspectRatio:widget.aspect>0?widget.aspect:1,child:LayoutBuilder(builder:(ctx,box){
     final w=box.maxWidth,h=box.maxHeight;
     return Stack(clipBehavior:Clip.none,fit:StackFit.expand,children:[
      Image.memory(widget.image,fit:BoxFit.fill),
      CustomPaint(painter:SpatialPreviewPainter(widget.track,SpatialCue(widget.text,0,1,placement:place))),
      CustomPaint(painter:SurfaceGuidePainter([place])),
      for(var i=0;i<4;i++)Positioned(
       left:place.quad[i*2]*w-19,top:place.quad[i*2+1]*h-19,width:38,height:38,
       child:GestureDetector(behavior:HitTestBehavior.opaque,onPanUpdate:(e)=>setState((){
        place=place.moveCorner(i,place.quad[2*i]+e.delta.dx/w,place.quad[2*i+1]+e.delta.dy/h);
       }),child:Center(child:Container(width:24,height:24,decoration:BoxDecoration(color:const Color(0xff00695c),shape:BoxShape.circle,border:Border.all(color:Colors.white,width:2)),child:Center(child:Text((i+1).toString(),style:const TextStyle(color:Colors.white,fontSize:11,fontWeight:FontWeight.bold)))))),
      ),
     ]);
    })))),
    Padding(padding:const EdgeInsets.all(8),child:Row(children:[
     TextButton(onPressed:()=>setState(()=>place=widget.initial),child:const Text('بازنشانی')),
     Expanded(child:FilledButton(onPressed:()=>Navigator.pop(context,place),child:const Text('اعمال پرسپکتیو'))),
    ])),
   ])));
 }
}
