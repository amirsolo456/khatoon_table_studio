import 'dart:math' as math;
import 'offline_qa.dart';
import 'spatial_caption.dart';

/// Explicitly approximate timing for recovered text with no valid ASR times.
List<SpeechSpan> approximateSpeech(String text,double offset,double duration){
 final start=offset.clamp(0.0,duration).toDouble();
 final words=text.trim().split(RegExp(r'\s+')).where((s)=>s.isNotEmpty).toList();
 if(words.isEmpty||duration<=start)return [];
 final count=math.min(300,(words.length/6).ceil());
 final out=<SpeechSpan>[];
 for(var i=0;i<count;i++){
  final a=(i*words.length/count).floor(),b=((i+1)*words.length/count).floor();
  out.add(SpeechSpan(start+(duration-start)*a/words.length,start+(duration-start)*b/words.length,words.sublist(a,b).join(' ')));
 }
 return out;
}
List<SpatialCue> parseCaptionSrt(String raw,double duration){
 final lines=raw.replaceAll('\uFEFF','').replaceAll('\r\n','\n').replaceAll('\r','\n').trim().split('\n');
 final pattern=RegExp(r'^\s*(\d+):([0-5]\d):([0-5]\d)[,.](\d{3})\s*-->\s*(\d+):([0-5]\d):([0-5]\d)[,.](\d{3})(?:\s+.*)?$');
 double readTime(RegExpMatch m,int i)=>int.parse(m[i]!)*3600.0+int.parse(m[i+1]!)*60+int.parse(m[i+2]!)+int.parse(m[i+3]!)/1000;
 final out=<SpatialCue>[];var i=0;
 while(i<lines.length){
  if(lines[i].trim().isEmpty){i++;continue;}
  if(RegExp(r'^\d+$').hasMatch(lines[i].trim()))i++;
  if(i>=lines.length)throw const FormatException('زمان زیرنویس ناقص است.');
  final m=pattern.firstMatch(lines[i++]);if(m==null)throw const FormatException('فرمت زمان SRT معتبر نیست.');
  final text=<String>[];
  while(i<lines.length&&lines[i].trim().isNotEmpty){
   if(pattern.hasMatch(lines[i])||(RegExp(r'^\d+$').hasMatch(lines[i].trim())&&i+1<lines.length&&pattern.hasMatch(lines[i+1])))break;
   text.add(lines[i++]);
  }
  final a=readTime(m,1),b=readTime(m,5),cue=SpatialCue(text.join('\n').trim(),a,b);
  if(!cue.valid(duration))throw const FormatException('متن یا زمان خارج از مدت فیلم است.');
  if(out.isNotEmpty&&a<out.last.end)throw const FormatException('زمان زیرنویس‌ها هم‌پوشانی دارد.');
  out.add(cue);if(out.length>300)throw const FormatException('حداکثر ۳۰۰ زیرنویس در هر فیلم.');
 }
 if(out.isEmpty)throw const FormatException('زیرنویسی پیدا نشد.');
 return out;
}
void installCaptions(SpatialTrack track,List<SpatialCue> cues,double duration){
 final first=track.cues.isEmpty&&track.regions.every((r)=>r.placement==null&&r.style==null);
 track.cues..clear()..addAll(cues);track.enabled=true;
 if(first){track.style='clean';track.opacity=1;track.placement=SurfacePlacement.manual();}
 track.ensureRegions(duration);
}
