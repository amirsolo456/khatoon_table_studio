import 'dart:convert';
import 'dart:math' as math;
import 'table_model.dart';

class SpeechSpan {
  final double start,end;
  final String text;
  const SpeechSpan(this.start,this.end,this.text);
}
class QaPair {
  String question,answer,header,cell;
  double qStart,qEnd,aStart,aEnd,qAt,aAt;
  QaPair(this.question,this.answer,this.header,this.cell,this.qStart,this.qEnd,this.aStart,this.aEnd,this.qAt,this.aAt);
  bool valid(double duration)=>
    [qStart,qEnd,aStart,aEnd,qAt,aAt].every((v)=>v.isFinite&&v>=0&&v<=duration)&&
    qStart<=qEnd&&qEnd<=aStart&&aStart<=aEnd&&qAt>=qStart&&qAt<=qEnd&&aAt>=aStart&&aAt<=aEnd&&
    qAt<duration&&aAt<duration&&header.trim().isNotEmpty&&cell.trim().isNotEmpty;
}
class QaAnalysis {
  final List<SpeechSpan> speech;
  final List<QaPair> pairs;
  final String? warning;
  const QaAnalysis(this.speech,this.pairs,{this.warning});
}
String joinSpeech(List<SpeechSpan> s,int a,int b)=>s.sublist(a,b+1).map((v)=>v.text.trim()).join(' ');
List<QaPair> parseQaPairs(String raw,List<SpeechSpan> speech,double duration){
  final text=raw.replaceAll(RegExp(r'<think>[\s\S]*?</think>'),'');
  final from=text.indexOf('{'),to=text.lastIndexOf('}');
  if(from<0||to<=from)throw const FormatException('پاسخ مدل ناقص است');
  final json=jsonDecode(text.substring(from,to+1));
  if(json is! Map||json['pairs'] is! List)throw const FormatException('ساختار سؤال و جواب نامعتبر است');
  final result=<QaPair>[];
  for(final row in json['pairs'] as List){
    if(row is! Map)continue;
    int? ix(String key){final v=row[key];return v is int&&v>=0&&v<speech.length?v:null;}
    final q0=ix('q0'),q1=ix('q1'),a0=ix('a0'),a1=ix('a1'),cue=ix('cue');
    if(q0==null||q1==null||a0==null||a1==null||q0>q1||q1>=a0||a0>a1)continue;
    final q=joinSpeech(speech,q0,q1),a=joinSpeech(speech,a0,a1);
    final answerStart=speech[a0].start,ae=speech[a1].end;
    final at=math.min(speech[cue!=null&&cue>=a0&&cue<=a1?cue:a1].end,math.max(0.0,duration-.001));
    final h=row['header']?.toString().trim()??'',c=row['cell']?.toString().trim()??'';
    final p=QaPair(q,a,h.isEmpty?q:h,c.isEmpty?a:c,speech[q0].start,math.min(speech[q1].end,answerStart),answerStart,ae,speech[q0].start,math.max(answerStart,at));
    if(p.valid(duration))result.add(p);
  }
  result.sort((a,b)=>a.qStart.compareTo(b.qStart));
  final unique=<QaPair>[];
  for(final p in result){if(unique.isEmpty||p.qStart>=unique.last.aEnd)unique.add(p);}
  return unique;
}
TableDraft buildQaTable(TableDraft old,List<QaPair> pairs,double duration){
  if(pairs.isEmpty||pairs.length>5||pairs.any((p)=>!p.valid(duration)))throw ArgumentError('حداکثر پنج جفت معتبر لازم است');
  final ordered=[...pairs]..sort((a,b)=>a.qAt.compareTo(b.qAt));
  final json=old.toJson();
  json['title']='';json['reason']='تحلیل آفلاین گفتار';json['needed']=true;
  json['start']=ordered.first.qAt;json['end']=duration;
  json['headers']=ordered.map((p)=>p.header.trim()).toList();
  json['headerTimes']=ordered.map((p)=>p.qAt).toList();
  json.remove('headerClips');
  json['rows']=[ordered.map((p)=>{'text':p.cell.trim(),'at':p.aAt,'followsHeader':false}).toList()];
  return TableDraft.fromJson(json,duration);
}
