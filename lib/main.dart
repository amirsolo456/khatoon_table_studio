import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show FontVariation;
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';
import 'table_model.dart';
import 'local_project_store.dart';
import 'playback_clock.dart';
import 'sound_preview.dart';
import 'sound_catalog.dart';
import 'table_color_picker.dart';
import 'timeline.dart';
import 'persian_fonts.dart';
import 'offline_ai.dart';
import 'offline_qa.dart';
import 'qa_review.dart';
import 'spatial_editor.dart';
import 'caption_text_page.dart';
import 'caption_edit_sheet.dart';
import 'spatial_caption.dart';
import 'spatial_timeline.dart';
import 'spatial_painter.dart';

void main() => runApp(const StudioApp());
const bridge = MethodChannel('ir.khatoon/table');
List<Shadow> textShadows(TextShadowStyle style,double fontSize,{int alpha=255}) {
  if(!style.enabled||style.opacity<=0||alpha<=0)return const [];
  final unit=fontSize/100;
  return [Shadow(
    color:Color(style.color).withAlpha((alpha*style.opacity).round().clamp(0,255).toInt()),
    offset:Offset(style.dx*unit,style.dy*unit),
    blurRadius:style.blur*unit,
  )];
}
List<FontVariation>? persianWeight(String id,bool bold)=>persianFont(id).variable?[FontVariation('wght',bold?700:400)]:null;
class StudioApp extends StatelessWidget {
  const StudioApp({super.key});
  @override Widget build(BuildContext context) => MaterialApp(debugShowCheckedModeBanner:false, title:'جدول‌ساز خاتون', locale:const Locale('fa'), supportedLocales:const [Locale('fa'),Locale('en')],localizationsDelegates:GlobalMaterialLocalizations.delegates,theme:ThemeData(useMaterial3:true,colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xff087e83))),home:const Editor());
}
class Editor extends StatefulWidget { const Editor({super.key}); @override State<Editor> createState()=>_EditorState(); }
class _EditorState extends State<Editor> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  VideoPlayerController? player; String? path;
  final List<TableDraft> tables=[];
  int activeTable=0;
  TableDraft? get draft=>tables.isEmpty?null:tables[activeTable];
  set draft(TableDraft? value){
    if(value==null){tables.clear();activeTable=0;}
    else if(tables.isEmpty){tables.add(value);activeTable=0;}
    else{tables[activeTable]=value;}
  }
  void selectTable(int index){
    if(busy||index==activeTable||index<0||index>=tables.length)return;
    final spatial=draft!.spatial;
    setState((){
      activeTable=index;draft!.spatial=spatial;
      selectedTrack=const TrackId(-1,0);quickTransparency=false;editorTab=0;guide=true;
      previewTouches.clear();dragTable=false;editingGesture=false;
    });
    if(player?.value.isPlaying==true)unawaited(player!.pause());
  }
  Future<void> removeTable() async{
    if(busy||tables.length<=1)return;
    final current=draft!;
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text('حذف جدول ${activeTable+1}؟'),content:const Text('فقط همین جدول حذف می‌شود.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حذف'))]));
    if(yes!=true||!mounted||draft!=current)return;
    setState((){
      tables.removeAt(activeTable);activeTable=activeTable.clamp(0,tables.length-1).toInt();
      draft!.spatial=current.spatial;selectedTrack=const TrackId(-1,0);editorTab=0;quickTransparency=false;guide=true;
    });
  }
  Widget tableSelector()=>SizedBox(height:40,child:Row(children:[
    IconButton(tooltip:'افزودن جدول',onPressed:busy?null:()=>unawaited(newManualTable()),icon:const Icon(Icons.add_box_outlined)),
    Expanded(child:ListView(scrollDirection:Axis.horizontal,children:[
      for(var i=0;i<tables.length;i++)Padding(padding:const EdgeInsets.symmetric(horizontal:3),child:ChoiceChip(label:Text('جدول ${i+1}'),selected:i==activeTable,onSelected:busy?null:(_)=>selectTable(i))),
    ])),
    if(tables.length>1)IconButton(tooltip:'حذف جدول انتخاب‌شده',onPressed:busy?null:()=>unawaited(removeTable()),icon:const Icon(Icons.delete_outline)),
  ]));
  bool busy=false, guide=true, exporting=false; String status='یک فیلم انتخاب کنید'; double progress=0;
  Timer? ticker;
  int editorTab=0;
  bool captionMode=false,captionSheetOpen=false;
  int selectedRegion=0;
  bool timelineSnap=true;
  double timelineZoom=52;
  TrackId? selectedTrack;
  bool largePreview=false,quickTransparency=false;
  bool timelineSeekRunning=false;
  int videoEpoch=0;
  bool leavingProject=false;
  AiStop? aiStop;
  Timer? aiElapsedTimer;
  int aiElapsed=0;
  double? queuedTimelineSeek;
  final Map<int,Offset> previewTouches={};
  bool dragTable=false, seeking=false, editingGesture=false;
  double lastSoundTime=-1;
  final frameTime=ValueNotifier<double>(0);
  final soundPreview=SoundPreview();
  String nativeStatus='در حال بررسی بخش اندروید…';
  final playbackClock=PlaybackClock();
  final monotonic=Stopwatch()..start();
  late final Ticker frameTicker;
  bool clockRunning=false,positionRequest=false;
  int clockEpoch=0;
  double lastPoll=-1;
  double get now=>monotonic.elapsedMicroseconds/1000000;
  LocalProjectStore? projectStore;
  Timer? projectDebounce,projectHeartbeat;
  bool restoringProject=true,hasSavedProject=false,saveErrorShown=false;
  Future<LocalProjectStore> getProjectStore()async{
    if(projectStore!=null)return projectStore!;
    // Android path_provider uses the same private files directory as
    // getFilesDir(), so previously saved projects remain accessible.
    Directory directory;
    try{
      final support=await getApplicationSupportDirectory();
      directory=Directory('${support.path}/editing-project');
    }catch(e){
      // Compatibility with builds where the standard plugin is unavailable.
      try{
        final dir=await bridge.invokeMethod<String>('projectDirectory');
        if(dir==null||dir.isEmpty)throw StateError('مسیر پروژه خالی است.');
        directory=Directory(dir);
      }on MissingPluginException{
        throw StateError('نسخه اندروید قدیمی است؛ برنامه را کامل ببندید و setup.ps1، flutter clean و flutter run را اجرا کنید.');
      }
    }
    await directory.create(recursive:true);
    return projectStore=LocalProjectStore(directory);
  }
  Map<String,dynamic> initialProject(String video,TableDraft table)=>{'schema':1,'video':video,'tables':[table.toJson()],'activeTable':0,'position':0.0};
  Map<String,dynamic>? snapshotProject(){
    final p=player,m=draft,video=path;
    if(p==null||m==null||video==null)return null;
    return {'schema':1,'video':video,'tables':tables.map((t)=>({...t.toJson(),'spatial':null})).toList(),
      'spatial':m.spatial.toJson(),'activeTable':activeTable,'position':(time*1000).round()/1000,
      'captionMode':captionMode,'selectedRegion':selectedRegion,'guide':guide,'editorTab':editorTab,
      'timelineSnap':timelineSnap,'timelineZoom':timelineZoom,'largePreview':largePreview,'quickTransparency':quickTransparency,
      'selectedTrack':selectedTrack==null?null:{'row':selectedTrack!.row,'col':selectedTrack!.col}};
  }
  bool saveProject({bool notify=false,bool silent=false}){
    if(restoringProject||projectStore==null||player==null)return false;
    try{
      final data=snapshotProject();if(data==null)return false;
      projectStore!.save(data);hasSavedProject=true;saveErrorShown=false;
      if(notify)message('پروژه روی گوشی ذخیره شد.');
      return true;
    }catch(e){
      debugPrint('Project autosave: $e');
      if(mounted&&!silent&&!saveErrorShown){saveErrorShown=true;message('ذخیره پروژه ناموفق بود: '+error(e));}
      return false;
    }
  }
  void scheduleProjectSave(){
    if(restoringProject||player==null)return;
    projectDebounce?.cancel();
    projectDebounce=Timer(const Duration(milliseconds:250),()=>saveProject());
  }
  @override void setState(VoidCallback fn){
    super.setState(fn);scheduleProjectSave();
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.inactive||state==AppLifecycleState.paused||state==AppLifecycleState.hidden||state==AppLifecycleState.detached){
      projectDebounce?.cancel();saveProject();
    }
  }
  Future<void> restoreProject()async{
    if(!mounted||player!=null)return;
    setState(()=>restoringProject=true);
    VideoPlayerController? candidate;
    try{
      final storage=await getProjectStore();
      hasSavedProject=storage.manifest.existsSync();
      final data=storage.read();
      if(!mounted)return;
      if(data==null){hasSavedProject=false;return;}
      hasSavedProject=true;
      final video=data['video'];
      if(video is! String||!storage.ownsVideo(video)||!await File(video).exists())throw StateError('فایل فیلم ذخیره‌شده پیدا نشد.');
      final items=data['tables'];
      if(items is! List||items.isEmpty)throw const FormatException('جدول‌های پروژه نامعتبرند.');
      candidate=VideoPlayerController.file(File(video),videoPlayerOptions:VideoPlayerOptions(mixWithOthers:true));
      await candidate.initialize();
      final d=candidate.value.duration.inMicroseconds/1000000;
      if(d<=0)throw StateError('مدت فیلم ذخیره‌شده نامعتبر است.');
      final restored=items.map((item)=>TableDraft.fromJson(Map<String,dynamic>.from(item as Map),d)).toList();
      final index=number(data['activeTable'],0).toInt().clamp(0,restored.length-1).toInt();
      if(data['spatial']!=null)restored[index].spatial=SpatialTrack.fromJson(data['spatial'],d);
      final shared=restored[index].spatial;for(final table in restored)table.spatial=shared;
      final position=bounded(number(data['position'],0),0,d);
      await candidate.seekTo(Duration(microseconds:(position*1000000).round()));
      if(!mounted)return;
      final rawTrack=data['selectedTrack'];
      final track=rawTrack is Map?TrackId(number(rawTrack['row'],-1).toInt(),number(rawTrack['col'],0).toInt()):null;
      stopProjectClock();
      setState((){
        clearProjectUi();tables..clear()..addAll(restored);activeTable=index;player=candidate;path=video;
        captionMode=data['captionMode']==true;guide=data['guide']!=false;
        editorTab=number(data['editorTab'],0).toInt().clamp(0,4).toInt();
        selectedRegion=number(data['selectedRegion'],0).toInt().clamp(0,shared.regions.isEmpty?0:shared.regions.length-1).toInt();
        timelineZoom=bounded(number(data['timelineZoom'],52),1,100000);
        timelineSnap=data['timelineSnap']!=false;largePreview=data['largePreview']==true;quickTransparency=data['quickTransparency']==true;
        selectedTrack=restored[index].tracks.contains(track)?track:null;
        status='پروژه قبلی بازیابی شد';
      });
      candidate=null;player!.addListener(syncPlayback);syncPlayback();resetClock(position);
    }catch(e){if(mounted){status='بازیابی پروژه ناموفق: '+error(e);message(status);}}
    finally{await candidate?.dispose();if(mounted)setState(()=>restoringProject=false);}
  }
  @override void initState(){
    super.initState();frameTicker=createTicker(onVideoFrame);WidgetsBinding.instance.addObserver(this);
    projectHeartbeat=Timer.periodic(const Duration(seconds:1),(_)=>saveProject());
    WidgetsBinding.instance.addPostFrameCallback((_) {if(mounted){unawaited(checkNativeBridge());unawaited(restoreProject());}});
  }
  Future<void> checkNativeBridge() async {
    try {
      final version=await bridge.invokeMethod<String>('bridgeInfo').timeout(const Duration(seconds:5));
      if(mounted)setState(()=>nativeStatus=version=='0.5.9'?'اتصال موتور خروجی برقرار است ($version)':'نسخه موتور خروجی قدیمی است ($version)');
    } catch(e) {if(mounted)setState(()=>nativeStatus='موتور خروجی اندروید متصل نیست؛ setup.ps1 و Build مجدد لازم است.');}
  }
  void resetClock(double position){
    clockEpoch++;positionRequest=false;lastPoll=-1;
    playbackClock.reset(position,now);frameTime.value=position;lastSoundTime=position-.001;
  }
  void syncPlayback(){
    final p=player;if(p==null)return;
    final v=p.value;
    final running=v.isPlaying&&!v.isBuffering&&!seeking;
    if(running&&!clockRunning){
      clockRunning=true;resetClock(v.position.inMicroseconds/1000000);frameTicker.start();
    }else if(!running&&clockRunning){
      clockRunning=false;clockEpoch++;positionRequest=false;frameTicker.stop();
      if(!seeking&&!v.isBuffering){frameTime.value=v.position.inMicroseconds/1000000;}
    }else if(!running&&!seeking&&!v.isBuffering){frameTime.value=v.position.inMicroseconds/1000000;}
  }
  void onVideoFrame(Duration elapsed){
    final p=player;if(p==null||!clockRunning||seeking)return;
    final n=now;
    if(!positionRequest&&n-lastPoll>=.07){
      positionRequest=true;lastPoll=n;final epoch=clockEpoch;
      unawaited(pollPosition(p,epoch,n));
    }
    frameTime.value=playbackClock.frame(n,duration);
    soundTick();
  }
  Future<void> pollPosition(VideoPlayerController p,int epoch,double requestedAt) async {
    try{
      final value=await p.position;
      if(!mounted||epoch!=clockEpoch||!clockRunning||p!=player||value==null)return;
      // A late sample is not a reliable clock anchor.
      if(now-requestedAt<=.15)playbackClock.observe(value.inMicroseconds/1000000,now);
    }catch(e){debugPrint('Position sample: $e');}
    finally{if(epoch==clockEpoch)positionRequest=false;}
  }
  Future<void> seekPreview(double seconds,{required bool finish}) async {
    final p=player;if(p==null||busy)return;
    final epoch=videoEpoch;
    frameTime.value=seconds;
    await p.seekTo(Duration(microseconds:(seconds*1000000).round()));
    if(finish&&mounted&&p==player&&epoch==videoEpoch){seeking=false;resetClock(seconds);syncPlayback();}
  }
  Future<void> playEffect({bool manual=false,bool header=false}) async {
    final m=draft;
    if(m==null)return;
    final kind=header?m.headerSound:m.sound, volume=header?m.headerSoundVolume:m.soundVolume;
    if(kind=='none')return;
    if(volume<=0){if(manual)message('بلندی افکت صدا صفر است.');return;}
    try{
      if(manual&&player?.value.isPlaying==true)await player!.pause();
      await soundPreview.play(kind,volume);
    }catch(e){debugPrint('Sound preview: '+error(e));if(manual)message('خطای پخش افکت: '+error(e));}
  }
  void soundTick(){
    final p=player,m=draft;
    if(p==null||m==null)return;
    if(captionMode){lastSoundTime=frameTime.value;return;}
    final t=frameTime.value, playing=p.value.isPlaying;
    if(!playing||busy||seeking||guide){lastSoundTime=t;return;}
    final prev=lastSoundTime<0?t-.001:lastSoundTime;
    lastSoundTime=t;
    if(t<prev||t-prev>1)return;
    final effects=<String,double>{};
    for(final table in tables){
      if(!table.tableVisible)continue;
      bool crossed(double at)=>at>=table.start&&at<table.end&&at>prev&&at<=t;
      void queue(String kind,double volume,bool hit){
        if(kind!='none'&&volume>0&&hit&&volume>(effects[kind]??0))effects[kind]=volume;
      }
      queue(table.headerSound,table.headerSoundVolume,table.headerRevealTimes.any(crossed));
      queue(table.sound,table.soundVolume,table.cellRevealTimes.any(crossed));
    }
    for(final effect in effects.entries){
      unawaited(soundPreview.play(effect.key,effect.value).catchError((Object e){debugPrint('Sound preview: $e');}));
    }
  }
  List<Offset> get activeTouches=>previewTouches.values.take(2).toList();
  Offset focalPoint(List<Offset> points)=>points.length==1?points.first:(points[0]+points[1])/2;
  bool touchesTable(TableDraft m,Size size){
    if(previewTouches.isEmpty||(!guide&&(time<m.start||time>=m.end)))return false;
    final rect=Rect.fromLTWH(m.x*size.width,m.y*size.height,m.w*size.width,m.h*size.height);
    final points=activeTouches;
    return points.any(rect.contains)||rect.contains(focalPoint(points));
  }
  void beginPreview(PointerDownEvent e,TableDraft m,Size size){
    if(busy||captionMode||!m.tableVisible)return;
    setState((){
      previewTouches[e.pointer]=e.localPosition;
      // Either finger or the midpoint may select the table.
      dragTable=dragTable||touchesTable(m,size);
    });
  }
  void movePreview(PointerMoveEvent e,TableDraft m,Size size){
    if(!previewTouches.containsKey(e.pointer)||busy||size.isEmpty)return;
    final before=activeTouches;
    previewTouches[e.pointer]=e.localPosition;
    final after=activeTouches;
    if(!dragTable||before.length!=after.length||before.isEmpty)return;
    final oldFocus=focalPoint(before),newFocus=focalPoint(after);
    double scale=1;
    if(before.length==2){
      final oldDistance=(before[0]-before[1]).distance;
      final newDistance=(after[0]-after[1]).distance;
      // Avoid division by zero when fingertips nearly coincide.
      if(oldDistance>=2&&newDistance>=2)scale=newDistance/oldDistance;
    }
    if(oldFocus==newFocus&&scale==1)return;
    if(!editingGesture&&player?.value.isPlaying==true){
      final p=player!;
      unawaited(p.pause().catchError((Object e){debugPrint('Pause for editing: $e');}));
    }
    setState((){
      editingGesture=true;guide=true;
      if(selectedTrack?.isTable!=true){selectedTrack=const TrackId(-1,0);quickTransparency=false;editorTab=0;}
      m.transformGeometry(
        oldFocusX:oldFocus.dx/size.width,oldFocusY:oldFocus.dy/size.height,
        newFocusX:newFocus.dx/size.width,newFocusY:newFocus.dy/size.height,
        scale:scale,
      );
    });
  }
  void releasePreview(PointerEvent e){
    if(!previewTouches.containsKey(e.pointer)||!mounted)return;
    setState((){
      previewTouches.remove(e.pointer);
      // Rebase implicitly on the remaining fingers; no jump on 2 -> 1.
      if(previewTouches.isEmpty){dragTable=false;editingGesture=false;}
    });
  }
  Future<String?> fontGallery(String current,{bool allowInherit=false,String? sample}) async{
    String search='';
    final example=sample==null||sample.trim().isEmpty?'پرورش گوسفند؛ ۱۲۳۴۵۶۷۸۹۰':sample;
    return showModalBottomSheet<String>(context:context,isScrollControlled:true,showDragHandle:true,builder:(ctx)=>SafeArea(
      child:FractionallySizedBox(heightFactor:.82,child:StatefulBuilder(builder:(ctx,local){
        final list=persianFonts.where((f)=>f.name.contains(search)||f.category.contains(search)||f.id.contains(search.toLowerCase())).toList();
        return Column(children:[
          Text('گالری فونت‌های فارسی • ${persianFonts.length} قلم',style:Theme.of(ctx).textTheme.titleLarge),
          const Text('آفلاین؛ نمونه با فایل اصلی فونت'),
          Padding(padding:const EdgeInsets.all(10),child:TextField(onChanged:(v)=>local(()=>search=v.trim()),decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'جستجوی نام یا سبک فونت'))),
          if(allowInherit)ListTile(leading:const Icon(Icons.layers_outlined),title:const Text('استفاده از فونت پیش‌فرض گروه'),onTap:()=>Navigator.pop(ctx,'inherit')),
          Expanded(child:ListView.builder(itemCount:list.length,itemBuilder:(context,index){
            final font=list[index];
            return ListTile(selected:current==font.id,trailing:current==font.id?const Icon(Icons.check_circle):null,
              title:Text(example,maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(fontFamily:font.id,fontSize:23)),
              subtitle:Text('${font.name} • ${font.category}'),
              onTap:()=>Navigator.pop(ctx,font.id));
          })),
        ]);
      })),
    ));
  }
  Future<void> chooseTrackFont(TrackId id) async{
    final m=draft;if(m==null||busy||id.isTable)return;
    if(player?.value.isPlaying==true)await player!.pause();
    if(!mounted||draft!=m)return;
    final value=await fontGallery(m.trackFontFamily(id),allowInherit:true,sample:m.trackText(id));
    if(value!=null&&mounted&&draft==m&&m.tracks.contains(id))setState(()=>m.textClip(id).fontFamily=value=='inherit'?null:value);
  }
  Future<void> chooseGroupFont(TableDraft m,bool header) async{
    final value=await fontGallery(header?m.headerFontFamily:m.cellFontFamily);
    if(value!=null&&mounted&&draft==m)setState((){if(header){m.headerFontFamily=value;}else{m.cellFontFamily=value;}});
  }
  Widget stylePanel(TableDraft m,bool header){
    final name=header?'سرستون‌ها':'محتوای سلول‌ها';
    final family=header?m.headerFontFamily:m.cellFontFamily;
    final font=header?m.headerFontSize:m.cellFontSize;
    final color=header?m.headerColor:m.cellColor;
    final bold=header?m.headerBold:m.cellBold;
    final shadow=header?m.headerShadow:m.cellShadow;
    final animation=header?m.headerAnimation:m.animation;
    final seconds=header?m.headerAnimationDuration:m.animationDuration;
    final sound=header?m.headerSound:m.sound;
    final volume=header?m.headerSoundVolume:m.soundVolume;
    const colorNames=['طلایی','سفید','مشکی','سبز','آبی','قرمز','نارنجی'];
    return Card(child:ExpansionTile(
      key:PageStorageKey('style-$header'),initiallyExpanded:true,
      title:Text('استایل $name'),
      subtitle:Text('فونت ${font.round()}٪ • ${bold?"ضخیم":"معمولی"}'),
      childrenPadding:const EdgeInsets.fromLTRB(16,0,16,12),
      children:[
        Container(width:double.infinity,padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:const Color(0xff17363c),borderRadius:BorderRadius.circular(8)),
          child:Text(header?'عنوان ستون':'متن نمونه سلول',textAlign:TextAlign.center,style:TextStyle(color:Color(color),fontFamily:family,fontVariations:persianWeight(family,bold),fontSize:10+font*.35,fontWeight:bold?FontWeight.bold:FontWeight.normal,shadows:textShadows(shadow,10+font*.35)))),
        OutlinedButton.icon(onPressed:busy?null:()=>chooseGroupFont(m,header),icon:const Icon(Icons.font_download_outlined),label:Text('فونت: ${persianFont(family).name}')),
        slider('اندازه فونت $name (٪ ارتفاع خانه)',font,15,95,(v){if(header){m.headerFontSize=v;}else{m.cellFontSize=v;}}),
        const Text('برای متن طولانی، اندازه به‌صورت خودکار تا حد جا شدن در خانه کم می‌شود.'),
        SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('فونت ضخیم'),value:bold,onChanged:busy?null:(v)=>setState((){if(header){m.headerBold=v;}else{m.cellBold=v;}})),
        const Align(alignment:AlignmentDirectional.centerStart,child:Text('رنگ متن')),
        Wrap(spacing:6,runSpacing:4,children:List.generate(textColors.length,(i){
          final v=textColors[i];
          return ChoiceChip(label:Text(colorNames[i]),avatar:CircleAvatar(backgroundColor:Color(v),radius:8),selected:color==v,
            onSelected:busy?null:(_)=>setState((){if(header){m.headerColor=v;}else{m.cellColor=v;}}));
        })),
        const Divider(),
        SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('سایه متن'),subtitle:const Text('سایه زیر نوشته برای خوانایی و برجستگی'),value:shadow.enabled,
          onChanged:busy?null:(v)=>setState(()=>shadow.enabled=v)),
        if(shadow.enabled)...[
          const Align(alignment:AlignmentDirectional.centerStart,child:Text('رنگ سایه')),
          Wrap(spacing:6,runSpacing:4,children:List.generate(shadowColors.length,(i){
            final v=shadowColors[i];
            const names=['مشکی','سفید','طلایی','سبز','آبی','قرمز','نارنجی'];
            return ChoiceChip(label:Text(names[i]),avatar:CircleAvatar(backgroundColor:Color(v),radius:8),selected:shadow.color==v,
              onSelected:busy?null:(_)=>setState(()=>shadow.color=v));
          })),
          slider('شدت سایه $name',shadow.opacity,0,1,(v)=>shadow.opacity=v),
          slider('محوشدگی سایه $name (٪ فونت)',shadow.blur,0,40,(v)=>shadow.blur=v),
          slider('فاصله افقی سایه $name (٪ فونت)',shadow.dx,-30,30,(v)=>shadow.dx=v),
          slider('فاصله عمودی سایه $name (٪ فونت)',shadow.dy,-30,30,(v)=>shadow.dy=v),
          TextButton(onPressed:busy?null:()=>setState((){shadow.color=0xff000000;shadow.opacity=.8;shadow.blur=12;shadow.dx=0;shadow.dy=9;}),child:const Text('بازنشانی تنظیمات سایه')),
        ],
        const Divider(),
        choice('انیمیشن $name',animation,{'none':'بدون انیمیشن','fade':'محو به داخل','zoom':'زوم نرم','up':'حرکت از پایین','right':'حرکت از راست','wipe':'باز شدن از راست'},(v){if(header){m.headerAnimation=v;}else{m.animation=v;}}),
        if(animation!='none')slider('مدت انیمیشن $name (ثانیه)',seconds,.1,2.5,(v){if(header){m.headerAnimationDuration=v;}else{m.animationDuration=v;}}),
        choice('افکت صوتی $name',sound,soundLabels,(v){if(header){m.headerSound=v;}else{m.sound=v;}}),
        if(sound!='none')...[
          slider('بلندی افکت صدا $name',volume,0,1,(v){if(header){m.headerSoundVolume=v;}else{m.soundVolume=v;}}),
          OutlinedButton.icon(onPressed:busy?null:()=>playEffect(manual:true,header:header),icon:const Icon(Icons.volume_up),label:const Text('شنیدن نمونه صدا')),
        ],
      ],
    ));
  }
  Widget choice(String label,String current,Map<String,String> labels,ValueChanged<String> change)=>DropdownButtonFormField<String>(
    key:ValueKey('$label-$current'),initialValue:current,decoration:InputDecoration(labelText:label),
    items:labels.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value))).toList(),
    onChanged:busy?null:(v){if(v!=null)setState(()=>change(v));});
  Widget preview(VideoPlayerController p,TableDraft m,{double maxHeight=430})=>Center(child:ConstrainedBox(
    constraints:BoxConstraints(maxHeight:maxHeight),
    child:AspectRatio(aspectRatio:p.value.aspectRatio,child:LayoutBuilder(builder:(ctx,b)=>Listener(
      behavior:HitTestBehavior.opaque,
      onPointerDown:(e)=>beginPreview(e,m,b.biggest),
      onPointerMove:(e)=>movePreview(e,m,b.biggest),
      onPointerUp:releasePreview,onPointerCancel:releasePreview,
      child:RawGestureDetector(behavior:HitTestBehavior.opaque,
        gestures:busy?{}:{EagerGestureRecognizer:GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(()=>EagerGestureRecognizer(),(r){})},
        child:Stack(fit:StackFit.expand,children:[
          VideoPlayer(p),RepaintBoundary(child:CustomPaint(painter:OverlayPainter(m,0,guide,frameClock:frameTime,hideTable:captionMode,tables:List.of(tables)))),
        ]),
      ),
    ))),
  ));
  double get duration => (player?.value.duration.inMilliseconds??0)/1000;
  double get time => frameTime.value;
  @override void dispose(){projectDebounce?.cancel();projectHeartbeat?.cancel();saveProject(silent:true);WidgetsBinding.instance.removeObserver(this);aiElapsedTimer?.cancel();aiStop?.cancel();clockEpoch++;clockRunning=false;frameTicker.dispose();unawaited(soundPreview.dispose());ticker?.cancel();player?.removeListener(syncPlayback);player?.dispose();frameTime.dispose();monotonic.stop();super.dispose();}
  void message(String s){if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  String error(Object e)=>e is PlatformException ? (e.message??e.code):e.toString();
  Future<bool> confirmLeave({required bool replacing}) async {
    if(player==null)return true;
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(replacing?'شروع تدوین فیلم جدید؟':'بازگشت به انتخاب فیلم؟'),
      content:Text(replacing?'پروژه فعلی پس از وارد کردن موفق فیلم جدید جایگزین می‌شود. فیلم اصلی و خروجی‌های قبلی حذف نمی‌شوند.':'پروژه فعلی روی گوشی ذخیره می‌شود و بعداً می‌توانید ادامه دهید.'),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('ادامه تدوین')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(replacing?'انتخاب فیلم جدید':'بازگشت')),
      ],
    ));
    return yes==true;
  }
  void stopProjectClock(){
    videoEpoch++;clockEpoch++;positionRequest=false;lastPoll=-1;
    queuedTimelineSeek=null;timelineSeekRunning=false;seeking=false;
    if(frameTicker.isActive)frameTicker.stop();
    clockRunning=false;resetClock(0);
  }
  void clearProjectUi(){
    previewTouches.clear();dragTable=false;editingGesture=false;
    selectedTrack=null;quickTransparency=false;largePreview=false;guide=true;editorTab=0;captionMode=false;selectedRegion=0;
    progress=0;exporting=false;
    ticker?.cancel();ticker=null;
  }
  Future<void> returnToVideoPicker() async{
    if(busy||leavingProject||player==null)return;
    leavingProject=true;
    try{
      if(!await confirmLeave(replacing:false)||!mounted)return;
      setState(()=>busy=true);
      final old=player;
      if(old!=null){await old.pause();}
      await soundPreview.stopAll();
      if(!mounted)return;
      if(!saveProject())throw StateError('پروژه ذخیره نشد؛ تدوین فعلی حفظ شد.');
      old?.removeListener(syncPlayback);
      stopProjectClock();
      setState((){
        player=null;path=null;draft=null;clearProjectUi();
        status='یک فیلم انتخاب کنید';
      });
      await old?.dispose();
    }catch(e){if(mounted)message(error(e));}
    finally{leavingProject=false;if(mounted)setState(()=>busy=false);}
  }
  Future<void> editorBack()async{
    if(!mounted||busy||leavingProject)return;
    if(captionMode){setState((){captionMode=false;largePreview=false;});return;}
    if(quickTransparency){setState(()=>quickTransparency=false);return;}
    if(editorTab!=0){setState(()=>editorTab=0);return;}
    if(largePreview){setState(()=>largePreview=false);return;}
    await returnToVideoPicker();
  }
  Future<void> importVideo() async {
    if(busy||leavingProject||restoringProject)return;
    leavingProject=true;
    VideoPlayerController? candidate;
    File? localVideo;bool committed=false;
    final old=player;
    try {
      if(!await confirmLeave(replacing:true)||!mounted)return;
      if(old==null&&hasSavedProject){
        final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('جایگزینی پروژه ذخیره‌شده؟'),content:const Text('بعد از وارد شدن موفق فیلم جدید، آخرین پروژه جایگزین می‌شود.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('فیلم جدید'))]));
        if(yes!=true||!mounted)return;
      }
      setState(()=>busy=true);
      await old?.pause();
      await soundPreview.stopAll();
      if(!mounted)return;
      final file=await ImagePicker().pickVideo(source:ImageSource.gallery);
      if(file==null||!mounted)return;
      final storage=await getProjectStore();
      localVideo=await storage.copyVideo(file.path);
      if(!mounted)return;
      candidate=VideoPlayerController.file(localVideo,videoPlayerOptions:VideoPlayerOptions(mixWithOthers:true));
      await candidate.initialize();
      if(candidate.value.duration.inMilliseconds<=0)throw StateError('مدت فیلم نامعتبر است');
      if(!mounted)return;
      final next=TableDraft(candidate.value.duration.inMilliseconds/1000);
      storage.save(initialProject(localVideo.path,next));committed=true;hasSavedProject=true;
      // Do not discard the current project until the new video is ready.
      old?.removeListener(syncPlayback);
      stopProjectClock();
      setState((){
        clearProjectUi();draft=null;player=candidate;path=localVideo!.path;draft=next;
        status='جدول را تنظیم کنید یا تحلیل هوشمند را بزنید';
      });
      candidate=null;
      player!.addListener(syncPlayback);syncPlayback();
      await old?.dispose();
      saveProject();try{await storage.pruneVideos(localVideo.path);}catch(e){debugPrint('Project cleanup: $e');}
    }catch(e){if(mounted)message(error(e));}
    finally{
      try{await candidate?.dispose();if(!committed&&localVideo!=null&&await localVideo.exists())await localVideo.delete();}
      finally{leavingProject=false;if(mounted)setState(()=>busy=false);}
    }
  }
  Future<String?> askKey() async {
    String key=''; return showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('تحلیل هوشمند'),content:Column(mainAxisSize:MainAxisSize.min,children:[const Text('صدا و حداکثر چهار فریم نمونه به OpenAI ارسال می‌شود. کلید فقط برای همین درخواست استفاده می‌شود. API هزینه مستقل دارد.'),TextField(obscureText:true,textDirection:TextDirection.ltr,onChanged:(v)=>key=v,decoration:const InputDecoration(labelText:'API key'))]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(ctx,key.trim()),child:const Text('تحلیل'))]));
  }
  void openCaptionMode(){
    final m=draft;if(m==null||busy)return;
    setState((){
      previewTouches.clear();dragTable=false;editingGesture=false;
      if(m.spatial.cues.isNotEmpty)m.spatial.ensureRegions(duration);captionMode=true;largePreview=false;editorTab=0;quickTransparency=false;guide=false;
      final r=m.spatial.regionAt(time);selectedRegion=r==null?0:m.spatial.regions.indexOf(r);
    });
  }
  void splitCaptionRegion(){
    final m=draft;if(m==null||busy)return;
    if(m.spatial.cues.isEmpty){message('ابتدا زیرنویس را بسازید.');return;}
    if(player?.value.isPlaying==true)unawaited(player!.pause());
    final t=time;
    if(!m.spatial.splitRegion(t,duration)){message('خط زمان را داخل بخش قرار دهید؛ هر بخش حداقل ۰٫۰۵ ثانیه است.');return;}
    setState(()=>selectedRegion=m.spatial.regions.indexOf(m.spatial.regionAt(t)!));
  }
  Future<void> editCaptionBoundary()async{
    final m=draft;if(m==null||busy||selectedRegion<0||selectedRegion>=m.spatial.regions.length-1){message('بخش پیش از مرز موردنظر را انتخاب کنید.');return;}
    final index=selectedRegion;
    String raw=m.spatial.regions[index].end.toStringAsFixed(3);
    String? invalid;
    final result=await showDialog<double>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,local)=>AlertDialog(
      title:const Text('مرز مشترک دو بخش'),
      content:TextFormField(initialValue:raw,textDirection:TextDirection.ltr,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:'ثانیه',errorText:invalid),onChanged:(v)=>raw=v),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),FilledButton(onPressed:(){
        final t=parseTime(raw);if(t==null||!t.isFinite||t-m.spatial.regions[index].start<.05||m.spatial.regions[index+1].end-t<.05){local(()=>invalid='زمان خارج از محدوده است');return;}Navigator.pop(ctx,t);
      },child:const Text('اعمال'))])));
    if(result!=null&&mounted&&draft==m)setState(()=>m.spatial.moveBoundary(index,result));
  }
  Future<void> mergeCaptionRegion()async{
    final m=draft;if(m==null||busy||m.spatial.regions.length<2)return;
    final i=selectedRegion==m.spatial.regions.length-1?selectedRegion-1:selectedRegion;
    if(i<0||i+1>=m.spatial.regions.length)return;
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('ادغام دو بخش؟'),content:const Text('جایگاه و استایل بخش اول حفظ می‌شود. متن و زمان گفتار تغییر نمی‌کند.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('ادغام'))]));
    if(ok==true&&mounted&&draft==m)setState((){m.spatial.joinNext(i);selectedRegion=i;});
  }
  Future<void> editCaptionRegion(int index)async{
    final m=draft,p=player,video=path;
    if(m==null||p==null||video==null||busy)return;
    if(m.spatial.cues.isEmpty){message('ابتدا زیرنویس را بسازید.');return;}
    if(index<0||index>=m.spatial.regions.length)return;
    final zone=m.spatial.regions[index];
    await p.pause();await soundPreview.stopAll();if(!mounted||draft!=m||player!=p)return;
    final t=time>=zone.start&&time<zone.end?time:(zone.start+zone.end)/2;
    final track=m.spatial,initial=SpatialTrack(
      cues:track.cues.where((c)=>c.end>zone.start&&c.start<zone.end).map((c)=>SpatialCue(c.text,c.start,c.end)).toList(),
      placement:track.placementAt(track.at(t),t),style:zone.style??track.style,font:zone.font??track.font,color:zone.color??track.color,opacity:zone.opacity??track.opacity,enabled:true);
    setState(()=>selectedRegion=index);
    final result=await Navigator.push<SpatialResult>(context,MaterialPageRoute(builder:(_)=>SpatialEditorPage(
      initial:initial,tableVisible:false,video:video,duration:duration,playhead:t,aspect:p.value.aspectRatio,regionStart:zone.start,regionEnd:zone.end,
    )));
    if(result==null||!mounted||draft!=m||!m.spatial.regions.contains(zone))return;
    setState((){
      final next=result.track;zone.placement=next.placement;zone.style=next.style;zone.font=next.font;zone.color=next.color;zone.opacity=next.opacity;
    });
  }
  Future<void> openCaptionRows({double? at}) async{
    final m=draft,p=player;
    if(m==null||p==null||busy||captionSheetOpen||m.spatial.cues.isEmpty)return;
    captionSheetOpen=true;
    try{
      await p.pause();await soundPreview.stopAll();
      if(!mounted||draft!=m||player!=p)return;
      final target=at??time;
      if(at!=null)await timelineSeek(target);
      if(!mounted||draft!=m||player!=p)return;
      final result=await showModalBottomSheet<SpatialTrack>(context:context,isScrollControlled:true,useSafeArea:true,
        isDismissible:false,enableDrag:false,backgroundColor:Colors.transparent,
        builder:(_)=>CaptionEditSheet(initial:m.spatial,duration:duration,initialTime:target,player:p,clock:frameTime,seek:timelineSeek));
      if(!mounted||draft!=m||player!=p)return;
      await p.pause();
      if(!mounted||draft!=m||result==null)return;
      setState((){m.spatial=result;});
    }catch(e){if(mounted)message(error(e));}
    finally{captionSheetOpen=false;}
  }
  Future<void> openSpatialEditor() async{
    final m=draft,p=player,video=path;
    if(m==null||p==null||video==null||busy||leavingProject)return;
    await p.pause();await soundPreview.stopAll();
    if(!mounted||draft!=m||player!=p)return;
    final result=await Navigator.push<CaptionTextResult>(context,MaterialPageRoute(builder:(_)=>CaptionTextPage(
      initial:m.spatial,video:video,duration:duration,playhead:time,
    )));
    if(result==null||!mounted||draft!=m||player!=p)return;
    setState((){
      m.spatial=result.track;captionMode=true;guide=false;editorTab=0;quickTransparency=false;
      if(m.spatial.cues.isNotEmpty){m.spatial.enabled=true;m.spatial.ensureRegions(duration);}
      if(selectedRegion>=m.spatial.regions.length)selectedRegion=0;
    });
    if(m.spatial.cues.isNotEmpty){
      final first=m.spatial.cues.first;
      await timelineSeek(first.start+(first.end-first.start)/2);
      if(!mounted||draft!=m)return;
      setState((){final r=m.spatial.regionAt(time);selectedRegion=r==null?0:m.spatial.regions.indexOf(r);});
      message(result.approximate?'متن بازیابی شد؛ زمان‌بندی تقریبی است. پیش از خروجی اصلاح کنید.':'زیرنویس روی فیلم قرار گرفت؛ اکنون نوار را تقسیم و محیط هر قسمت را تنظیم کنید.');
    }
  }
  Future<void> analyze() async {
    final old=draft,p=player,video=path;
    if(old==null||p==null||video==null||busy)return;
    final mode=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('تحلیل فیلم'),content:const Text('سریع: Whisper و تشخیص عبارت فارسی بدون Qwen. دقیق: مدل Qwen اختیاری، با بازگشت به پیشنهاد سریع پس از ۹۰ ثانیه. آنلاین: روش قبلی همراه فریم‌ها.'),actions:[
      TextButton(onPressed:()=>Navigator.pop(ctx,'online'),child:const Text('آنلاین')),
      TextButton(onPressed:()=>Navigator.pop(ctx,'accurate'),child:const Text('آفلاین دقیق')),
      FilledButton(onPressed:()=>Navigator.pop(ctx,'offline'),child:const Text('آفلاین سریع')),
    ]));
    if(!mounted||mode==null)return;
    if(mode=='online'){await analyzeOnline();return;}
    await p.pause();if(!mounted)return;
    final stop=AiStop();
    setState((){busy=true;aiStop=stop;aiElapsed=0;status='شروع تحلیل آفلاین…';});
    aiElapsedTimer?.cancel();aiElapsedTimer=Timer.periodic(const Duration(seconds:1),(_){if(mounted)setState(()=>aiElapsed++);});
    try{
      final result=await OfflineAi.analyze(video,duration,(s){if(mounted&&!stop.stopped)setState(()=>status=s);},stop:stop,quick:mode!='accurate');
      stop.check();aiElapsedTimer?.cancel();if(mounted)setState(()=>aiStop=null);
      if(!mounted||draft!=old)return;
      bool reviewing=true;
      final pairs=await Navigator.push<List<QaPair>>(context,MaterialPageRoute(builder:(_)=>QaReviewPage(result:result,duration:duration,listen:(a,b)async{
        await p.pause();await p.seekTo(Duration(microseconds:(a*1000000).round()));await p.play();
        final deadline=Stopwatch()..start();
        try{while(reviewing&&mounted&&p.value.isPlaying&&deadline.elapsedMilliseconds<((b-a)*1000+10000)){
          await Future<void>.delayed(const Duration(milliseconds:80));
          final position=await p.position;
          if(position!=null&&position.inMicroseconds/1000000>=b)break;
        }}finally{if(reviewing)await p.pause();}
      })));
      reviewing=false;
      await p.pause();
      if(mounted&&pairs!=null&&draft==old){final next=buildQaTable(old,pairs,duration)..tableVisible=true;await p.seekTo(Duration.zero);resetClock(0);setState((){draft=next;selectedTrack=null;guide=false;editorTab=0;status='جدول سؤال و جواب آماده است';});}
    }on AiCancelled{if(mounted)message('تحلیل متوقف شد؛ جدول قبلی حفظ شد');}catch(e){if(mounted)message(error(e));}
    finally{aiElapsedTimer?.cancel();if(mounted)setState((){busy=false;aiStop=null;});}
  }
  Future<void> analyzeOnline() async {
    final key=await askKey();if(key==null||key.isEmpty||!mounted)return;
    await player!.pause();setState((){busy=true;status='در حال تحلیل گفتار و فریم‌ها…';});
    try{final result=await bridge.invokeMethod<String>('suggest',{'path':path,'key':key,'duration':duration});if(result==null)throw StateError('پاسخ خالی');
      final proposal=TableDraft.fromJson(jsonDecode(result) as Map<String,dynamic>,duration);if(!mounted)return;
      final accept=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text(proposal.needed?'پیشنهاد هوش مصنوعی':'جدول ضروری تشخیص داده نشد'),content:SizedBox(width:360,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[Text(proposal.reason),if(proposal.needed)...[const SizedBox(height:12),Text(proposal.title),Text(List.generate(proposal.headers.length,(c)=>'${proposal.headers[c]} (${proposal.headerTimes[c].toStringAsFixed(2)}s)').join(' | ')),for(final row in proposal.rows)Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Text(row.map((c)=>'${c.text} (${c.at.toStringAsFixed(2)}s)').join(' | '))),AspectRatio(aspectRatio:player!.value.aspectRatio,child:Stack(fit:StackFit.expand,children:[const ColoredBox(color:Color(0xff34434a)),CustomPaint(painter:OverlayPainter(proposal,proposal.end,true))]))]]))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('رد؛ ادامه دستی')),if(proposal.needed)FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('قبول و ویرایش'))]));
      if(mounted)setState((){if(accept==true){proposal.spatial=draft!.spatial;proposal.tableVisible=true;draft=proposal;selectedTrack=null;quickTransparency=false;largePreview=false;guide=true;editorTab=0;}status=accept==true?'پیشنهاد پذیرفته شد؛ متن و زمان‌ها را بررسی کنید':'جدول دستی قبلی حفظ شد';});
    }catch(e){if(mounted){setState(()=>status='تحلیل ناموفق؛ حالت دستی در دسترس است');message(error(e));}}finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> export() async {
    if(tables.any((table)=>table.tableVisible&&table.end<=table.start)){message('بازه نمایش جدول نامعتبر است');return;}
    await player!.pause();if(!mounted)return;setState((){busy=true;exporting=true;progress=0;guide=false;status='در حال خروجی گرفتن…';});
    ticker=Timer.periodic(const Duration(milliseconds:500),(_)async{try{final p=await bridge.invokeMethod<int>('progress');if(mounted&&exporting&&p!=null&&p>=0)setState(()=>progress=p/100);}catch(_){} });
    try{final saved=await bridge.invokeMethod<String>('export',{'path':path,'duration':duration,'table':jsonEncode({...draft!.toJson(),'tables':tables.map((table)=>({...table.toJson(),'spatial':null})).toList()})});if(mounted){setState(()=>status='فیلم در گالری ذخیره شد');message(saved??'خروجی ذخیره شد');}}catch(e){if(mounted){setState(()=>status='خروجی تکمیل نشد');message(error(e));}}finally{ticker?.cancel();if(mounted)setState((){busy=false;exporting=false;});}
  }
  void selectTrack(TrackId id){
    final m=draft;if(m==null||busy||!m.tracks.contains(id))return;
    if(selectedTrack!=id||!m.tableVisible)setState((){selectedTrack=id;quickTransparency=false;editorTab=0;m.tableVisible=true;});
  }
  Future<void> openTrack(TrackId id) async{
    selectTrack(id);
    if(id.isTable){await designGallery();}else{await editTrackText(id);}
  }
  Future<void> designGallery() async{
    final m=draft;if(m==null||busy)return;
    if(player?.value.isPlaying==true)await player!.pause();
    if(!mounted||draft!=m)return;
    final choice=await showModalBottomSheet<String>(context:context,isScrollControlled:true,showDragHandle:true,builder:(ctx)=>SafeArea(
      child:FractionallySizedBox(heightFactor:.82,child:Column(children:[
        Text('گالری طرح‌های جدول',style:Theme.of(ctx).textTheme.titleLarge),
        const Padding(padding:EdgeInsets.all(8),child:Text('انتخاب طرح، متن و زمان‌بندی را حفظ می‌کند. رنگ اختصاصی نوشته‌ها نیز حفظ می‌شود.')),
        Expanded(child:GridView.builder(padding:const EdgeInsets.all(12),gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount:2,crossAxisSpacing:10,mainAxisSpacing:10,childAspectRatio:1.13),itemCount:tableDesigns.length,itemBuilder:(context,index){
            final design=tableDesigns[index];
            final sample=TableDraft(10,rowCount:2,columnCount:2)..applyDesign(design.id)..x=.06..y=.08..w=.88..h=.84;
            sample.title='جدول نمونه';sample.headers[0]='ویژگی';sample.headers[1]='مقدار';
            sample.rows[0][0].text='نمونه';sample.rows[0][1].text='۱۰۰٪';
            sample.rows[1][0].text='کیفیت';sample.rows[1][1].text='عالی';
            sample.tableEntryAnimation='none';sample.tableExitAnimation='none';
            sample.headerAnimation='none';sample.animation='none';
            final selected=m.designId==design.id;
            return Card(clipBehavior:Clip.antiAlias,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12),side:BorderSide(color:selected?Theme.of(ctx).colorScheme.primary:Colors.transparent,width:2)),
              child:InkWell(onTap:()=>Navigator.pop(ctx,design.id),child:Column(children:[
                Expanded(child:Container(width:double.infinity,decoration:const BoxDecoration(gradient:LinearGradient(colors:[Color(0xff637b88),Color(0xff344957)])),
                  child:CustomPaint(painter:OverlayPainter(sample,1,false)))),
                Padding(padding:const EdgeInsets.all(6),child:Row(children:[Expanded(child:Text(design.name,maxLines:1,overflow:TextOverflow.ellipsis)),if(selected)const Icon(Icons.check_circle,size:17)])),
              ])));
          })),
      ])),
    ));
    if(choice!=null&&mounted&&draft==m)setState(()=>m.applyDesign(choice));
  }
  Future<void> editTrackStyle(TrackId id,{required bool colorOnly}) async{
    final m=draft;if(m==null||busy||id.isTable)return;
    if(player?.value.isPlaying==true)await player!.pause();
    if(!mounted||draft!=m)return;
    final clip=m.textClip(id);
    int color=m.trackColor(id);double font=m.trackFont(id);bool bold=m.trackBold(id);
    String family=m.trackFontFamily(id);bool inheritFamily=clip.fontFamily==null;
    final shadow=TextShadowStyle.fromJson(m.trackShadow(id).toJson());
    final yes=await showDialog<String>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,local)=>AlertDialog(
      title:Text(colorOnly?'رنگ این متن':'استایل این متن'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        Container(width:double.infinity,padding:const EdgeInsets.all(12),color:const Color(0xff344957),child:Text(m.trackText(id).isEmpty?'نمونه متن':m.trackText(id),textAlign:TextAlign.center,
          style:TextStyle(color:Color(color),fontFamily:family,fontVariations:persianWeight(family,bold),fontSize:12+font*.28,fontWeight:bold?FontWeight.bold:FontWeight.normal,shadows:textShadows(shadow,12+font*.28)))),
        if(colorOnly)Wrap(spacing:6,children:[for(final v in textColors)ChoiceChip(label:CircleAvatar(radius:12,backgroundColor:Color(v)),selected:v==color,onSelected:(_)=>local(()=>color=v))]),
        if(!colorOnly)...[
          OutlinedButton.icon(onPressed:()async{final selected=await fontGallery(family,allowInherit:true,sample:m.trackText(id));if(selected!=null&&ctx.mounted)local((){inheritFamily=selected=='inherit';family=inheritFamily?(id.isHeader?m.headerFontFamily:m.cellFontFamily):selected;});},icon:const Icon(Icons.font_download_outlined),label:Text('فونت: ${persianFont(family).name}')),
          Text('اندازه فونت: ${font.round()}٪'),Slider(min:15,max:95,value:font,onChanged:(v)=>local(()=>font=v)),
          SwitchListTile(value:bold,onChanged:(v)=>local(()=>bold=v),title:const Text('ضخیم (Bold)')),
          SwitchListTile(value:shadow.enabled,onChanged:(v)=>local(()=>shadow.enabled=v),title:const Text('سایه متن')),
          if(shadow.enabled)...[
            Wrap(spacing:4,children:[for(final v in shadowColors)ChoiceChip(label:CircleAvatar(radius:8,backgroundColor:Color(v)),selected:v==shadow.color,onSelected:(_)=>local(()=>shadow.color=v))]),
            const Text('شدت سایه'),Slider(min:0,max:1,value:shadow.opacity,onChanged:(v)=>local(()=>shadow.opacity=v)),
            const Text('محوشدگی'),Slider(min:0,max:40,value:shadow.blur,onChanged:(v)=>local(()=>shadow.blur=v)),
            const Text('فاصله افقی'),Slider(min:-30,max:30,value:shadow.dx,onChanged:(v)=>local(()=>shadow.dx=v)),
            const Text('فاصله عمودی'),Slider(min:-30,max:30,value:shadow.dy,onChanged:(v)=>local(()=>shadow.dy=v)),
          ],
        ],
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),
        TextButton(onPressed:()=>Navigator.pop(ctx,'reset'),child:const Text('پیش‌فرض گروه')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,'apply'),child:const Text('اعمال'))],
    )));
    if(yes!=null&&mounted&&draft==m)setState((){
      if(colorOnly){clip.color=yes=='reset'?null:color;}else{clip.fontSize=yes=='reset'?null:font;clip.bold=yes=='reset'?null:bold;clip.shadow=yes=='reset'?null:shadow;clip.fontFamily=yes=='reset'||inheritFamily?null:family;}
    });
  }
  Future<void> tableAppearance() async{
    final m=draft;if(m==null||busy)return;
    int rows=m.rows.length,cols=m.headers.length;
    double w=m.w,h=m.h,opacity=m.opacity,radius=m.cornerRadius,x=m.x,y=m.y;
    bool showTitle=m.showTitle;
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,local)=>AlertDialog(
      title:const Text('ابعاد و ساختار جدول'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        Row(children:[
          Expanded(child:DropdownButtonFormField<int>(initialValue:rows,decoration:const InputDecoration(labelText:'سطر داده'),items:List.generate(10,(i)=>DropdownMenuItem(value:i+1,child:Text('${i+1}'))),onChanged:(v){if(v!=null)local(()=>rows=v);})),
          const SizedBox(width:12),
          Expanded(child:DropdownButtonFormField<int>(initialValue:cols,decoration:const InputDecoration(labelText:'ستون'),items:List.generate(5,(i)=>DropdownMenuItem(value:i+1,child:Text('${i+1}'))),onChanged:(v){if(v!=null)local(()=>cols=v);})),
        ]),
        if(rows<m.rows.length||cols<m.headers.length)const Padding(padding:EdgeInsets.only(top:8),child:Text('با کاهش تعداد، نوشته‌ها و نوارهای خارج از ابعاد جدید حذف می‌شوند.')),
        const SizedBox(height:12),
        Text('عرض: ${(w*100).round()}٪'),Slider(min:.15,max:1,value:w,onChanged:(v)=>local(()=>w=v)),
        Text('ارتفاع: ${(h*100).round()}٪'),Slider(min:.08,max:1,value:h,onChanged:(v)=>local(()=>h=v)),
        Text('شفافیت پس‌زمینه: ${((1-opacity)*100).round()}٪'),Slider(min:0,max:1,value:1-opacity,onChanged:(v)=>local(()=>opacity=1-v)),
        Text('گردی گوشه: ${radius.toStringAsFixed(2)}'),Slider(min:0,max:.45,value:radius,onChanged:(v)=>local(()=>radius=v)),
        SwitchListTile(value:showTitle,onChanged:(v)=>local(()=>showTitle=v),title:const Text('نمایش عنوان کلی')),
        TextButton(onPressed:()=>local((){w=.9;h=.35;x=.05;y=.12;}),child:const Text('بازنشانی اندازه و موقعیت')),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('اعمال'))],
    )));
    if(yes!=true||!mounted||draft!=m)return;
    if(rows<m.rows.length||cols<m.headers.length){
      final confirm=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('حذف سطر یا ستون؟'),content:const Text('متن و زمان‌بندی خانه‌های حذف‌شده از بین می‌رود. سایر خانه‌ها حفظ می‌شوند.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('تأیید حذف'))]));
      if(confirm!=true||!mounted||draft!=m)return;
    }
    setState((){m.resize(rows,cols);m.w=w;m.h=h;m.x=x;m.y=y;m.opacity=opacity;m.cornerRadius=radius;m.showTitleOverride=showTitle;m.normalize(duration);guide=true;if(!m.tracks.contains(selectedTrack))selectedTrack=const TrackId(-1,0);});
  }
  Future<void> editGroupSound(bool header) async{
    final m=draft;if(m==null||busy)return;
    if(player?.value.isPlaying==true)await player!.pause();
    if(!mounted||draft!=m)return;
    String kind=header?m.headerSound:m.sound,category='all',query='';
    double volume=header?m.headerSoundVolume:m.soundVolume;
    String? failure,playing;
    final yes=await showModalBottomSheet<bool>(context:context,isScrollControlled:true,useSafeArea:true,builder:(ctx)=>StatefulBuilder(builder:(ctx,local){
      final filtered=studioSounds.where((s)=>(category=='all'||s.category==category)&&(s.name.contains(query)||s.id.toLowerCase().contains(query.toLowerCase()))).toList();
      return FractionallySizedBox(heightFactor:.86,child:Padding(padding:EdgeInsets.fromLTRB(12,8,12,12+MediaQuery.viewInsetsOf(ctx).bottom),child:Column(children:[
        Row(children:[
          Expanded(child:Text(header?'افکت سرستون‌ها':'افکت سلول‌ها',style:Theme.of(ctx).textTheme.titleLarge)),
          IconButton(onPressed:()=>Navigator.pop(ctx,false),icon:const Icon(Icons.close)),
        ]),
        TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'جستجوی افکت صوتی'),onChanged:(v)=>local(()=>query=v.trim())),
        SizedBox(height:46,child:ListView(scrollDirection:Axis.horizontal,children:[
          for(final entry in soundCategories.entries)Padding(padding:const EdgeInsets.symmetric(horizontal:3),child:ChoiceChip(label:Text(entry.value),selected:category==entry.key,onSelected:(_)=>local(()=>category=entry.key))),
        ])),
        Expanded(child:ListView.builder(itemCount:filtered.length,itemBuilder:(context,i){
          final s=filtered[i];
          return ListTile(dense:true,selected:kind==s.id,leading:Icon(kind==s.id?Icons.check_circle:Icons.radio_button_unchecked),
            title:Text(s.name),subtitle:Text(s.id=='none'?'بدون افکت':soundCategories[s.category]??'افکت'),
            onTap:()=>local((){kind=s.id;failure=null;}),
            trailing:s.id=='none'?null:IconButton(tooltip:'شنیدن نمونه',icon:Icon(playing==s.id?Icons.hourglass_top:Icons.play_circle_outline),onPressed:playing!=null?null:()async{
              local((){playing=s.id;failure=null;});
              try{await soundPreview.play(s.id,volume>0?volume:.4);}catch(e){if(ctx.mounted)local(()=>failure=error(e));}
              finally{if(ctx.mounted)local(()=>playing=null);}
            }));
        })),
        if(failure!=null)Text(failure!,style:TextStyle(color:Theme.of(ctx).colorScheme.error)),
        Text('بلندی صدا: ${(volume*100).round()}٪ • ${studioSound(kind).name}'),
        Slider(min:0,max:1,value:volume,onChanged:(v)=>local(()=>volume=v)),
        SizedBox(width:double.infinity,child:FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('اعمال به این گروه'))),
      ])));
    }));
    if(yes==true&&mounted&&draft==m)setState((){
      if(header){m.headerSound=kind;m.headerSoundVolume=volume;}else{m.sound=kind;m.soundVolume=volume;}
    });
  }
  Future<void> editTableColor({required bool lines}) async{
    final m=draft;if(m==null||busy)return;
    if(player?.value.isPlaying==true)await player!.pause();
    if(!mounted||draft!=m)return;
    final initial=lines?m.lineColorOverride:m.backgroundColorOverride;
    final preset=lines?m.design.line:m.design.background;
    final wasGuide=guide;
    setState(()=>guide=true);
    final result=await showModalBottomSheet<TableColorResult>(
      context:context,isScrollControlled:true,useSafeArea:true,
      builder:(_)=>TableColorPicker(lines:lines,initial:initial,preset:preset,
        preview:(value){
          if(!mounted||draft!=m)return;
          setState((){if(lines){m.lineColorOverride=value;}else{m.backgroundColorOverride=value;}});
        }),
    );
    if(!mounted||draft!=m)return;
    setState((){if(lines){m.lineColorOverride=result==null?initial:result.color;}else{m.backgroundColorOverride=result==null?initial:result.color;}guide=result==null?wasGuide:true;});
  }
  void openTransparency(){
    final p=player;if(p?.value.isPlaying==true)unawaited(p!.pause().catchError((Object e){debugPrint('Pause: $e');}));
    setState((){quickTransparency=true;guide=true;});
  }
  Widget toolbarTool(IconData icon,String name,VoidCallback action)=>SizedBox(width:76,child:Tooltip(
    message:name,child:InkWell(onTap:busy?null:action,borderRadius:BorderRadius.circular(8),child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
      Icon(icon,size:22),const SizedBox(height:3),Text(name,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:11)),
    ]))));
  Widget toolbarHeader(String label,{required bool selected})=>SizedBox(height:34,child:Padding(padding:const EdgeInsets.symmetric(horizontal:8),child:Row(children:[
    Expanded(child:Text(label,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:11,fontWeight:FontWeight.bold))),
    TextButton.icon(
      key:const ValueKey('new-video'),
      style:TextButton.styleFrom(visualDensity:VisualDensity.compact,padding:const EdgeInsets.symmetric(horizontal:6),minimumSize:const Size(0,34),tapTargetSize:MaterialTapTargetSize.shrinkWrap),
      onPressed:busy?null:importVideo,icon:const Icon(Icons.video_library_outlined,size:16),label:const Text('فیلم جدید',style:TextStyle(fontSize:11))),
    IconButton(tooltip:'زیرنویس محیطی',visualDensity:VisualDensity.compact,padding:EdgeInsets.zero,constraints:const BoxConstraints.tightFor(width:34,height:34),onPressed:busy?null:openCaptionMode,icon:const Icon(Icons.subtitles_outlined,size:19)),
    if(selected)InkWell(onTap:busy?null:()=>setState((){selectedTrack=null;quickTransparency=false;editorTab=0;}),child:const Padding(padding:EdgeInsets.all(5),child:Icon(Icons.close,size:18))),
  ])));
  Widget captionToolbar(TableDraft m){
    final r=selectedRegion>=0&&selectedRegion<m.spatial.regions.length?m.spatial.regions[selectedRegion]:null;
    return Material(color:Theme.of(context).colorScheme.surfaceContainerHighest,child:Column(mainAxisSize:MainAxisSize.min,children:[
      SizedBox(height:34,child:Row(children:[
        IconButton(tooltip:'بازگشت به جدول',padding:EdgeInsets.zero,visualDensity:VisualDensity.compact,onPressed:busy?null:()=>setState(()=>captionMode=false),icon:const Icon(Icons.arrow_back,size:19)),
        Expanded(child:Text(r==null?'تدوین زیرنویس':'بخش '+(selectedRegion+1).toString()+' • '+r.start.toStringAsFixed(2)+'–'+r.end.toStringAsFixed(2)+'s',maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:11,fontWeight:FontWeight.bold))),
        TextButton(onPressed:busy?null:importVideo,child:const Text('فیلم جدید',style:TextStyle(fontSize:11))),
      ])),
      SizedBox(height:52,child:ListView(scrollDirection:Axis.horizontal,children:[
        toolbarTool(Icons.subtitles_outlined,m.spatial.cues.isEmpty?'ساخت زیرنویس':'ویرایش متن',()=>unawaited(m.spatial.cues.isEmpty?openSpatialEditor():openCaptionRows())),
        if(m.spatial.cues.isNotEmpty)toolbarTool(Icons.auto_awesome,'تولید مجدد',()=>unawaited(openSpatialEditor())),
        toolbarTool(Icons.table_chart_outlined,'بازگشت جدول',()=>setState(()=>captionMode=false)),
        toolbarTool(Icons.content_cut,'تقسیم نوار',splitCaptionRegion),
        toolbarTool(Icons.crop_free,'محیط بخش',()=>unawaited(editCaptionRegion(selectedRegion))),
        toolbarTool(Icons.schedule,'مرز دقیق',()=>unawaited(editCaptionBoundary())),
        toolbarTool(Icons.merge_type,'ادغام',()=>unawaited(mergeCaptionRegion())),
        toolbarTool(Icons.visibility_outlined,m.spatial.enabled?'پنهان زیرنویس':'نمایش زیرنویس',()=>setState(()=>m.spatial.enabled=!m.spatial.enabled)),
        toolbarTool(Icons.file_upload_outlined,'خروجی',()=>unawaited(export())),
      ])),
    ]));
  }
  Widget selectedToolbar(TableDraft m){
    final id=selectedTrack;
    if(id==null||!m.tracks.contains(id))return Material(color:Theme.of(context).colorScheme.surfaceContainerHighest,child:Column(mainAxisSize:MainAxisSize.min,children:[
      toolbarHeader('ابزارهای پروژه',selected:false),
      SizedBox(height:52,child:ListView(scrollDirection:Axis.horizontal,key:const PageStorageKey('project-tools'),children:[
        toolbarTool(Icons.table_chart_outlined,'جدول',()=>selectTrack(const TrackId(-1,0))),
        toolbarTool(Icons.auto_awesome,'هوش مصنوعی',()=>unawaited(analyze())),
        toolbarTool(Icons.subtitles_outlined,'زیرنویس محیطی',openCaptionMode),
        toolbarTool(Icons.add_box_outlined,'جدول جدید',()=>unawaited(newManualTable())),
        toolbarTool(Icons.file_upload_outlined,'خروجی',()=>unawaited(export())),
      ])),
    ]));
    final label=id.isTable?'کل جدول':id.isHeader?'سرستون ${id.col+1}':'سطر ${id.row}، ستون ${id.col+1}';
    Widget tool(IconData icon,String name,VoidCallback action)=>toolbarTool(icon,name,action);
    return Material(color:Theme.of(context).colorScheme.surfaceContainerHighest,child:Column(mainAxisSize:MainAxisSize.min,children:[
      toolbarHeader('$label • ${m.trackStart(id).toStringAsFixed(2)}–${m.trackEnd(id).toStringAsFixed(2)}s',selected:true),
      if(id.isTable&&quickTransparency)SizedBox(height:52,child:Row(children:[
        IconButton(tooltip:'بازگشت به ابزار جدول',onPressed:()=>setState(()=>quickTransparency=false),icon:const Icon(Icons.arrow_back)),
        Text('شفافیت ${(m.transparency*100).round()}٪',style:const TextStyle(fontSize:11)),
        Expanded(child:Slider(key:const ValueKey('live-transparency'),min:0,max:1,value:m.transparency,onChanged:busy?null:(v)=>setState(()=>m.transparency=v))),
      ]))else SizedBox(height:52,child:ListView(key:PageStorageKey(id.isTable?'table-tools':id.isHeader?'header-tools':'cell-tools'),scrollDirection:Axis.horizontal,children:[
        if(id.isTable)...[
          tool(Icons.add_box_outlined,'جدول جدید',()=>unawaited(newManualTable())),
          tool(Icons.aspect_ratio,'ابعاد جدول',()=>unawaited(tableAppearance())),
          tool(Icons.grid_view,'استایل جدول',()=>unawaited(designGallery())),
          tool(Icons.palette_outlined,'رنگ خطوط',()=>unawaited(editTableColor(lines:true))),
          tool(Icons.format_color_fill,'رنگ زمینه',()=>unawaited(editTableColor(lines:false))),
          tool(Icons.opacity,'شفافیت',openTransparency),
          tool(Icons.title,'عنوان کلی',()=>unawaited(editTrackText(id))),
          tool(Icons.open_with,'موقعیت',()=>setState((){largePreview=true;guide=true;})),
          tool(Icons.visibility_outlined,'راهنما',()=>setState(()=>guide=!guide)),
          tool(Icons.schedule,'زمان دقیق',()=>openSettingsPanel(1)),
          tool(Icons.tune,'تنظیمات جدول',()=>openSettingsPanel(4)),
        ]else...[
          tool(Icons.edit,'ویرایش متن',()=>unawaited(editTrackText(id))),
          tool(Icons.palette_outlined,'رنگ متن',()=>unawaited(editTrackStyle(id,colorOnly:true))),
          tool(Icons.format_paint,'استایل متن',()=>unawaited(editTrackStyle(id,colorOnly:false))),
          tool(Icons.font_download_outlined,'فونت فارسی',()=>unawaited(chooseTrackFont(id))),
          tool(Icons.volume_up,'افکت صوتی',()=>unawaited(editGroupSound(id.isHeader))),
          tool(Icons.tune,'استایل گروه',()=>openSettingsPanel(id.isHeader?2:3)),
        ],
        tool(Icons.login,'ورود',()=>unawaited(editTrackEdge(id,true))),
        tool(Icons.logout,'خروج',()=>unawaited(editTrackEdge(id,false))),
      ])),
    ]));
  }
  Future<void> editTrackText(TrackId id) async {
    final m=draft;if(m==null||busy)return;
    if(player?.value.isPlaying==true)await player!.pause();
    if(!mounted||draft!=m)return;
    String text=m.trackText(id);
    final clip=id.isTable?null:m.textClip(id);
    bool custom=clip!=null&&(clip.fontSize!=null||clip.color!=null||clip.bold!=null);
    double font=id.isTable?m.headerFontSize:m.trackFont(id);
    int color=id.isTable?m.headerColor:m.trackColor(id);
    bool bold=id.isTable?m.headerBold:m.trackBold(id);
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,local)=>AlertDialog(
      title:Text(id.isTable?'عنوان کلی جدول':id.isHeader?'متن سرستون ${id.col+1}':'متن سطر ${id.row}، ستون ${id.col+1}'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextFormField(initialValue:text,maxLines:3,autofocus:true,onChanged:(v)=>local(()=>text=v),decoration:const InputDecoration(labelText:'متن')),
        if(!id.isTable)...[
          SwitchListTile(contentPadding:EdgeInsets.zero,value:custom,onChanged:(v)=>local(()=>custom=v),title:const Text('استایل مستقل این متن')),
          if(custom)...[
            Container(width:double.infinity,padding:const EdgeInsets.all(8),color:const Color(0xff344957),child:Text(text.isEmpty?'نمونه متن':text,textAlign:TextAlign.center,style:TextStyle(fontSize:8+font*.24,color:Color(color),fontWeight:bold?FontWeight.bold:FontWeight.normal,fontFamily:m.trackFontFamily(id)))),
            Text('اندازه فونت: ${font.round()}٪'),Slider(min:15,max:95,value:font,onChanged:(v)=>local(()=>font=v)),
            SwitchListTile(contentPadding:EdgeInsets.zero,value:bold,onChanged:(v)=>local(()=>bold=v),title:const Text('فونت ضخیم')),
            Wrap(spacing:4,children:[for(final v in textColors)ChoiceChip(label:CircleAvatar(radius:10,backgroundColor:Color(v)),selected:v==color,onSelected:(_)=>local(()=>color=v))]),
          ],
        ],
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('لغو')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('ذخیره'))],
    )));
    if(ok==true&&mounted&&draft==m)setState((){
      if(id.isTable){m.title=text;}
      else{
        if(id.isHeader){m.headers[id.col]=text;}else{m.rows[id.row-1][id.col].text=text;}
        final target=clip!;target.fontSize=custom?font:null;target.color=custom?color:null;target.bold=custom?bold:null;
      }
    });
  }
  Future<void> editTrackEdge(TrackId id,bool entry) async {
    final m=draft;if(m==null||busy)return;
    if(player?.value.isPlaying==true)await player!.pause();
    if(!mounted||draft!=m)return;
    final clip=id.isTable?null:m.textClip(id);
    final isCell=!id.isTable&&!id.isHeader;
    final start=m.trackStart(id),end=m.trackEnd(id);
    bool inheritTime=entry?isCell&&m.rows[id.row-1][id.col].followsHeader:clip!=null&&clip.end==null;
    bool inheritAnim=entry&&clip!=null&&clip.entryAnimation==null;
    String animation=entry?m.trackEntry(id):m.trackExit(id);
    double seconds=entry?m.trackEntrySeconds(id):m.trackExitSeconds(id);
    String raw=(entry?start:end).toStringAsFixed(3);
    int fieldVersion=0;String? invalid;
    final labels=<String,String>{
      'none':entry?'بدون انیمیشن':'خروج فوری','fade':'محو تدریجی','zoom':'زوم نرم',
      'bottom':entry?'ورود از پایین':'خروج به پایین','top':entry?'ورود از بالا':'خروج به بالا',
      'right':entry?'ورود از راست':'خروج به راست','left':entry?'ورود از چپ':'خروج به چپ','wipe':entry?'باز شدن از راست':'بسته شدن به راست',
    };
    if(animation=='up')animation='bottom';
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,local)=>AlertDialog(
      title:Text(entry?'تنظیم ورود':'تنظیم خروج'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        if((entry&&isCell)||(!entry&&!id.isTable))CheckboxListTile(contentPadding:EdgeInsets.zero,value:inheritTime,
          title:Text(entry?'هم‌زمان با سرستون':'تا پایان جدول'),
          onChanged:(v)=>local((){inheritTime=v??false;if(inheritTime){raw=(entry?m.headerTimes[id.col]:m.end).toStringAsFixed(3);fieldVersion++;}invalid=null;})),
        TextFormField(key:ValueKey(fieldVersion),initialValue:raw,enabled:!inheritTime,textDirection:TextDirection.ltr,
          keyboardType:const TextInputType.numberWithOptions(decimal:true),onChanged:(v)=>raw=v,
          decoration:InputDecoration(labelText:entry?'شروع (ثانیه)':'ناپدید شدن کامل (ثانیه)',errorText:invalid)),
        TextButton(onPressed:()=>local((){inheritTime=false;raw=time.toStringAsFixed(3);fieldVersion++;invalid=null;}),child:const Text('استفاده از زمان فعلی فیلم')),
        if(entry&&!id.isTable)CheckboxListTile(contentPadding:EdgeInsets.zero,value:inheritAnim,onChanged:(v)=>local(()=>inheritAnim=v??false),title:const Text('انیمیشن پیش‌فرض گروه')),
        DropdownButtonFormField<String>(key:ValueKey('edge-$animation'),initialValue:labels.containsKey(animation)?animation:'fade',
          decoration:const InputDecoration(labelText:'نوع انیمیشن'),
          items:labels.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value))).toList(),
          onChanged:inheritAnim?null:(v){if(v!=null)local(()=>animation=v);}),
        if(animation!='none'&&!inheritAnim)...[
          Text('مدت انیمیشن: ${seconds.toStringAsFixed(2)} ثانیه'),
          Slider(min:.1,max:2.5,value:seconds,onChanged:(v)=>local(()=>seconds=v)),
        ],
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('لغو')),FilledButton(onPressed:(){
        final v=parseTime(raw);
        final range=m.trackBoundaryRange(id,entry);
        final lo=range.min,hi=range.max;
        if(!inheritTime&&(v==null||!v.isFinite||v<lo||v>hi)){local(()=>invalid='زمان خارج از محدوده نوار است');return;}
        Navigator.pop(ctx,true);
      },child:const Text('ذخیره'))],
    )));
    if(ok==true&&mounted&&draft==m)setState((){
      if(inheritTime){
        if(entry&&isCell){m.rows[id.row-1][id.col].inherit(m.headerTimes[id.col]);}
        else if(!entry&&clip!=null){clip.end=null;}
      }else{m.setTrackBoundary(id,entry,parseTime(raw)!);}
      if(id.isTable){
        if(entry){m.tableEntryAnimation=animation;m.tableEntryDuration=seconds;}else{m.tableExitAnimation=animation;m.tableExitDuration=seconds;}
      }else if(entry){
        final target=clip!;target.entryAnimation=inheritAnim?null:animation;target.entryDuration=inheritAnim?null:seconds;
      }else{final target=clip!;target.exitAnimation=animation;target.exitDuration=seconds;}
    });
  }
  void trimTrack(TrackId id,bool entry,double value){
    final m=draft;if(m==null||busy)return;
    setState(()=>m.setTrackBoundary(id,entry,value));
  }
  Future<void> timelineSeek(double value) async {
    final p=player;if(p==null||busy)return;
    queuedTimelineSeek=value;
    if(timelineSeekRunning)return;
    timelineSeekRunning=true;
    final epoch=videoEpoch;
    seeking=true;syncPlayback();
    if(guide)setState(()=>guide=false);
    double target=value;
    try{
      if(p.value.isPlaying)await p.pause();
      while(mounted&&p==player&&epoch==videoEpoch&&queuedTimelineSeek!=null){
        target=queuedTimelineSeek!;queuedTimelineSeek=null;
        frameTime.value=target;
        await p.seekTo(Duration(microseconds:(target*1000000).round()));
      }
      if(mounted&&p==player&&epoch==videoEpoch)resetClock(target);
    }catch(e){if(mounted&&epoch==videoEpoch)message(error(e));}
    finally{if(epoch==videoEpoch){timelineSeekRunning=false;queuedTimelineSeek=null;seeking=false;if(mounted)syncPlayback();}}
  }
  double? parseTime(String s){const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩';for(var i=0;i<10;i++){s=s.replaceAll(fa[i],'$i').replaceAll(ar[i],'$i');}return double.tryParse(s.replaceAll('٫','.').trim());}
  Future<void> editTableBoundary(TableDraft m,{required bool entry}) async {
    String raw=(entry?m.start:m.end).toStringAsFixed(3);
    String? invalid;
    final value=await showDialog<double>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,local)=>AlertDialog(
      title:Text(entry?'ثانیه شروع ورود جدول':'ثانیه ناپدید شدن کامل جدول'),
      content:TextFormField(initialValue:raw,autofocus:true,textDirection:TextDirection.ltr,
        keyboardType:const TextInputType.numberWithOptions(decimal:true),onChanged:(v)=>raw=v,
        decoration:InputDecoration(labelText:'زمان (ثانیه)',errorText:invalid)),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('لغو')),
        FilledButton(onPressed:(){
          final n=parseTime(raw),lo=entry?0.0:m.start,hi=entry?m.end:duration;
          if(n==null||!n.isFinite||n<lo||n>hi){local(()=>invalid='زمان باید در محدوده فیلم و بازه جدول باشد');return;}
          Navigator.pop(ctx,n);
        },child:const Text('ذخیره'))],
    )));
    if(value!=null&&mounted&&draft==m)setState((){if(entry){m.start=value;}else{m.end=value;}m.normalize(duration);});
  }
  Widget tableTimingPanel(TableDraft m){
    const entryLabels={'none':'بدون انیمیشن','fade':'محو به داخل','zoom':'بزرگ شدن نرم','bottom':'ورود از پایین','top':'ورود از بالا','right':'ورود از راست','left':'ورود از چپ','wipe':'باز شدن از راست'};
    const exitLabels={'none':'ناپدید شدن فوری','fade':'محو تدریجی','zoom':'کوچک شدن و محو','bottom':'خروج به پایین','top':'خروج به بالا','right':'خروج به راست','left':'خروج به چپ','wipe':'بسته شدن به راست'};
    final hiddenCount=m.revealTimes.where((at)=>at>=m.end).length;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      const Divider(),
      Text('زمان‌بندی و انیمیشن کل جدول',style:Theme.of(context).textTheme.titleLarge),
      const Text('این تنظیمات روی کادر، پس‌زمینه، عنوان و تمام خانه‌ها با هم اعمال می‌شوند؛ زمان‌بندی و انیمیشن متن‌ها مستقل است.'),
      slider('زمان شروع ورود (ثانیه)',m.start,0,m.end,(v){m.start=v;m.normalize(duration);}),
      Wrap(spacing:8,runSpacing:4,children:[
        OutlinedButton(onPressed:busy?null:()=>editTableBoundary(m,entry:true),child:const Text('ورود زمان دقیق')),
        TextButton(onPressed:busy?null:()=>setState((){m.start=bounded(time,0,m.end);m.normalize(duration);}),child:const Text('شروع در زمان فعلی فیلم')),
      ]),
      choice('انیمیشن ورود کل جدول',m.tableEntryAnimation,entryLabels,(v)=>m.tableEntryAnimation=v),
      if(m.tableEntryAnimation!='none')slider('مدت انیمیشن ورود (ثانیه)',m.tableEntryDuration,.1,2.5,(v)=>m.tableEntryDuration=v),
      const SizedBox(height:12),
      slider('زمان ناپدید شدن کامل (ثانیه)',m.end,m.start,duration,(v){m.end=v;m.normalize(duration);}),
      Wrap(spacing:8,runSpacing:4,children:[
        OutlinedButton(onPressed:busy?null:()=>editTableBoundary(m,entry:false),child:const Text('ورود زمان دقیق')),
        TextButton(onPressed:busy?null:()=>setState((){m.end=bounded(time,m.start,duration);m.normalize(duration);}),child:const Text('پایان در زمان فعلی')),
        TextButton(onPressed:busy?null:()=>setState((){m.end=duration;m.normalize(duration);}),child:const Text('تا پایان فیلم')),
      ]),
      choice('انیمیشن خروج کل جدول',m.tableExitAnimation,exitLabels,(v)=>m.tableExitAnimation=v),
      if(m.tableExitAnimation!='none')slider('مدت انیمیشن خروج (ثانیه)',m.tableExitDuration,.1,2.5,(v)=>m.tableExitDuration=v),
      Text('شروع خروج: ${m.exitStart.toStringAsFixed(2)} • ناپدید شدن کامل: ${m.end.toStringAsFixed(2)} ثانیه'),
      if(m.effectiveEntryDuration+0.001<m.tableEntryDuration&&m.tableEntryAnimation!='none'||m.effectiveExitDuration+0.001<m.tableExitDuration&&m.tableExitAnimation!='none')
        const Text('بازه نمایش کوتاه است؛ انیمیشن‌ها متناسب با آن کوتاه می‌شوند.'),
      if(hiddenCount>0)Text('$hiddenCount متن زمان‌بندی‌شده بعد از پایان جدول نمایش داده نمی‌شود؛ زمان اصلی آن‌ها حفظ شده است.'),
      const Text('برای دیدن ورود و خروج واقعی، فیلم را پخش کنید یا راهنمای موقعیت را خاموش کنید.'),
    ]);
  }
  Widget slider(String label,double value,double min,double max,ValueChanged<double> onChange)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[Text('$label: ${value.toStringAsFixed(2)}'),Slider(value:bounded(value,min,max),min:min,max:max,onChanged:busy||max<=min?null:(v)=>setState(()=>onChange(v)))]);
  Widget playControls(VideoPlayerController p)=>ValueListenableBuilder<VideoPlayerValue>(valueListenable:p,builder:(ctx,v,_)=>Row(children:[IconButton(onPressed:busy?null:()async{if(v.isPlaying){await p.pause();}else{setState(()=>guide=false);if(time>=duration-.03){await p.seekTo(Duration.zero);resetClock(0);}lastSoundTime=time-.001;await p.play();}},icon:Icon(v.isPlaying?Icons.pause:Icons.play_arrow)),Expanded(child:Slider(min:0,max:duration,value:bounded(v.position.inMilliseconds/1000,0,duration),onChangeStart:busy?null:(_){seeking=true;syncPlayback();},onChangeEnd:busy?null:(s)=>seekPreview(s,finish:true),onChanged:busy?null:(s)=>seekPreview(s,finish:false))),Text('${(v.position.inMilliseconds/1000).toStringAsFixed(1)} / ${duration.toStringAsFixed(1)}',textDirection:TextDirection.ltr) ]));
  Future<void> newManualTable() async{
    final m=draft;if(m==null||busy)return;
    if(player?.value.isPlaying==true)await player!.pause();
    if(!mounted||draft!=m)return;
    final next=m.newStyledTable(time>=duration-.001?0:time);
    setState((){
      tables.add(next);activeTable=tables.length-1;
      selectedTrack=const TrackId(-1,0);quickTransparency=false;largePreview=false;guide=true;editorTab=0;captionMode=false;
    });
  }
  Future<void> showEditorStatus() async{
    await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:const Text('وضعیت پروژه'),content:Text('$status\n\n$nativeStatus'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('بستن'))]));
  }
  void openSettingsPanel(int panel){
    if(busy)return;
    setState((){editorTab=panel;largePreview=false;quickTransparency=false;});
  }
  Widget contextualSettings(TableDraft m)=>Column(children:[
    Row(children:[
      IconButton(tooltip:'بازگشت به تایم‌لاین',onPressed:()=>setState(()=>editorTab=0),icon:const Icon(Icons.arrow_back)),
      Expanded(child:Text(editorTab==1?'زمان‌بندی جدول':editorTab==2?'تنظیمات گروه سرستون‌ها':editorTab==3?'تنظیمات گروه سلول‌ها':'تنظیمات جدول',style:Theme.of(context).textTheme.titleSmall)),
      TextButton(onPressed:()=>setState(()=>editorTab=0),child:const Text('تمام')),
    ]),
    Expanded(child:ListView(padding:const EdgeInsets.symmetric(horizontal:10),children:[
      if(editorTab==1)tableTimingPanel(m)
      else if(editorTab==2)stylePanel(m,true)
      else if(editorTab==3)stylePanel(m,false)
      else ...[
        OutlinedButton(onPressed:busy?null:tableAppearance,child:const Text('ابعاد، سطر و ستون')),
        OutlinedButton(onPressed:busy?null:designGallery,child:const Text('گالری طرح‌ها')),
        OutlinedButton(onPressed:busy?null:()=>editTableColor(lines:true),child:const Text('رنگ خطوط جدول')),
        OutlinedButton(onPressed:busy?null:()=>editTableColor(lines:false),child:const Text('رنگ پس‌زمینه جدول')),
        OutlinedButton(onPressed:busy?null:()=>editTrackText(const TrackId(-1,0)),child:const Text('عنوان کلی')),
        OutlinedButton(onPressed:busy?null:()=>openSettingsPanel(1),child:const Text('زمان‌بندی کل جدول')),
        OutlinedButton(onPressed:busy?null:()=>openSettingsPanel(2),child:const Text('استایل گروه سرستون‌ها')),
        OutlinedButton(onPressed:busy?null:()=>openSettingsPanel(3),child:const Text('استایل گروه سلول‌ها')),
      ],
    ])),
  ]);
  @override Widget build(BuildContext context){
    final p=player,m=draft;
    return PopScope<Object?>(canPop:p==null&&!busy&&!leavingProject&&!restoringProject,onPopInvokedWithResult:(didPop,_) {if(!didPop)unawaited(editorBack());},child:Scaffold(
      appBar:AppBar(toolbarHeight:44,leading:p==null?null:IconButton(tooltip:captionMode?'بازگشت به جدول':'بازگشت',onPressed:busy?null:()=>unawaited(editorBack()),icon:const Icon(Icons.arrow_back)),title:const Text('جدول‌ساز خاتون • 0.5.9',maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:17)),actions:[
        if(p!=null)IconButton(tooltip:largePreview?'بازگشت به تایم‌لاین':'بزرگ کردن پیش‌نمایش',onPressed:busy?null:()=>setState(()=>largePreview=!largePreview),icon:Icon(largePreview?Icons.fullscreen_exit:Icons.fullscreen)),
        if(p!=null)IconButton(onPressed:busy?null:export,tooltip:'خروجی MP4 به گالری',icon:const Icon(Icons.file_upload_outlined)),
        IconButton(onPressed:busy||restoringProject?null:importVideo,icon:const Icon(Icons.video_library),tooltip:p==null?'وارد کردن فیلم':'وارد کردن فیلم جدید'),
        if(p!=null)PopupMenuButton<String>(tooltip:'عملیات پروژه',enabled:!busy,onSelected:(v){
          if(v=='video'){unawaited(importVideo());}
          else if(v=='home'){unawaited(returnToVideoPicker());}
          else if(v=='spatial'){openCaptionMode();}
          else if(v=='ai'){unawaited(analyze());}
          else if(v=='new'){unawaited(newManualTable());}
          else if(v=='guide'){setState(()=>guide=!guide);}
          else if(v=='status'){unawaited(showEditorStatus());}
          else if(v=='save'){saveProject(notify:true);}
        },itemBuilder:(_)=>[
          const PopupMenuItem(value:'save',child:Text('ذخیره پروژه اکنون')),
          const PopupMenuItem(value:'video',child:Text('وارد کردن فیلم جدید')),
          const PopupMenuItem(value:'home',child:Text('بازگشت به انتخاب فیلم')),
          const PopupMenuItem(value:'spatial',child:Text('زیرنویس هوشمند محیطی')),
          const PopupMenuItem(value:'ai',child:Text('پیشنهاد هوش مصنوعی')),
          const PopupMenuItem(value:'new',child:Text('جدول دستی جدید')),
          PopupMenuItem(value:'guide',child:Text(guide?'خاموش کردن راهنمای موقعیت':'روشن کردن راهنمای موقعیت')),
          const PopupMenuItem(value:'status',child:Text('وضعیت پروژه و موتور خروجی')),
        ]),
      ]),
      bottomNavigationBar:p==null||m==null?null:SafeArea(top:false,child:KeyedSubtree(key:const ValueKey('fixed-editor-toolbar'),child:captionMode?captionToolbar(m):selectedToolbar(m))),
      body:SafeArea(bottom:p==null,child:p==null||m==null?Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
        const Icon(Icons.video_library_outlined,size:72),const SizedBox(height:16),
        if(hasSavedProject&&!restoringProject)FilledButton.icon(onPressed:busy?null:restoreProject,icon:const Icon(Icons.restore),label:const Text('ادامه پروژه قبلی')),
        FilledButton.icon(onPressed:busy||restoringProject?null:importVideo,icon:const Icon(Icons.add),label:const Text('انتخاب فیلم از گالری')),
        if(busy||restoringProject)const CircularProgressIndicator(),
        if(restoringProject)const Text('در حال بازیابی پروژه…'),
      ])):Column(children:[
        if(busy)LinearProgressIndicator(value:exporting?progress:null),
        if(busy&&!exporting)Text(status,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:11)),
        if(aiStop!=null)Row(mainAxisAlignment:MainAxisAlignment.center,children:[Text('$aiElapsed ثانیه'),TextButton(onPressed:aiStop!.stopped?null:(){aiStop!.cancel();setState(()=>status='درخواست توقف؛ در حال آزادسازی موتور فعلی…');},child:const Text('توقف تحلیل'))]),
        if(exporting)TextButton(onPressed:()async{try{await bridge.invokeMethod('cancel');}catch(e){message(error(e));}},child:const Text('لغو خروجی')),
        Expanded(child:Column(children:[
          Expanded(child:Column(children:[
            Expanded(child:LayoutBuilder(builder:(ctx,space)=>preview(p,m,maxHeight:space.maxHeight))),
            SizedBox(height:42,child:playControls(p)),
          ])),
          if(!largePreview)Expanded(child:Column(children:[
            if(!captionMode)tableSelector(),
            Expanded(child:Padding(padding:const EdgeInsets.symmetric(horizontal:6),child:captionMode?(m.spatial.cues.isEmpty?Center(child:Column(mainAxisSize:MainAxisSize.min,children:[const Text('مرحله ۱: ساخت زیرنویس فارسی'),const SizedBox(height:8),FilledButton.icon(onPressed:busy?null:openSpatialEditor,icon:const Icon(Icons.subtitles),label:const Text('ساخت زیرنویس'))])):SpatialTimeline(key:ObjectKey(m),track:m.spatial,duration:duration,clock:frameTime,selected:selectedRegion,disabled:busy,
              onSelect:(i){setState(()=>selectedRegion=i);},onEdit:(i){setState(()=>selectedRegion=i);final r=m.spatial.regions[i];unawaited(openCaptionRows(at:time>=r.start&&time<r.end?time:r.start));},onDepth:(i)=>unawaited(editCaptionRegion(i)),onText:(cue)=>unawaited(openCaptionRows(at:cue.start)),onSeek:(v)=>unawaited(timelineSeek(v)))):IndexedStack(index:editorTab==0?0:1,children:[
              TrackTimeline(key:ObjectKey(m),model:m,clock:frameTime,disabled:busy,
                selected:selectedTrack,snapEnabled:timelineSnap,initialZoom:timelineZoom,onSnapChanged:(v)=>setState(()=>timelineSnap=v),onZoomChanged:(v)=>timelineZoom=v,
                onSelect:selectTrack,onText:openTrack,onEdge:editTrackEdge,onTrim:trimTrack,onSeek:(v)=>unawaited(timelineSeek(v)),
                onTrimStart:(){if(p.value.isPlaying)unawaited(p.pause().catchError((Object e){debugPrint('Pause: $e');}));}),
              if(editorTab!=0)contextualSettings(m)else const SizedBox.shrink(),
            ]))),
          ])),
        ])),
      ])),
    ));
  }
}


class OverlayPainter extends CustomPainter {
  final TableDraft m;final List<TableDraft>? tables;final double initialTime;final bool guide,hideTable;final ValueNotifier<double>? frameClock;
  OverlayPainter(this.m,this.initialTime,this.guide,{this.frameClock,this.hideTable=false,this.tables}):super(repaint:frameClock);
  double get t=>frameClock?.value??initialTime;
  @override void paint(Canvas canvas,Size s){
    if(!hideTable){
      for(final table in tables??[m]){
        if(!table.tableVisible||(guide&&identical(table,m)))continue;
        OverlayPainter(table,t,false).paintTable(canvas,s);
      }
      if(guide&&m.tableVisible)paintTable(canvas,s);
    }
    drawSpatialCaption(canvas,s,m.spatial,m.spatial.at(t),time:t);
  }
  void paintTable(Canvas canvas,Size s){
    final motion=m.motionAt(t,guide:guide);
    if(!motion.visible)return;
    final x=m.x*s.width,y=m.y*s.height,w=m.w*s.width,h=m.h*s.height;
    final design=m.design;
    final titleH=m.title.isEmpty||!m.showTitle?0.0:h/(m.rows.length+2),ch=(h-titleH)/(m.rows.length+1),cw=w/m.headers.length;
    final frame=Rect.fromLTWH(x,y,w,h);
    final rr=RRect.fromRectAndRadius(frame,Radius.circular((w<h?w:h)*m.cornerRadius));
    final paint=Paint()..color=Color(m.backgroundColor).withAlpha((255*m.opacity).round());
    const gold=Color(0xffffd66a);
    final alpha=tableAlpha(m.tableEntryAnimation,motion.entry)*tableAlpha(m.tableExitAnimation,motion.exit);
    if(alpha<=0)return;
    canvas.save();canvas.clipRect(Offset.zero&s);
    applyTableMotion(canvas,s,frame,m.tableEntryAnimation,motion.entry);
    applyTableMotion(canvas,s,frame,m.tableExitAnimation,motion.exit);
    final layer=alpha<1;
    if(layer)canvas.saveLayer(frame.inflate(2),Paint()..color=Color.fromARGB((255*alpha).round(),0,0,0));
    canvas.save();canvas.clipRRect(rr);
    if(design.grid=='body')canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x,y+titleH+ch,w,h-titleH-ch),Radius.circular((w<h?w:h)*m.cornerRadius)),paint);
    else canvas.drawRRect(rr,paint);
    if(titleH>0)label(canvas,m.title,Rect.fromLTWH(x,y,w,titleH),Color(m.headerColor),m.headerFontSize,m.headerBold,m.headerShadow,family:m.headerFontFamily);
    for(var r=0;r<=m.rows.length;r++){
      for(var c=0;c<m.headers.length;c++){
        final rect=Rect.fromLTWH(x+w-(c+1)*cw,y+titleH+r*ch,cw,ch);
        if(r==0&&design.grid!='none'&&design.grid!='body')canvas.drawRect(rect,Paint()..color=Color(m.tableHeaderBackground).withAlpha((180*m.opacity).round()));
        final grid=Paint()..color=Color(m.lineColor)..style=PaintingStyle.stroke..strokeWidth=(s.width*.0014).clamp(.5,100).toDouble();
        if(design.grid=='full'||(design.grid=='body'&&r>0))canvas.drawRect(rect,grid);
        if(design.grid=='inner'&&c>0)canvas.drawLine(rect.topRight,rect.bottomRight,grid);
        if((design.grid=='inner'||design.grid=='horizontal')&&r>0&&c==0)canvas.drawLine(Offset(x,rect.top),Offset(x+w,rect.top),grid);
        reveal(canvas,TrackId(r,c),rect);
      }
    }
    canvas.restore();
    final outline=Paint()..color=(guide?gold:Color(m.lineColor))..strokeWidth=(guide?2.0:(s.width*.0014).clamp(.5,100).toDouble())..style=PaintingStyle.stroke;
    if(guide||design.grid=='full'||design.grid=='outline')canvas.drawRRect(rr,outline);
    if(layer)canvas.restore();
    canvas.restore();
  }
  double tableAlpha(String animation,double progress)=>
      animation=='fade'||animation=='zoom'?progress:1;
  void applyTableMotion(Canvas canvas,Size video,Rect frame,String animation,double progress){
    if(progress>=1||animation=='none')return;
    final remaining=1-progress;
    switch(animation){
      case 'zoom':
        canvas.translate(frame.center.dx,frame.center.dy);
        canvas.scale(.65+.35*progress);
        canvas.translate(-frame.center.dx,-frame.center.dy);
        break;
      case 'bottom':canvas.translate(0,(video.height-frame.top)*remaining);break;
      case 'top':canvas.translate(0,-frame.bottom*remaining);break;
      case 'right':canvas.translate((video.width-frame.left)*remaining,0);break;
      case 'left':canvas.translate(-frame.right*remaining,0);break;
      case 'wipe':canvas.clipRect(Rect.fromLTRB(frame.right-frame.width*progress,frame.top,frame.right,frame.bottom));break;
    }
  }
  void reveal(Canvas canvas,TrackId id,Rect r){
    final text=m.trackText(id);if(text.isEmpty)return;
    final window=m.window(id),motion=window.motionAt(t,guide:guide);
    if(!motion.visible)return;
    final color=Color(m.trackColor(id)),font=m.trackFont(id),bold=m.trackBold(id);
    final alpha=(255*tableAlpha(window.entryAnimation,motion.entry)*tableAlpha(window.exitAnimation,motion.exit)).round();
    if(alpha<=0)return;
    canvas.save();canvas.clipRect(r);
    applyTextMotion(canvas,r,window.entryAnimation,motion.entry);
    applyTextMotion(canvas,r,window.exitAnimation,motion.exit);
    label(canvas,text,r,color.withAlpha(alpha),font,bold,m.trackShadow(id),alpha:alpha,family:m.trackFontFamily(id),independent:m.textClip(id).fontSize!=null);canvas.restore();
  }
  void applyTextMotion(Canvas canvas,Rect r,String animation,double progress){
    if(progress>=1||animation=='none')return;
    final remaining=1-progress;
    switch(animation){
      case 'zoom':canvas.translate(r.center.dx,r.center.dy);canvas.scale(.65+.35*progress);canvas.translate(-r.center.dx,-r.center.dy);break;
      case 'up':case 'bottom':canvas.translate(0,r.height*remaining);break;
      case 'top':canvas.translate(0,-r.height*remaining);break;
      case 'right':canvas.translate(r.width*remaining,0);break;
      case 'left':canvas.translate(-r.width*remaining,0);break;
      case 'wipe':canvas.clipRect(Rect.fromLTRB(r.right-r.width*progress,r.top,r.right,r.bottom));break;
    }
  }
  void label(Canvas canvas,String text,Rect r,Color color,double font,bool bold,TextShadowStyle shadow,{int alpha=255,String family=defaultPersianFont,bool independent=false}){
    if(text.isEmpty||r.width<=0||r.height<=0)return;
    double size=(r.height*(independent?95:font)/100).clamp(1.0,10000.0).toDouble();
    final tp=TextPainter(textDirection:TextDirection.rtl,textAlign:TextAlign.center,maxLines:2,ellipsis:'…');
    for(var i=0;i<24;i++){
      tp.text=TextSpan(text:text,style:TextStyle(color:color,fontFamily:family,fontVariations:persianWeight(family,bold),fontSize:size,fontWeight:bold?FontWeight.bold:FontWeight.normal,shadows:textShadows(shadow,size,alpha:alpha)));
      tp.layout(maxWidth:r.width*.94);
      if((!tp.didExceedMaxLines&&tp.height<=r.height*.92)||i==23)break;
      size*=.88;
    }
    if(independent){
      size=(size*font/95).clamp(1.0,10000.0).toDouble();
      tp.text=TextSpan(text:text,style:TextStyle(color:color,fontFamily:family,fontVariations:persianWeight(family,bold),fontSize:size,fontWeight:bold?FontWeight.bold:FontWeight.normal,shadows:textShadows(shadow,size,alpha:alpha)));
      tp.layout(maxWidth:r.width*.94);
    }
    canvas.save();canvas.clipRect(r);tp.paint(canvas,Offset(r.left+(r.width-tp.width)/2,r.top+(r.height-tp.height)/2));canvas.restore();tp.dispose();
  }
  @override bool shouldRepaint(covariant OverlayPainter oldDelegate)=>true;
}
