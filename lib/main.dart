import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';
import 'table_model.dart';

void main() => runApp(const StudioApp());
const bridge = MethodChannel('ir.khatoon/table');
class StudioApp extends StatelessWidget {
  const StudioApp({super.key});
  @override Widget build(BuildContext context) => MaterialApp(debugShowCheckedModeBanner:false, title:'جدول‌ساز خاتون', locale:const Locale('fa'), supportedLocales:const [Locale('fa'),Locale('en')],localizationsDelegates:GlobalMaterialLocalizations.delegates,theme:ThemeData(useMaterial3:true,colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xff087e83))),home:const Editor());
}
class Editor extends StatefulWidget { const Editor({super.key}); @override State<Editor> createState()=>_EditorState(); }
class _EditorState extends State<Editor> {
  VideoPlayerController? player; String? path; TableDraft? draft;
  bool busy=false, guide=true, exporting=false; String status='یک فیلم انتخاب کنید'; double progress=0;
  Timer? ticker;
  double get duration => (player?.value.duration.inMilliseconds??0)/1000;
  double get time => (player?.value.position.inMilliseconds??0)/1000;
  @override void dispose(){ticker?.cancel();player?.dispose();super.dispose();}
  void message(String s){if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  String error(Object e)=>e is PlatformException ? (e.message??e.code):e.toString();
  Future<void> importVideo() async {
    setState(()=>busy=true); VideoPlayerController? candidate;
    try { final file=await ImagePicker().pickVideo(source:ImageSource.gallery); if(file==null)return;
      candidate=VideoPlayerController.file(File(file.path)); await candidate.initialize();
      if(candidate.value.duration.inMilliseconds<=0)throw StateError('مدت فیلم نامعتبر است');
      if(!mounted)return; final old=player;
      setState((){player=candidate;path=file.path;draft=TableDraft(duration);guide=true;status='جدول را تنظیم کنید یا تحلیل هوشمند را بزنید';});candidate=null;await old?.dispose();
    } catch(e){message(error(e));} finally{await candidate?.dispose();if(mounted)setState(()=>busy=false);}
  }
  Future<String?> askKey() async {
    String key=''; return showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('تحلیل هوشمند'),content:Column(mainAxisSize:MainAxisSize.min,children:[const Text('صدا و حداکثر چهار فریم نمونه به OpenAI ارسال می‌شود. کلید فقط برای همین درخواست استفاده می‌شود. API هزینه مستقل دارد.'),TextField(obscureText:true,textDirection:TextDirection.ltr,onChanged:(v)=>key=v,decoration:const InputDecoration(labelText:'API key'))]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(ctx,key.trim()),child:const Text('تحلیل'))]));
  }
  Future<void> analyze() async {
    final key=await askKey();if(key==null||key.isEmpty||!mounted)return;
    await player!.pause();setState((){busy=true;status='در حال تحلیل گفتار و فریم‌ها…';});
    try{final result=await bridge.invokeMethod<String>('suggest',{'path':path,'key':key,'duration':duration});if(result==null)throw StateError('پاسخ خالی');
      final proposal=TableDraft.fromJson(jsonDecode(result) as Map<String,dynamic>,duration);if(!mounted)return;
      final accept=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text(proposal.needed?'پیشنهاد هوش مصنوعی':'جدول ضروری تشخیص داده نشد'),content:SizedBox(width:360,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[Text(proposal.reason),if(proposal.needed)...[const SizedBox(height:12),Text(proposal.title),Text(proposal.headers.join(' | ')),for(final row in proposal.rows)Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Text(row.map((c)=>'${c.text} (${c.at.toStringAsFixed(2)}s)').join(' | '))),AspectRatio(aspectRatio:player!.value.aspectRatio,child:Stack(fit:StackFit.expand,children:[const ColoredBox(color:Color(0xff34434a)),CustomPaint(painter:OverlayPainter(proposal,proposal.end,true))]))]]))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('رد؛ ادامه دستی')),if(proposal.needed)FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('قبول و ویرایش'))]));
      if(mounted)setState((){if(accept==true){draft=proposal;guide=true;}status=accept==true?'پیشنهاد پذیرفته شد؛ متن و زمان‌ها را بررسی کنید':'جدول دستی قبلی حفظ شد';});
    }catch(e){if(mounted){setState(()=>status='تحلیل ناموفق؛ حالت دستی در دسترس است');message(error(e));}}finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> export() async {
    if(draft!.end<=draft!.start){message('بازه نمایش جدول نامعتبر است');return;}
    await player!.pause();if(!mounted)return;setState((){busy=true;exporting=true;progress=0;guide=false;status='در حال خروجی گرفتن…';});
    ticker=Timer.periodic(const Duration(milliseconds:500),(_)async{try{final p=await bridge.invokeMethod<int>('progress');if(mounted&&exporting&&p!=null&&p>=0)setState(()=>progress=p/100);}catch(_){} });
    try{final saved=await bridge.invokeMethod<String>('export',{'path':path,'duration':duration,'table':jsonEncode(draft!.toJson())});if(mounted){setState(()=>status='فیلم در گالری ذخیره شد');message(saved??'خروجی ذخیره شد');}}catch(e){if(mounted){setState(()=>status='خروجی تکمیل نشد');message(error(e));}}finally{ticker?.cancel();if(mounted)setState((){busy=false;exporting=false;});}
  }
  Future<void> editCell(int r,int c) async {
    final m=draft!; final cell=r==0?null:m.rows[r-1][c];String text=r==0?m.headers[c]:cell!.text;double at=cell?.at??0;String raw=at.toStringAsFixed(2);
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,local)=>AlertDialog(title:Text(r==0?'عنوان ستون ${c+1}':'سطر $r، ستون ${c+1}'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextFormField(initialValue:text,maxLines:2,onChanged:(v)=>text=v,decoration:const InputDecoration(labelText:'متن خانه')),if(cell!=null)...[const SizedBox(height:12),TextFormField(key:ValueKey(raw=='@'?'now':'time'),initialValue:raw,keyboardType:const TextInputType.numberWithOptions(decimal:true),textDirection:TextDirection.ltr,onChanged:(v)=>raw=v,decoration:const InputDecoration(labelText:'ثانیه نمایش')),TextButton(onPressed:(){raw=time.toStringAsFixed(2);Navigator.pop(ctx,true);},child:const Text('ثبت متن در زمان فعلی فیلم'))]]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('ذخیره'))])));
    if(ok==true&&mounted){setState((){if(r==0){m.headers[c]=text;}else{cell!.text=text;cell.at=bounded(parseTime(raw)??at,m.start,m.end);}});}
  }
  double? parseTime(String s){const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩';for(var i=0;i<10;i++){s=s.replaceAll(fa[i],'$i').replaceAll(ar[i],'$i');}return double.tryParse(s.replaceAll('٫','.').trim());}
  Widget slider(String label,double value,double min,double max,ValueChanged<double> onChange)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[Text('$label: ${value.toStringAsFixed(2)}'),Slider(value:bounded(value,min,max),min:min,max:max,onChanged:busy||max<=min?null:(v)=>setState(()=>onChange(v)))]);
  Widget count(String name,int value,int max,ValueChanged<int> update)=>Expanded(child:DropdownButtonFormField<int>(key:ValueKey('$name-$value'),initialValue:value,decoration:InputDecoration(labelText:name),items:List.generate(max,(i)=>DropdownMenuItem(value:i+1,child:Text('${i+1}'))),onChanged:busy?null:(v){if(v!=null)setState(()=>update(v));}));
  @override Widget build(BuildContext context){final p=player,m=draft;return Scaffold(appBar:AppBar(title:const Text('جدول‌ساز خاتون'),actions:[IconButton(onPressed:busy?null:importVideo,icon:const Icon(Icons.video_library),tooltip:'وارد کردن فیلم')]),body:SafeArea(child:p==null||m==null?Center(child:Column(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.video_library_outlined,size:72),const SizedBox(height:16),FilledButton.icon(onPressed:busy?null:importVideo,icon:const Icon(Icons.add),label:const Text('انتخاب فیلم از گالری')),if(busy)const CircularProgressIndicator()])):ListView(padding:const EdgeInsets.all(14),children:[Text(status),if(busy)LinearProgressIndicator(value:exporting?progress:null),if(exporting)TextButton(onPressed:()async{try{await bridge.invokeMethod('cancel');}catch(e){message(error(e));}},child:const Text('لغو خروجی')),
      Row(children:[Expanded(child:FilledButton.tonalIcon(onPressed:busy?null:analyze,icon:const Icon(Icons.auto_awesome),label:const Text('پیشنهاد هوش مصنوعی'))),const SizedBox(width:8),Expanded(child:OutlinedButton(onPressed:busy?null:()async{final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('ساخت جدول خالی؟'),content:const Text('جدول فعلی پاک می‌شود.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('ساخت'))]));if(yes==true&&mounted)setState((){draft=TableDraft(duration);guide=true;});},child:const Text('جدول دستی جدید')))]),
      const SizedBox(height:10),Text('پیش‌نمایش • برای جابه‌جایی، جدول را بکشید',style:Theme.of(context).textTheme.titleSmall),
      Center(child:ConstrainedBox(constraints:const BoxConstraints(maxHeight:430),child:AspectRatio(aspectRatio:p.value.aspectRatio,child:LayoutBuilder(builder:(ctx,b)=>ValueListenableBuilder<VideoPlayerValue>(valueListenable:p,builder:(ctx,v,_)=>Stack(fit:StackFit.expand,children:[VideoPlayer(p),CustomPaint(painter:OverlayPainter(m,v.position.inMilliseconds/1000,guide)),if(guide&&!busy)Positioned(left:m.x*b.maxWidth,top:m.y*b.maxHeight,width:m.w*b.maxWidth,height:m.h*b.maxHeight,child:GestureDetector(behavior:HitTestBehavior.translucent,onPanUpdate:(d)=>setState((){m.x+=d.delta.dx/b.maxWidth;m.y+=d.delta.dy/b.maxHeight;m.normalize(duration);}))) ])))))),
      ValueListenableBuilder<VideoPlayerValue>(valueListenable:p,builder:(ctx,v,_)=>Row(children:[IconButton(onPressed:busy?null:()async{if(v.isPlaying){await p.pause();}else{setState(()=>guide=false);await p.play();}},icon:Icon(v.isPlaying?Icons.pause:Icons.play_arrow)),Expanded(child:Slider(min:0,max:duration,value:bounded(v.position.inMilliseconds/1000,0,duration),onChanged:busy?null:(s)=>p.seekTo(Duration(milliseconds:(s*1000).round())))),Text('${(v.position.inMilliseconds/1000).toStringAsFixed(1)} / ${duration.toStringAsFixed(1)}') ])),
      SwitchListTile(value:guide,onChanged:busy?null:(v)=>setState(()=>guide=v),title:const Text('راهنمای موقعیت (نمایش کادر و همه متن‌ها)')),
      const Divider(),Text('ساختار جدول',style:Theme.of(context).textTheme.titleLarge),Row(children:[count('سطر داده',m.rows.length,10,(n)=>m.resize(n,m.headers.length)),const SizedBox(width:12),count('ستون',m.headers.length,5,(n)=>m.resize(m.rows.length,n))]),TextFormField(key:ObjectKey(m),initialValue:m.title,enabled:!busy,onChanged:(v)=>setState(()=>m.title=v),decoration:const InputDecoration(labelText:'عنوان کلی جدول (اختیاری)')),
      slider('عرض نسبی',m.w,.15,1,(v){m.w=v;m.normalize(duration);}),slider('ارتفاع نسبی',m.h,.08,1,(v){m.h=v;m.normalize(duration);}),slider('شفافیت پس‌زمینه',m.opacity,.1,1,(v)=>m.opacity=v),slider('شروع جدول (ثانیه)',m.start,0,m.end,(v){m.start=v;m.normalize(duration);}),slider('پایان جدول (ثانیه)',m.end,m.start,duration,(v){m.end=v;m.normalize(duration);}),
      const Divider(),Text('خانه‌ها و زمان نمایش',style:Theme.of(context).textTheme.titleLarge),const Text('روی هر خانه بزنید. ستون سمت راست می‌تواند عنوان سطر باشد.'),SingleChildScrollView(scrollDirection:Axis.horizontal,child:DataTable(columnSpacing:12,columns:List.generate(m.headers.length,(c)=>DataColumn(label:InkWell(onTap:busy?null:()=>editCell(0,c),child:Text(m.headers[c].isEmpty?'عنوان ${c+1}':m.headers[c])))),rows:List.generate(m.rows.length,(r)=>DataRow(cells:List.generate(m.headers.length,(c){final cell=m.rows[r][c];return DataCell(SizedBox(width:100,child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[Text(cell.text.isEmpty?'—':cell.text,maxLines:1,overflow:TextOverflow.ellipsis),Text('${cell.at.toStringAsFixed(2)}s',style:Theme.of(context).textTheme.labelSmall)])),onTap:busy?null:()=>editCell(r+1,c));}))))),const SizedBox(height:20),FilledButton.icon(onPressed:busy?null:export,icon:const Icon(Icons.save_alt),label:const Text('خروجی MP4 به گالری'))] )));}
}
class OverlayPainter extends CustomPainter {
  final TableDraft m;final double t;final bool guide;OverlayPainter(this.m,this.t,this.guide);
  @override void paint(Canvas canvas,Size s){if(!guide&&(t<m.start||t>m.end))return;final x=m.x*s.width,y=m.y*s.height,w=m.w*s.width,h=m.h*s.height;final titleH=m.title.isEmpty?0.0:h/(m.rows.length+2);final ch=(h-titleH)/(m.rows.length+1),cw=w/m.headers.length;final paint=Paint()..color=Color.fromARGB((255*m.opacity).round(),14,35,41);canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x,y,w,h),Radius.circular(s.width*.014)),paint);const gold=Color(0xffffd66a);if(titleH>0)label(canvas,m.title,Rect.fromLTWH(x,y,w,titleH),gold);for(var r=0;r<=m.rows.length;r++){for(var c=0;c<m.headers.length;c++){final rect=Rect.fromLTWH(x+w-(c+1)*cw,y+titleH+r*ch,cw,ch);if(r==0){canvas.drawRect(rect,Paint()..color=Color.fromARGB((180*m.opacity).round(),36,83,89));}canvas.drawRect(rect,Paint()..color=const Color(0xff659a9e)..style=PaintingStyle.stroke..strokeWidth=(s.width*.0014).clamp(.5,100).toDouble());if(r==0){label(canvas,m.headers[c],rect,gold);}else{final cell=m.rows[r-1][c];if(guide||t>=cell.at){final a=guide?1.0:bounded((t-cell.at)/.22+.12,0,1);label(canvas,cell.text,rect,Colors.white.withAlpha((255*a).round()));}}}}if(guide)canvas.drawRect(Rect.fromLTWH(x,y,w,h),Paint()..color=gold..strokeWidth=2..style=PaintingStyle.stroke);}
  void label(Canvas canvas,String text,Rect r,Color color){if(text.isEmpty)return;double size=(r.height*.45).clamp(3,r.width*.21>3?r.width*.21:3).toDouble();TextPainter tp=TextPainter(textDirection:TextDirection.rtl,textAlign:TextAlign.center,maxLines:2,ellipsis:'…');for(var i=0;i<8;i++){tp.text=TextSpan(text:text,style:TextStyle(color:color,fontSize:size,fontWeight:FontWeight.bold));tp.layout(maxWidth:r.width*.94);if(tp.height<=r.height*.92)break;size*=.82;}canvas.save();canvas.clipRect(r);tp.paint(canvas,Offset(r.left+(r.width-tp.width)/2,r.top+(r.height-tp.height)/2));canvas.restore();tp.dispose();}
  @override bool shouldRepaint(covariant OverlayPainter oldDelegate)=>true;
}
