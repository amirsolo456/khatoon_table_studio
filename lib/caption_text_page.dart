import 'dart:async';
import 'package:flutter/material.dart';
import 'offline_ai.dart';
import 'spatial_caption.dart';
import 'caption_text.dart';

class CaptionTextResult{
 final SpatialTrack track;final bool approximate;
 const CaptionTextResult(this.track,{this.approximate=false});
}
class CaptionTextPage extends StatefulWidget{
 final SpatialTrack initial;final String video;final double duration,playhead;
 const CaptionTextPage({super.key,required this.initial,required this.video,required this.duration,required this.playhead});
 @override State<CaptionTextPage> createState()=>_CaptionTextPageState();
}
class _CaptionTextPageState extends State<CaptionTextPage>{
 late final SpatialTrack track=widget.initial.copy(widget.duration);
 final vocabulary=TextEditingController();
 SpeechQuality quality=SpeechQuality.small;
 bool medium=false,checking=true,busy=false,approximate=false;
 late double pauseSeconds=track.speechPause;
 String status='';
 Timer? timer;int elapsed=0;AiStop? stop;
 @override void initState(){super.initState();vocabulary.text=track.speechVocabulary;approximate=track.speechApproximate;unawaited(check());}
 Future<void> check()async{
  final installed=await OfflineAi.hasMedium();
  if(!mounted)return;
  setState((){medium=installed;quality=installed?SpeechQuality.medium:SpeechQuality.small;checking=false;});
 }
 @override void dispose(){timer?.cancel();stop?.cancel();vocabulary.dispose();super.dispose();}
 Future<bool> replaceConfirm()async{
  if(track.cues.isEmpty)return true;
  return await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('جایگزینی متن زیرنویس؟'),content:const Text('فقط متن و زمان گفتار جایگزین می‌شوند؛ بازه‌های عمق و استایل حفظ خواهند شد.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('جایگزین'))]))==true;
 }
 void changePause(double value){
  setState((){
   pauseSeconds=value;track.speechPause=value;
   if(track.canRegroup){
    final cues=captionsFromSpeech(track.speechSource,widget.duration,pauseSeconds:value,maxCharacters:90,maxSeconds:7);
    installCaptions(track,cues,widget.duration);track.speechFingerprint=track.cueFingerprint;
    status='تعداد زیرنویس: ${cues.length}';
   }else if(track.cues.isNotEmpty){status='برای حفظ ویرایش‌های دستی، بازگروه‌بندی نیاز به ساخت مجدد دارد.';}
  });
 }
 void finish(){Navigator.pop(context,CaptionTextResult(track,approximate:approximate));}
 Future<void> generate()async{
  if(busy||checking||!await replaceConfirm()||!mounted)return;
  final token=AiStop();stop=token;
  setState((){busy=true;elapsed=0;status='استخراج صدا و بارگذاری مدل…';});
  timer=Timer.periodic(const Duration(seconds:1),(_){if(mounted)setState(()=>elapsed++);});
  bool estimated=false,success=false;
  try{
   final speech=await OfflineAi.transcribe(widget.video,widget.duration,(s){if(mounted&&!token.stopped)setState(()=>status=s);},stop:token,quality:quality,wordTiming:true,vocabulary:vocabulary.text,onApproximate:()=>estimated=true);
   token.check();
   final cues=captionsFromSpeech(speech,widget.duration,pauseSeconds:pauseSeconds,maxCharacters:90,maxSeconds:7);
   if(cues.isEmpty)throw StateError('متن معتبر برای زیرنویس پیدا نشد؛ مدل سبک یا ورود SRT را امتحان کنید.');
   if(!mounted)return;
   setState((){installCaptions(track,cues,widget.duration);track.speechSource..clear()..addAll(speech);track.speechPause=pauseSeconds;track.speechApproximate=estimated;track.speechVocabulary=vocabulary.text;track.speechFingerprint=track.cueFingerprint;approximate=estimated;status='تعداد زیرنویس: '+cues.length.toString();});
   success=true;
  }on AiCancelled{if(mounted)setState(()=>status='متوقف شد؛ متن قبلی حفظ شد.');}
  catch(e){if(mounted)setState(()=>status='تولید زیرنویس ناموفق: $e');}
  finally{timer?.cancel();if(mounted)setState((){busy=false;stop=null;});}
  if(success&&mounted){
   if(approximate){
    await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:const Text('زمان‌بندی تقریبی'),content:const Text('مدل متن گفتار را برگرداند اما زمان معتبر نداد. متن حفظ شده، ولی زمان‌ها بر اساس طول متن تخمین زده شده‌اند. قبل از خروجی آن‌ها را با صدای فیلم تطبیق دهید.'),actions:[FilledButton(onPressed:()=>Navigator.pop(ctx),child:const Text('متوجه شدم'))]));
   }
   if(mounted)setState(()=>status='تعداد زیرنویس: ${track.cues.length}؛ مکث را تغییر دهید یا اعمال را بزنید.');
  }
 }
 Future<void> importSrt()async{
  if(busy)return;
  String raw='',error='';
  final result=await showDialog<List<SpatialCue>>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,local)=>AlertDialog(title:const Text('ورود زیرنویس SRT'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
   const Text('متن فایل SRT تولیدشده در برنامه دیگر را کپی و اینجا وارد کنید. صدای فیلم از این برنامه به اینترنت ارسال نمی‌شود.'),
   TextFormField(minLines:5,maxLines:10,decoration:InputDecoration(labelText:'متن SRT',errorText:error.isEmpty?null:error),onChanged:(v)=>raw=v),
  ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),FilledButton(onPressed:(){try{Navigator.pop(ctx,parseCaptionSrt(raw,widget.duration));}catch(e){local(()=>error=e.toString());}},child:const Text('ورود'))])));
  if(result==null||!mounted||!await replaceConfirm()||!mounted)return;
  setState((){installCaptions(track,result,widget.duration);approximate=false;});finish();
 }
 double? parseTime(String value){
  const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩';
  for(var i=0;i<10;i++){value=value.replaceAll(fa[i],'$i').replaceAll(ar[i],'$i');}
  return double.tryParse(value.replaceAll('٫','.').trim());
 }
 Future<void> edit(SpatialCue? old)async{
  if(busy)return;
  final start=widget.playhead.clamp(0.0,(widget.duration-.001).clamp(0.0,widget.duration)).toDouble();
  String text=old?.text??'',a=(old?.start??start).toStringAsFixed(3),b=(old?.end??(start+2).clamp(0.0,widget.duration)).toStringAsFixed(3);
  String? error;
  final result=await showDialog<SpatialCue>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,local)=>AlertDialog(title:Text(old==null?'زیرنویس دستی':'ویرایش متن'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
   TextFormField(initialValue:text,maxLines:3,decoration:const InputDecoration(labelText:'متن'),onChanged:(v)=>text=v),
   TextFormField(initialValue:a,textDirection:TextDirection.ltr,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'شروع ثانیه'),onChanged:(v)=>a=v),
   TextFormField(initialValue:b,textDirection:TextDirection.ltr,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:'پایان ثانیه',errorText:error),onChanged:(v)=>b=v),
  ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),FilledButton(onPressed:(){
   final s=parseTime(a),e=parseTime(b);
   if(s==null||e==null||!SpatialCue(text,s,e).valid(widget.duration)||track.cues.any((c)=>!identical(c,old)&&s<c.end&&e>c.start)){local(()=>error='متن و زمان معتبر بدون هم‌پوشانی لازم است.');return;}
   Navigator.pop(ctx,SpatialCue(text.trim(),s,e,placement:old?.placement));
  },child:const Text('ذخیره'))])));
  if(!mounted||result==null)return;
  setState((){
   final list=[...track.cues];if(old!=null)list.remove(old);list.add(result);list.sort((a,b)=>a.start.compareTo(b.start));
   installCaptions(track,list,widget.duration);
  });
 }
 @override Widget build(BuildContext context)=>PopScope(canPop:!busy,child:Scaffold(
  appBar:AppBar(title:const Text('مرحله ۱ • گفتار و متن'),actions:[TextButton(onPressed:busy?null:finish,child:const Text('اعمال'))]),
  body:SafeArea(child:ListView(padding:const EdgeInsets.all(14),children:[
   const Text('ابتدا زیرنویس فارسی را بسازید؛ بعد روی تایم‌لاین، محیط و پرسپکتیو هر قسمت را تعیین کنید.'),
   const SizedBox(height:12),
   DropdownButtonFormField<SpeechQuality>(key:ValueKey(quality),initialValue:quality,decoration:const InputDecoration(labelText:'مدل آفلاین'),items:[
    const DropdownMenuItem(value:SpeechQuality.small,child:Text('Small • سریع‌تر')),
    DropdownMenuItem(value:SpeechQuality.medium,enabled:medium,child:Text(medium?'Medium • دقیق‌تر':'Medium • نصب نشده')),
   ],onChanged:busy||checking?null:(v){if(v!=null)setState(()=>quality=v);}),
   if(!medium&&!checking)const Text('مدل دقیق اختیاری: install-speech-model.ps1',style:TextStyle(fontSize:11)),
   TextField(controller:vocabulary,enabled:!busy,maxLength:250,maxLines:2,decoration:const InputDecoration(labelText:'واژه‌های کمکی اختیاری',hintText:'همو، هترو، افشاری؛ غلط=درست')),
   const Text('برای اصلاح قطعی یک واژه، غلط=درست بنویسید؛ مثلاً اترو=هترو. این قاعده در سراسر متن اعمال می‌شود.',style:TextStyle(fontSize:11)),
   Align(alignment:AlignmentDirectional.centerStart,child:TextButton(onPressed:busy?null:()=>vocabulary.text=OfflineAi.livestockPrompt,child:const Text('واژه‌های آماده دامداری'))),
   Text('مکث بین سطرها: '+pauseSeconds.toStringAsFixed(1)+' ثانیه'),
   Slider(min:.2,max:3,divisions:28,value:pauseSeconds,onChanged:busy?null:changePause),
   const Text('مکث کمتر = سطرهای کوتاه‌تر. پایان جمله و طول زیاد نیز سطر را جدا می‌کنند. پس از تشخیص، تغییر مکث بدون اجرای دوباره مدل اعمال می‌شود.',style:TextStyle(fontSize:11)),
   FilledButton.icon(onPressed:busy||checking?null:generate,icon:const Icon(Icons.subtitles),label:const Text('ساخت زیرنویس و نمایش روی فیلم')),
   OutlinedButton.icon(onPressed:busy?null:importSrt,icon:const Icon(Icons.file_open),label:const Text('ورود SRT بدون API Key')),
   if(busy)...[const LinearProgressIndicator(),Row(children:[Expanded(child:Text('$elapsed ثانیه')),TextButton(onPressed:stop?.stopped==true?null:(){stop?.cancel();setState(()=>status='درخواست توقف؛ تا پایان پردازش بومی ممکن است زمان ببرد.');},child:const Text('توقف'))])],
   if(status.isNotEmpty)SelectableText(status),
   const Divider(),
   Row(children:[Expanded(child:Text('متن زیرنویس‌ها (${track.cues.length})')),IconButton(tooltip:'زیرنویس دستی',onPressed:busy||track.cues.length>=300?null:()=>edit(null),icon:const Icon(Icons.add))]),
   for(final c in track.cues)ListTile(title:Text(c.text),subtitle:Text('${c.start.toStringAsFixed(2)} – ${c.end.toStringAsFixed(2)}s',textDirection:TextDirection.ltr),trailing:Row(mainAxisSize:MainAxisSize.min,children:[
    IconButton(tooltip:'ویرایش',onPressed:busy?null:()=>edit(c),icon:const Icon(Icons.edit)),
    IconButton(tooltip:'حذف',onPressed:busy?null:()=>setState(()=>track.cues.remove(c)),icon:const Icon(Icons.delete_outline)),
   ])),
  ])),
  bottomNavigationBar:SafeArea(top:false,child:Padding(padding:const EdgeInsets.all(8),child:FilledButton(onPressed:busy?null:finish,child:const Text('اعمال متن و بازگشت به تایم‌لاین')))),
 ));
}
