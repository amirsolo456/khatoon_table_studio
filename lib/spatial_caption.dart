import 'dart:math' as math;
import 'dart:typed_data';
import 'offline_qa.dart';

const spatialStyles={'clean':'نوشته سینمایی','spray':'اسپری روی سطح','paint':'رنگ روی دیوار','chalk':'گچ روی سطح','shadow':'برجسته با سایه'};
const surfaceLabels={'table':'سطح میز / پیشخوان','wall':'دیوار / ساختمان','ground':'زمین / کف','sky':'آسمان','manual':'دستی'};
double _num(dynamic x,double fallback)=>x is num&&x.isFinite?x.toDouble():fallback;
double _clamp(double x,double a,double b)=>x.clamp(a,b).toDouble();

/// Normalized TL, TR, BR, BL corners. Projective geometry is 2D and does
/// not claim camera calibration or 3D tracking.
class SurfacePlacement{
  final String type;
  final List<double> quad;
  final double score;
  final bool edgeFit;
  SurfacePlacement(this.type,List<double> quad,{this.score=0,this.edgeFit=false}):quad=List.unmodifiable(quad);
  factory SurfacePlacement.manual({double x=.14,double y=.72,double w=.72,double h=.11})=>SurfacePlacement('manual',[x,y,x+w,y,x+w,y+h,x,y+h]);
  factory SurfacePlacement.fromJson(Map j){
    final raw=j['quad'];
    final q=raw is List&&raw.length==8?raw.map((v)=>_clamp(_num(v,0),0,1)).toList():<double>[];
    if(!validQuad(q))return SurfacePlacement.manual();
    return SurfacePlacement(surfaceLabels.containsKey(j['type'])?j['type'] as String:'manual',q,score:_clamp(_num(j['score'],0),0,1),edgeFit:j['edgeFit']==true);
  }
  static bool validQuad(List<double> q){
    if(q.length!=8||q.any((v)=>!v.isFinite||v<0||v>1))return false;
    for(var i=0;i<4;i++){
      final a=i*2,b=((i+1)%4)*2,c=((i+2)%4)*2;
      if((q[b]-q[a])*(q[c+1]-q[b+1])-(q[b+1]-q[a+1])*(q[c]-q[b])<=.00001)return false;
    }
    return true;
  }
  Map<String,dynamic> toJson()=>{'type':type,'quad':quad,'score':score,'edgeFit':edgeFit};
  SurfacePlacement moveCorner(int index,double x,double y){
    if(index<0||index>3)return this;
    final q=[...quad];q[index*2]=_clamp(x,.005,.995);q[index*2+1]=_clamp(y,.005,.995);
    return validQuad(q)?SurfacePlacement('manual',q):this;
  }
  SurfacePlacement similarity({required double frameWidth,required double frameHeight,
    required double fromX,required double fromY,required double toX,required double toY,double scale=1,double radians=0}){
    if(![frameWidth,frameHeight,fromX,fromY,toX,toY,scale,radians].every((v)=>v.isFinite)||frameWidth<=0||frameHeight<=0||scale<=0)return this;
    final c=math.cos(radians),s=math.sin(radians),xs=<double>[],ys=<double>[];
    for(var i=0;i<4;i++){
      final dx=quad[i*2]*frameWidth-fromX,dy=quad[i*2+1]*frameHeight-fromY;
      xs.add(c*dx-s*dy);ys.add(s*dx+c*dy);
    }
    final spanX=xs.reduce(math.max)-xs.reduce(math.min),spanY=ys.reduce(math.max)-ys.reduce(math.min);
    if(spanX<=0||spanY<=0)return this;
    final k=math.min(scale.clamp(.12,12.0).toDouble(),math.min(frameWidth*.99/spanX,frameHeight*.99/spanY));
    final minX=xs.reduce(math.min)*k+toX,maxX=xs.reduce(math.max)*k+toX;
    final minY=ys.reduce(math.min)*k+toY,maxY=ys.reduce(math.max)*k+toY;
    final shiftX=math.max(frameWidth*.005-minX,math.min(0.0,frameWidth*.995-maxX));
    final shiftY=math.max(frameHeight*.005-minY,math.min(0.0,frameHeight*.995-maxY));
    final q=<double>[];
    for(var i=0;i<4;i++){q.add((xs[i]*k+toX+shiftX)/frameWidth);q.add((ys[i]*k+toY+shiftY)/frameHeight);}
    return validQuad(q)?SurfacePlacement('manual',q):this;
  }
  double get x=>[quad[0],quad[2],quad[4],quad[6]].reduce(math.min);
  double get y=>[quad[1],quad[3],quad[5],quad[7]].reduce(math.min);
  double get width=>[quad[0],quad[2],quad[4],quad[6]].reduce(math.max)-x;
  double get height=>[quad[1],quad[3],quad[5],quad[7]].reduce(math.max)-y;
  SurfacePlacement moveResize(double x,double y,double w,double h){
    w=_clamp(w,.08,1);h=_clamp(h,.03,1);x=_clamp(x,0,1-w);y=_clamp(y,0,1-h);
    final oldX=this.x,oldY=this.y,ow=width,oh=height;
    return SurfacePlacement('manual',List.generate(8,(i)=>i.isEven?x+(quad[i]-oldX)*w/ow:y+(quad[i]-oldY)*h/oh));
  }
  SurfacePlacement withSkew(double v,double taper){
    final a=x,b=y,w=width,h=height,s=_clamp(v,-.4,.4)*h,t=_clamp(taper,-.35,.35)*w;
    final top=b+math.max(0,-s),bottom=b+h-math.max(0,s);
    final q=<double>[a+math.max(t,0.0),top,a+w-math.max(t,0.0),top+s,a+w+math.min(t,0.0),bottom+s,a-math.min(t,0.0),bottom];
    return validQuad(q)?SurfacePlacement('manual',q):this;
  }
  /// Matrix maps a source rectangle to this quadrilateral, column major.
  Float64List? transform(double width,double height,double sw,double sh){
    final q=List.generate(8,(i)=>quad[i]*(i.isEven?width:height));
    final x0=q[0],y0=q[1],x1=q[2],y1=q[3],x2=q[4],y2=q[5],x3=q[6],y3=q[7];
    final dx1=x1-x2,dx2=x3-x2,dx3=x0-x1+x2-x3,dy1=y1-y2,dy2=y3-y2,dy3=y0-y1+y2-y3;
    final den=dx1*dy2-dx2*dy1;
    if(den.abs()<1e-8||sw<=0||sh<=0)return null;
    final g=(dx3*dy2-dx2*dy3)/den,h=(dx1*dy3-dx3*dy1)/den;
    final a=x1-x0+g*x1,b=x3-x0+h*x3,d=y1-y0+g*y1,e=y3-y0+h*y3;
    if(1+g<=.001||1+h<=.001||1+g+h<=.001)return null;
    return Float64List.fromList([a/sw,d/sw,0,g/sw,b/sh,e/sh,0,h/sh,0,0,1,0,x0,y0,0,1]);
  }
}
class SpatialCue{
  String text;
  double start,end;
  SurfacePlacement? placement;
  SpatialCue(this.text,this.start,this.end,{this.placement});
  factory SpatialCue.fromJson(Map j)=>SpatialCue(j['text']?.toString()??'',_num(j['start'],0),_num(j['end'],0),placement:j['placement'] is Map?SurfacePlacement.fromJson(j['placement'] as Map):null);
  Map<String,dynamic> toJson()=>{'text':text,'start':start,'end':end,'placement':placement?.toJson()};
  bool valid(double duration)=>text.trim().isNotEmpty&&start.isFinite&&end.isFinite&&start>=0&&end>start&&end<=duration;
}
/// A continuous time interval for the visual treatment, independent of words.
class SpatialRegion{
  double start,end;
  SurfacePlacement? placement;
  String? style,font;
  int? color;
  double? opacity;
  SpatialRegion(this.start,this.end,{this.placement,this.style,this.font,this.color,this.opacity});
  factory SpatialRegion.fromJson(Map j)=>SpatialRegion(_num(j['start'],0),_num(j['end'],0),
    placement:j['placement'] is Map?SurfacePlacement.fromJson(j['placement'] as Map):null,
    style:spatialStyles.containsKey(j['style'])?j['style'] as String:null,
    font:j['font'] is String?j['font'] as String:null,
    color:j['color'] is int?0xff000000|((j['color'] as int)&0xffffff):null,
    opacity:j['opacity'] is num?_clamp(_num(j['opacity'],1),0,1):null);
  Map<String,dynamic> toJson()=>{'start':start,'end':end,'placement':placement?.toJson(),'style':style,'font':font,'color':color,'opacity':opacity};
  SpatialRegion slice(double a,double b)=>SpatialRegion(a,b,placement:placement,style:style,font:font,color:color,opacity:opacity);
}
class SpatialTrack{
  final List<SpatialRegion> regions=[];
  SpatialRegion? regionAt(double time){for(final r in regions){if(time>=r.start&&time<r.end)return r;}return null;}
  SurfacePlacement placementAt(SpatialCue? cue,double time)=>regionAt(time)?.placement??cue?.placement??placement;
  void ensureRegions(double duration){if(regions.isEmpty&&duration>0)regions.add(SpatialRegion(0,duration));}
  bool splitRegion(double time,double duration){
    ensureRegions(duration);
    final r=regionAt(time);
    if(!time.isFinite||r==null||time-r.start<.05||r.end-time<.05||regions.length>=300)return false;
    final i=regions.indexOf(r);
    regions.replaceRange(i,i+1,[r.slice(r.start,time),r.slice(time,r.end)]);
    return true;
  }
  bool joinNext(int i){
    if(i<0||i+1>=regions.length)return false;
    final a=regions[i],b=regions[i+1];a.end=b.end;regions.removeAt(i+1);return true;
  }
  bool moveBoundary(int i,double time){
    if(i<0||i+1>=regions.length||!time.isFinite)return false;
    final a=regions[i],b=regions[i+1];
    if(time-a.start<.05||b.end-time<.05)return false;
    a.end=time;b.start=time;return true;
  }
  final List<SpatialCue> cues;
  final List<SpeechSpan> speechSource=[];
  double speechPause=1.0;
  bool speechApproximate=false;
  String speechVocabulary='';
  String speechFingerprint='';
  String get cueFingerprint=>cues.map((c)=>'${c.start}|${c.end}|${c.text}|${c.placement?.toJson()}').join('\u0001');
  bool get canRegroup=>speechSource.isNotEmpty&&speechFingerprint==cueFingerprint;
  SurfacePlacement placement;
  String style,font;
  int color;
  double opacity;
  bool enabled;
  SpatialTrack({List<SpatialCue>? cues,SurfacePlacement? placement,this.style='spray',this.font='vazirmatn',this.color=0xfff5f5f5,this.opacity=.88,this.enabled=true}):cues=cues??[],placement=placement??SurfacePlacement.manual();
  factory SpatialTrack.fromJson(dynamic value,double duration){
    if(value is! Map)return SpatialTrack();
    final list=value['cues'] is List?(value['cues'] as List).whereType<Map>().take(300).map(SpatialCue.fromJson).where((c)=>c.valid(duration)).toList():<SpatialCue>[];
    list.sort((a,b)=>a.start.compareTo(b.start));
    final track=SpatialTrack(cues:list,placement:value['placement'] is Map?SurfacePlacement.fromJson(value['placement'] as Map):null,
      style:spatialStyles.containsKey(value['style'])?value['style'] as String:'spray',font:value['font']?.toString()??'vazirmatn',
      color:0xff000000|(_num(value['color'],0xfff5f5f5).toInt()&0xffffff),opacity:_clamp(_num(value['opacity'],.88),0,1),enabled:value['enabled']!=false);
    if(value['speechSource'] is List){
      for(final item in (value['speechSource'] as List).whereType<Map>().take(10000)){
        final a=_num(item['start'],-1),b=_num(item['end'],-1),text=item['text']?.toString()??'';
        if(a>=0&&b>a&&b<=duration&&text.trim().isNotEmpty)track.speechSource.add(SpeechSpan(a,b,text));
      }
      track.speechPause=_clamp(_num(value['speechPause'],1),.2,3);
      track.speechApproximate=value['speechApproximate']==true;
      track.speechVocabulary=value['speechVocabulary']?.toString()??'';
      track.speechFingerprint=value['speechFingerprint']?.toString()??'';
    }
    if(value['regions'] is List){
      final input=(value['regions'] as List).whereType<Map>().take(300).map(SpatialRegion.fromJson).toList()..sort((a,b)=>a.start.compareTo(b.start));
      double cursor=0;
      for(final r in input){if(!r.start.isFinite||!r.end.isFinite||r.start<cursor-.000001||r.end<=r.start||r.end>duration)continue;
        if(r.start>cursor)track.regions.add(SpatialRegion(cursor,r.start));
        track.regions.add(r.slice(math.max(cursor,r.start),r.end));cursor=r.end;}
      if(track.regions.isNotEmpty&&cursor<duration)track.regions.add(SpatialRegion(cursor,duration));
    }
    return track;
  }
  Map<String,dynamic> toJson()=>{'speechSource':speechSource.map((s)=>{'start':s.start,'end':s.end,'text':s.text}).toList(),'speechPause':speechPause,'speechApproximate':speechApproximate,'speechVocabulary':speechVocabulary,'speechFingerprint':speechFingerprint,'regions':regions.map((r)=>r.toJson()).toList(),'cues':cues.map((c)=>c.toJson()).toList(),'placement':placement.toJson(),'style':style,'font':font,'color':color,'opacity':opacity,'enabled':enabled};
  SpatialCue? at(double t){if(!enabled)return null;for(final c in cues){if(t>=c.start&&t<c.end)return c;}return null;}
  SpatialTrack copy(double duration)=>SpatialTrack.fromJson(toJson(),duration);
}
/// Group time-aligned speech into readable short captions, not Q&A.
List<SpatialCue> captionsFromSpeech(List<SpeechSpan> spans,double duration,{double pauseSeconds=.32,int maxCharacters=42,double maxSeconds=3}){
  final out=<SpatialCue>[];
  final clean=spans.where((v)=>v.start.isFinite&&v.end.isFinite&&v.end>v.start&&v.text.trim().isNotEmpty&&v.start<duration&&v.end>0).toList()..sort((a,b)=>a.start.compareTo(b.start));
  if(clean.isEmpty)return out;
  int first=0;
  void emit(int last){
    final start=_clamp(clean[first].start,0,duration);
    final limit=last+1<clean.length?_clamp(clean[last+1].start,start,duration):duration;
    final end=math.min(limit,_clamp(clean[last].end,start,duration));
    final cue=SpatialCue(joinSpeech(clean,first,last),start,end);
    if(cue.valid(duration))out.add(cue);
  }
  for(var i=1;i<clean.length;i++){
    final previous=clean[i-1],next=clean[i];
    final gap=next.start-previous.end;
    final sentence=RegExp(r'[؟?!.…]\s*$').hasMatch(previous.text);
    final length=joinSpeech(clean,first,i).length;
    if(next.start>clean[first].start&&(gap+1e-6>=pauseSeconds||sentence||length>maxCharacters||next.end-clean[first].start>maxSeconds)){
      emit(i-1);first=i;
    }
  }
  emit(clean.length-1);
  return out.take(300).toList();
}
