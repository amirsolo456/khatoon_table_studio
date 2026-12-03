import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'offline_ai.dart';
import 'spatial_caption.dart';
import 'spatial_painter.dart';
import 'spatial_corners.dart';
import 'persian_fonts.dart';

class SpatialResult{
  final SpatialTrack track;
  final bool tableVisible;
  const SpatialResult(this.track,this.tableVisible);
}
class SpatialEditorPage extends StatefulWidget{
  final SpatialTrack initial;
  final bool tableVisible;
  final String video;
  final double duration,playhead,aspect;
  final double? regionStart,regionEnd;
  bool get scoped=>regionStart!=null&&regionEnd!=null;
  const SpatialEditorPage({super.key,required this.initial,required this.tableVisible,required this.video,required this.duration,required this.playhead,required this.aspect,this.regionStart,this.regionEnd});
  @override State<SpatialEditorPage> createState()=>_SpatialEditorPageState();
}
class _SpatialEditorPageState extends State<SpatialEditorPage>{
  late final SpatialTrack track=widget.initial.copy(widget.duration);
  late bool tableVisible=widget.tableVisible;
  double get lo=>widget.regionStart??0.0;
  double get hi=>widget.regionEnd==null?widget.duration:(widget.regionEnd!-.001).clamp(lo,widget.duration).toDouble();
  late double frameTime=widget.playhead.clamp(lo,hi).toDouble();
  late double aspect=widget.aspect;
  Uint8List? frame;
  bool busy=false,scanning=false,stopScan=false,vision=false;
  int visionEpoch=0,elapsed=0;
  Timer? visionTimer,speechTimer;
  AiStop? speechStop;
  int speechElapsed=0;
  bool mediumInstalled=false;
  SpeechQuality speechQuality=SpeechQuality.small;
  bool wordTiming=false;
  final vocabularyController=TextEditingController();
  bool checkingSpeechModels=true;
  String status='',scene='unknown';
  int? tablePixels,maskPixels;
  List<SurfacePlacement> candidates=[];
  SpatialCue? selected;
  bool individual=false,showSurfaces=true,moveSurface=false;
  double skew=0,taper=0;
  static const _bridge=MethodChannel('ir.khatoon/table');
  @override void initState(){
    super.initState();
    if(track.cues.isNotEmpty){selected=track.at(frameTime)??track.cues.first;individual=!widget.scoped&&selected!.placement!=null;if(!widget.scoped&&track.at(frameTime)==null)frameTime=(selected!.start+selected!.end)/2;}
    WidgetsBinding.instance.addPostFrameCallback((_) {if(mounted)loadFrame();});
    if(!widget.scoped)unawaited(checkSpeechModels());
  }
  Future<void> checkSpeechModels()async{
    final installed=await OfflineAi.hasMedium();
    if(mounted)setState((){checkingSpeechModels=false;mediumInstalled=installed;speechQuality=installed?SpeechQuality.medium:SpeechQuality.small;});
  }
  @override void dispose(){vocabularyController.dispose();speechTimer?.cancel();speechStop?.cancel();visionTimer?.cancel();if(vision)unawaited(_bridge.invokeMethod<void>('sceneCancel').catchError((Object _){}));unawaited(_bridge.invokeMethod<void>('sceneRelease').catchError((Object _){}));super.dispose();}
  SurfacePlacement get placement=>individual&&selected!=null?(selected!.placement??track.placement):track.placement;
  SpatialCue get example=>SpatialCue((widget.scoped?track.at(frameTime)?.text??selected?.text:selected?.text)??'نمونه زیرنویس فارسی',0,1,placement:placement);
  void setPlacement(SurfacePlacement p){
    setState((){if(individual&&selected!=null){selected!.placement=p;}else{track.placement=p;}});
  }
  void startVisionClock(){
    visionTimer?.cancel();elapsed=0;
    visionTimer=Timer.periodic(const Duration(seconds:1),(_)async{
      if(!mounted||!vision)return;
      setState(()=>elapsed++);
      try{
        final stage=await _bridge.invokeMethod<String>('sceneStatus');
        if(mounted&&vision)setState(()=>status=const {'frame':'خواندن فریم…','segmentation':'تشخیص سطوح…','depth':'تشخیص عمق…','geometry':'محاسبه جایگاه…'}[stage]??status);
      }catch(_){}
    });
  }
  void cancelVision(){
    if(!vision)return;
    visionEpoch++;stopScan=true;visionTimer?.cancel();
    unawaited(_bridge.invokeMethod<void>('sceneCancel').catchError((Object _){}));
    setState((){busy=false;vision=false;scanning=false;status='توقف درخواست شد؛ تا آزادسازی موتور ممکن است تحلیل مجدد موقتاً در دسترس نباشد.';});
  }
  Future<void> loadFrame({bool analyze=false,bool detailed=false})async{
    if(busy)return;
    final epoch=++visionEpoch;
    setState((){busy=true;vision=true;status=analyze?'تحلیل آفلاین محیط…':'خواندن فریم…';candidates=[];scene='unknown';tablePixels=null;maskPixels=null;});
    startVisionClock();
    try{
      final r=await _bridge.invokeMapMethod<String,dynamic>('sceneInspect',{'path':widget.video,'time':frameTime,'analyze':analyze,'detailed':detailed}).timeout(Duration(seconds:analyze?(detailed?125:60):20));
      if(!mounted||epoch!=visionEpoch)return;
      if(r==null||r['frame'] is! Uint8List)throw StateError('فریم در دسترس نیست');
      setState((){
        frame=r['frame'] as Uint8List;aspect=(r['aspect'] as num?)?.toDouble()??aspect;
        candidates=(r['candidates'] as List? ?? []).whereType<Map>().map(SurfacePlacement.fromJson).where((p)=>p.type!='manual').toList();
        scene=r['scene']?.toString()??'unknown';
        tablePixels=(r['tablePixels'] as num?)?.toInt();maskPixels=(r['maskPixels'] as num?)?.toInt();
        if(analyze)showSurfaces=true;
        status=analyze?(candidates.isEmpty?'سطح مطمئن پیدا نشد؛ چهار گوشه را روی سطح واقعی تنظیم کنید.':'سطح پیشنهادی را از روی تصویر یا فهرست انتخاب کنید.') :'';
      });
    }on TimeoutException{if(mounted&&epoch==visionEpoch){cancelVision();setState(()=>status='مهلت تحلیل پایان یافت؛ تنظیم دستی در دسترس است.');}}
    catch(e){if(mounted&&epoch==visionEpoch)setState(()=>status='$e');}
    finally{if(mounted&&epoch==visionEpoch){visionTimer?.cancel();setState((){busy=false;vision=false;});}}
  }
  Future<void> transcribe()async{
    if(busy)return;
    if(track.cues.isNotEmpty){
      final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('جایگزینی زیرنویس‌ها؟'),content:const Text('متن و زمان‌های فعلی زیرنویس با متن جدید جایگزین می‌شوند.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('تولید'))]));
      if(yes!=true||!mounted)return;
    }
    bool refresh=false;
    final stop=AiStop(),quality=speechQuality,words=wordTiming,prompt=vocabularyController.text;
    setState((){busy=true;speechStop=stop;speechElapsed=0;status='آماده‌سازی تشخیص گفتار…';});
    speechTimer?.cancel();speechTimer=Timer.periodic(const Duration(seconds:1),(_){if(mounted)setState(()=>speechElapsed++);});
    try{
      final speech=await OfflineAi.transcribe(widget.video,widget.duration,(s){if(mounted&&!stop.stopped)setState(()=>status=s);},stop:stop,quality:quality,wordTiming:words,vocabulary:prompt);
      stop.check();
      final cues=captionsFromSpeech(speech,widget.duration);
      if(!mounted)return;
      if(cues.isEmpty){setState(()=>status='متن زمان‌دار پیدا نشد؛ زیرنویس دستی در دسترس است.');return;}
      setState((){
        track.cues..clear()..addAll(cues);selected=cues.first;individual=false;frameTime=(selected!.start+selected!.end)/2;refresh=true;
        status='${cues.length} زیرنویس تولید شد؛ متن و زمان‌ها را بازبینی کنید.';
      });
    }on AiCancelled{if(mounted)setState(()=>status='تشخیص متوقف شد؛ زیرنویس قبلی حفظ شد.');}catch(e){if(mounted)setState(()=>status='$e');}
    finally{speechTimer?.cancel();if(mounted){setState((){busy=false;speechStop=null;});if(refresh)await loadFrame();}}
  }
  Future<void> scanVideo()async{
    if(busy||track.cues.isEmpty)return;
    String surface=candidates.any((p)=>p.type=='table')?'table':placement.type=='manual'?'table':placement.type;
    final chosen=await showDialog<String>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,local)=>AlertDialog(
      title:const Text('اسنپ چندفریمی'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        const Text('حداکثر ۳ فریم در زمان زیرنویس‌ها بررسی می‌شود. فقط زیرنویس‌هایی که نزدیک فریم بررسی‌شده‌اند و سطح انتخابی پیدا شده، جایگاه مستقل می‌گیرند. سایر جایگاه‌ها حفظ می‌شوند.'),
        DropdownButtonFormField<String>(initialValue:surface,items:surfaceLabels.entries.where((e)=>e.key!='manual').map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value))).toList(),onChanged:(v){if(v!=null)local(()=>surface=v);}),
      ]),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(ctx,surface),child:const Text('تحلیل و اسنپ'))],
    )));
    if(chosen==null||!mounted||busy)return;
    final ordered=[...track.cues]..sort((a,b)=>a.start.compareTo(b.start));
    final n=ordered.length<3?ordered.length:3;
    final targets=List.generate(n,(i)=>ordered[n==1?0:(i*(ordered.length-1)/(n-1)).round()]);
    final samples=<({double time,SurfacePlacement? place})>[];
    final epoch=++visionEpoch;
    setState((){busy=true;vision=true;scanning=true;stopScan=false;status='تحلیل چند فریم…';candidates=[];});
    startVisionClock();
    String? failure;
    try{
      for(var i=0;i<targets.length;i++){
        if(stopScan||!mounted||epoch!=visionEpoch)break;
        final t=(targets[i].start+targets[i].end)/2;
        setState(()=>status='تحلیل فریم ${i+1} از $n');
        final r=await _bridge.invokeMapMethod<String,dynamic>('sceneInspect',{'path':widget.video,'time':t,'analyze':true,'detailed':false}).timeout(const Duration(seconds:60));
        if(!mounted||epoch!=visionEpoch)break;
        final found=(r?['candidates'] as List? ?? []).whereType<Map>().map(SurfacePlacement.fromJson).where((p)=>p.type==chosen).toList();
        samples.add((time:t,place:found.isEmpty?null:found.first));
      }
    }catch(e){failure='$e';if(e is TimeoutException&&mounted&&epoch==visionEpoch)unawaited(_bridge.invokeMethod<void>('sceneCancel').catchError((Object _){}));}
    finally{
      if(mounted&&epoch==visionEpoch){visionTimer?.cancel();setState((){
        var applied=0;
        for(final cue in ordered){
          if(samples.isEmpty)break;
          final t=(cue.start+cue.end)/2;
          final nearest=samples.reduce((a,b)=>(a.time-t).abs()<=(b.time-t).abs()?a:b);
          // Never extrapolate to distant, unchecked parts of the film.
          if(nearest.place!=null&&(nearest.time-t).abs()<=1.5){cue.placement=nearest.place;applied++;}
        }
        individual=selected?.placement!=null;
        busy=false;vision=false;scanning=false;
        status='اسنپ $applied از ${ordered.length} زیرنویس؛ ${stopScan?'متوقف شد.':'بخش‌های بررسی‌نشده حفظ شدند. برای دیدن پیشنهادهای فریم فعلی، تحلیل سریع را بزنید.'}${failure==null?'':'\n$failure'}';
      });}
    }
  }
  Future<void> editCorners()async{
    final image=frame;if(image==null||busy)return;
    final result=await Navigator.push<SurfacePlacement>(context,MaterialPageRoute(builder:(_)=>SpatialCornersPage(
      image:image,aspect:aspect,initial:placement,track:track,text:example.text)));
    if(mounted&&result!=null){setPlacement(result);setState(()=>showSurfaces=false);}
  }
  void select(SpatialCue cue){
    setState((){selected=cue;individual=cue.placement!=null;frameTime=(cue.start+cue.end)/2;skew=0;taper=0;});
    loadFrame();
  }
  double? parse(String s){
    const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩';
    for(var i=0;i<10;i++){s=s.replaceAll(fa[i],'$i').replaceAll(ar[i],'$i');}
    return double.tryParse(s.replaceAll('٫','.').trim());
  }
  Future<void> editCue(SpatialCue? old)async{
    if(busy)return;
    String text=old?.text??'',a=(old?.start??frameTime.clamp(0,widget.duration-.001)).toStringAsFixed(3),b=(old?.end??(frameTime+2).clamp(.001,widget.duration)).toStringAsFixed(3);
    String? error;
    final result=await showDialog<SpatialCue>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,local)=>AlertDialog(title:Text(old==null?'زیرنویس جدید':'ویرایش زیرنویس'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      TextFormField(initialValue:text,maxLines:3,decoration:const InputDecoration(labelText:'متن فارسی'),onChanged:(v)=>text=v),
      TextFormField(initialValue:a,textDirection:TextDirection.ltr,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'شروع (ثانیه)'),onChanged:(v)=>a=v),
      TextFormField(initialValue:b,textDirection:TextDirection.ltr,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:'پایان (ثانیه)',errorText:error),onChanged:(v)=>b=v),
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),FilledButton(onPressed:(){
      final s=parse(a),e=parse(b);if(s==null||e==null||!SpatialCue(text,s,e).valid(widget.duration)){local(()=>error='متن و بازه معتبر لازم است');return;}
      if(track.cues.any((c)=>!identical(c,old)&&s<c.end&&e>c.start)){local(()=>error='این زمان با زیرنویس دیگری تداخل دارد');return;}
      Navigator.pop(ctx,SpatialCue(text.trim(),s,e,placement:old?.placement));
    },child:const Text('ذخیره'))])));
    if(result==null||!mounted)return;
    setState((){
      if(old!=null)track.cues.remove(old);
      track.cues.add(result);track.cues.sort((a,b)=>a.start.compareTo(b.start));
      selected=result;individual=result.placement!=null;frameTime=(result.start+result.end)/2;
    });
    loadFrame();
  }
  Widget valueSlider(String label,double value,double min,double max,ValueChanged<double> change){
    final hi=max<min?min:max;
    return Row(children:[SizedBox(width:78,child:Text(label)),Expanded(child:Slider(min:min,max:hi,value:value.clamp(min,hi).toDouble(),onChanged:busy||hi==min?null:change))]);
  }
  @override Widget build(BuildContext context){
    final p=placement;
    return PopScope(canPop:!busy,child:Scaffold(appBar:AppBar(title:Text(widget.scoped?'محیط بخش زمانی':'زیرنویس هوشمند محیطی'),actions:[TextButton(onPressed:busy?null:()=>Navigator.pop(context,SpatialResult(track,tableVisible)),child:const Text('اعمال'))]),
      body:SafeArea(child:Column(children:[
        Expanded(flex:4,child:Center(child:AspectRatio(aspectRatio:aspect>0?aspect:1,child:ClipRect(child:Stack(fit:StackFit.expand,children:[
          if(frame!=null)Image.memory(frame!,fit:BoxFit.fill,gaplessPlayback:true)else const ColoredBox(color:Colors.black26),
          CustomPaint(painter:SpatialPreviewPainter(track,example)),
          if(showSurfaces&&!moveSurface&&candidates.isNotEmpty)LayoutBuilder(builder:(ctx,limits)=>GestureDetector(behavior:HitTestBehavior.translucent,onTapUp:busy?null:(e){
            final x=e.localPosition.dx/limits.maxWidth,y=e.localPosition.dy/limits.maxHeight;
            for(final p in candidates.reversed){if(surfaceContains(p,x,y)){setPlacement(p);break;}}
          },child:CustomPaint(painter:SurfaceGuidePainter(candidates)))),
          if(moveSurface)SpatialQuadTouch(place:p,enabled:!busy,onChanged:setPlacement,child:CustomPaint(painter:SurfaceGuidePainter([p]))),
        ]))))),
        if(busy)const LinearProgressIndicator(),
        if(speechStop!=null)Row(mainAxisAlignment:MainAxisAlignment.center,children:[Text('$speechElapsed ثانیه'),TextButton(onPressed:speechStop!.stopped?null:(){speechStop!.cancel();setState(()=>status='درخواست توقف؛ تا پایان پردازش بومی ممکن است زمان ببرد.');},child:const Text('توقف گفتار'))]),
        if(vision)Row(mainAxisAlignment:MainAxisAlignment.center,children:[Text('$elapsed ثانیه'),TextButton(onPressed:cancelVision,child:const Text('توقف تحلیل'))]),
        if(status.isNotEmpty)Padding(padding:const EdgeInsets.symmetric(horizontal:10),child:Text(status,maxLines:3,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:12))),
        Expanded(flex:5,child:ListView(padding:const EdgeInsets.all(10),children:[
          if(!widget.scoped)ExpansionTile(
            initiallyExpanded:true,
            title:Text('کیفیت گفتار فارسی • '+(speechQuality==SpeechQuality.medium?'دقیق‌تر':'سبک')),
            children:[
              DropdownButtonFormField<SpeechQuality>(key:ValueKey(speechQuality),initialValue:speechQuality,decoration:const InputDecoration(labelText:'مدل تشخیص گفتار'),items:[
                const DropdownMenuItem(value:SpeechQuality.small,child:Text('Small • سبک / سریع‌تر')),
                DropdownMenuItem(value:SpeechQuality.medium,enabled:mediumInstalled,child:Text(mediumInstalled?'Medium • دقیق‌تر':'Medium • نصب نشده')),
              ],onChanged:busy?null:(v){if(v!=null)setState(()=>speechQuality=v);}),
              if(!mediumInstalled&&!checkingSpeechModels)const Padding(padding:EdgeInsets.symmetric(vertical:6),child:Text('برای مدل دقیق‌تر، install-speech-model.ps1 را روی کامپیوتر اجرا کنید و این صفحه را دوباره باز کنید.',style:TextStyle(fontSize:11))),
              const Padding(padding:EdgeInsets.symmetric(vertical:4),child:Text('مدل Medium کندتر و پرمصرف‌تر است. نتیجه باید با صدای اصلی بازبینی شود.',style:TextStyle(fontSize:11))),
              SwitchListTile(dense:true,value:wordTiming,onChanged:busy?null:(v)=>setState(()=>wordTiming=v),title:const Text('زمان‌بندی کلمه‌ای'),subtitle:const Text('خاموش: قطعه‌های گفتاری طبیعی‌تر؛ روشن: زمان‌بندی ریزتر و احتمال شکست کلمات')),
              TextFormField(controller:vocabularyController,enabled:!busy,maxLength:250,maxLines:2,decoration:const InputDecoration(labelText:'واژه‌های کمکی (اختیاری)',hintText:'مثلاً همو، هترو، افشاری، سرنگ هنکه')),
              Align(alignment:AlignmentDirectional.centerStart,child:TextButton(onPressed:busy?null:()async{
                final v=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('واژه‌های تخصصی دامداری'),content:const Text(OfflineAi.livestockPrompt),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(ctx,OfflineAi.livestockPrompt),child:const Text('استفاده'))]));
                if(v!=null&&mounted)vocabularyController.text=v;
              },child:const Text('واژه‌های آماده دامداری'))),
            ],
          ),
          if(widget.scoped)Text('تمام زیرنویس‌های این بازه: '+lo.toStringAsFixed(2)+' تا '+(widget.regionEnd??hi).toStringAsFixed(2)+' ثانیه'),
          Row(children:[
            if(!widget.scoped)Expanded(child:FilledButton.tonalIcon(onPressed:busy||checkingSpeechModels?null:transcribe,icon:const Icon(Icons.subtitles),label:const Text('گفتار فارسی'))),
            if(!widget.scoped)const SizedBox(width:6),
            Expanded(child:FilledButton.icon(onPressed:busy?null:()=>loadFrame(analyze:true),icon:const Icon(Icons.auto_awesome),label:const Text('تحلیل سریع'))),
          ]),
          OutlinedButton.icon(onPressed:busy?null:()=>loadFrame(analyze:true,detailed:true),icon:const Icon(Icons.layers_outlined),label:const Text('تحلیل دقیق با مدل عمق')),
          Text('فریم مرجع: ${frameTime.toStringAsFixed(2)} ثانیه • ${scene=='outdoor'?'احتمالاً فضای باز':scene=='indoor'?'احتمالاً فضای بسته':'محیط نامشخص'}',style:const TextStyle(fontSize:12)),
          Slider(min:lo,max:hi,value:frameTime.clamp(lo,hi).toDouble(),onChanged:busy?null:(v)=>setState(()=>frameTime=v),onChangeEnd:busy?null:(_)=>loadFrame()),
          if(!widget.scoped)SwitchListTile(dense:true,value:individual,title:const Text('جایگاه مستقل زیرنویس انتخاب‌شده'),onChanged:busy||selected==null?null:(v)=>setState((){
            individual=v;if(v){selected!.placement??=track.placement;}else{selected!.placement=null;}
          })),
          if(tablePixels!=null&&maskPixels!=null&&maskPixels!>0)Text('پیکسل‌های تشخیص‌داده‌شده به‌عنوان میز: '+(100*tablePixels!/maskPixels!).toStringAsFixed(1)+'٪ از فریم',style:const TextStyle(fontSize:11)),
          Wrap(spacing:6,runSpacing:6,children:[
            for(final candidate in candidates)ActionChip(avatar:const Icon(Icons.auto_awesome,size:16),label:Text('${surfaceLabels[candidate.type]??candidate.type}${candidate.edgeFit?' • لبه‌ها':''}'),onPressed:busy?null:()=>setPlacement(candidate)),
            ActionChip(label:const Text('جایگاه دستی'),onPressed:busy?null:()=>setPlacement(SurfacePlacement.manual())),
          ]),
          SwitchListTile(dense:true,value:moveSurface,onChanged:busy||frame==null?null:(v)=>setState(()=>moveSurface=v),title:const Text('جابجایی و زوم دو انگشتی روی تصویر')),
          OutlinedButton.icon(onPressed:busy||frame==null?null:editCorners,icon:const Icon(Icons.crop_free),label:const Text('خواباندن متن روی سطح • تنظیم ۴ گوشه')),
          if(candidates.isNotEmpty)SwitchListTile(dense:true,value:showSurfaces,onChanged:busy?null:(v)=>setState(()=>showSurfaces=v),title:const Text('نمایش خطوط سطوح پیشنهادی')),
          if(!widget.scoped)OutlinedButton.icon(onPressed:busy||track.cues.isEmpty?null:scanVideo,icon:const Icon(Icons.center_focus_strong),label:const Text('اسنپ چندفریمی')),
          Text(widget.scoped?'این پرسپکتیو در تمام بازه اعمال می‌شود؛ حرکت پیوسته دوربین رهگیری نمی‌شود.':'زاویه پیشنهادی بر اساس فریم مرجع است؛ اسنپ چندفریمی جایگاه نزدیک فریم‌های تحلیل‌شده را تنظیم می‌کند، نه رهگیری پیوسته.',style:const TextStyle(fontSize:11)),
          DropdownButtonFormField<String>(key:ValueKey(track.style),initialValue:track.style,decoration:const InputDecoration(labelText:'استایل نوشته'),items:spatialStyles.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value))).toList(),onChanged:busy?null:(v){if(v!=null)setState(()=>track.style=v);}),
          DropdownButtonFormField<String>(initialValue:persianFont(track.font).id,decoration:const InputDecoration(labelText:'فونت فارسی'),items:persianFonts.map((e)=>DropdownMenuItem(value:e.id,child:Text(e.name))).toList(),onChanged:busy?null:(v){if(v!=null)setState(()=>track.font=v);}),
          Wrap(spacing:6,children:[for(final color in [0xfff5f5f5,0xff000000,0xffe6d5aa,0xffffd66a,0xffd32f2f,0xff1565c0,0xff00897b])ChoiceChip(label:CircleAvatar(radius:10,backgroundColor:Color(color)),selected:track.color==color,onSelected:busy?null:(_)=>setState(()=>track.color=color))]),
          valueSlider('وضوح رنگ',track.opacity,0,1,(v)=>setState(()=>track.opacity=v)),
          ExpansionTile(title:const Text('تنظیم دقیق پرسپکتیو و موقعیت'),children:[
            valueSlider('موقعیت X',p.x,0,1-p.width,(v)=>setPlacement(p.moveResize(v,p.y,p.width,p.height))),
            valueSlider('موقعیت Y',p.y,0,1-p.height,(v)=>setPlacement(p.moveResize(p.x,v,p.width,p.height))),
            valueSlider('عرض',p.width,.08,1-p.x,(v)=>setPlacement(p.moveResize(p.x,p.y,v,p.height))),
            valueSlider('ارتفاع',p.height,.03,1-p.y,(v)=>setPlacement(p.moveResize(p.x,p.y,p.width,v))),
            valueSlider('شیب',skew,-.4,.4,(v){skew=v;setPlacement(p.withSkew(skew,taper));}),
            valueSlider('پرسپکتیو',taper,-.35,.35,(v){taper=v;setPlacement(p.withSkew(skew,taper));}),
          ]),
          if(!widget.scoped)SwitchListTile(dense:true,value:tableVisible,onChanged:busy?null:(v)=>setState(()=>tableVisible=v),title:const Text('نمایش جدول در کنار زیرنویس')),
          if(!widget.scoped)SwitchListTile(dense:true,value:track.enabled,onChanged:busy?null:(v)=>setState(()=>track.enabled=v),title:const Text('نمایش زیرنویس در خروجی')),
          if(!widget.scoped)Row(children:[Expanded(child:Text('زیرنویس‌ها (${track.cues.length})')),IconButton(tooltip:'زیرنویس دستی',onPressed:busy||track.cues.length>=300?null:()=>editCue(null),icon:const Icon(Icons.add))]),
          if(!widget.scoped)for(final cue in track.cues)ListTile(
            dense:true,selected:identical(cue,selected),title:Text(cue.text,maxLines:2,overflow:TextOverflow.ellipsis),
            subtitle:Text('${cue.start.toStringAsFixed(2)} – ${cue.end.toStringAsFixed(2)} s',textDirection:TextDirection.ltr),
            onTap:busy?null:()=>select(cue),
            trailing:Row(mainAxisSize:MainAxisSize.min,children:[IconButton(tooltip:'ویرایش',onPressed:busy?null:()=>editCue(cue),icon:const Icon(Icons.edit)),IconButton(tooltip:'حذف',onPressed:busy?null:()=>setState((){track.cues.remove(cue);if(identical(selected,cue)){selected=null;individual=false;}}),icon:const Icon(Icons.delete_outline))]),
          ),
        ])),
      ])),
      bottomNavigationBar:SafeArea(top:false,child:Padding(padding:const EdgeInsets.all(8),child:FilledButton(onPressed:busy?null:()=>Navigator.pop(context,SpatialResult(track,tableVisible)),child:Text(widget.scoped?'اعمال محیط به تمام بخش':'اعمال زیرنویس و بازگشت به تدوین')))),
    ));
  }
}
