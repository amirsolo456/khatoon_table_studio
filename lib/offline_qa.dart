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
  final bool suggested;
  QaPair(this.question,this.answer,this.header,this.cell,this.qStart,this.qEnd,this.aStart,this.aEnd,this.qAt,this.aAt,{this.suggested=true});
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
String joinSpeech(List<SpeechSpan> s,int a,int b)=>s.sublist(a,b+1).map((v)=>v.text.trim()).join(' ').replaceAllMapped(RegExp(r'\s+([؟?!،؛.])'),(m)=>m[1]!);

/// A phrase retains original ASR indices. Pauses/punctuation are evidence of
/// utterance boundaries, not proof of a question or a change of speaker.
class SpeechPhrase {
  final int first,last;
  final String text,boundary;
  final double start,end,pauseAfter;
  const SpeechPhrase(this.first,this.last,this.text,this.boundary,this.start,this.end,this.pauseAfter);
  bool get markedQuestion=>RegExp(r'[؟?]\s*$').hasMatch(text);
}
List<SpeechPhrase> speechPhrases(List<SpeechSpan> speech,{double pauseThreshold=.32}){
  if(speech.isEmpty)return [];
  final result=<SpeechPhrase>[];
  var first=0;
  for(var i=0;i<speech.length;i++){
    final s=speech[i],last=i==speech.length-1;
    final gap=last?0.0:math.max(0.0,speech[i+1].start-s.end);
    final punctuation=RegExp(r'[؟?!.…]\s*$').hasMatch(s.text);
    if(last||punctuation||gap>=pauseThreshold){
      result.add(SpeechPhrase(first,i,joinSpeech(speech,first,i),punctuation?'punctuation':last?'end':'pause',speech[first].start,s.end,gap));
      first=i+1;
    }
  }
  return result;
}
String qaModelInput(List<SpeechSpan> speech){
  return jsonEncode(speechPhrases(speech).map((p)=>[
    p.first,p.last,p.boundary,(p.pauseAfter*1000).round(),
    for(var i=p.first;i<=p.last;i++)[i,speech[i].text]
  ]).toList());
}
String _plainFa(String text)=>text.replaceAll('ي','ی').replaceAll('ك','ک').replaceAll(RegExp(r'[\u064b-\u065f\u200c؟?!.،؛]'),' ').replaceAll(RegExp(r'\s+'),' ').trim();
bool usefulForTable(String question,String answer){
  final q=_plainFa(question),a=_plainFa(answer);
  if(q.isEmpty||a.isEmpty)return false;
  const social={'جانم','جان','بفرمایید','بفرما','بله بفرمایید','سلام','سلام علیکم','علیکم سلام','خواهش می کنم','ممنون','مرسی'};
  if(social.contains(a))return false;
  if(RegExp(r'^(سلام|حال شما چطوره|خوب هستید|خوبی|خوبین|خوبید|خسته نباشید)$').hasMatch(q))return false;
  return true;
}
List<QaPair> parseQaPairs(String raw,List<SpeechSpan> speech,double duration){
  final text=raw.replaceAll(RegExp(r'<think>[\s\S]*?</think>'),'');
  final from=text.indexOf('{'),to=text.lastIndexOf('}');
  if(from<0||to<=from)throw const FormatException('پاسخ مدل ناقص است');
  final json=jsonDecode(text.substring(from,to+1));
  if(json is! Map||json['pairs'] is! List)throw const FormatException('ساختار سؤال و جواب نامعتبر است');
  final result=<QaPair>[];
  final phrases=speechPhrases(speech);
  for(final row in json['pairs'] as List){
    if(row is! Map)continue;
    int? ix(String key){final v=row[key];return v is int&&v>=0&&v<speech.length?v:null;}
    final iq0=ix('q0'),iq1=ix('q1'),ia0=ix('a0'),a1=ix('a1'),cue=ix('cue');
    if(iq0==null||iq1==null||ia0==null||a1==null||iq0>iq1||iq1>=ia0||ia0>a1)continue;
    int q0=iq0,q1=iq1,a0=ia0;
    // Complete explicitly marked questions, and short utterances that end
    // before the model's chosen answer and have a measurable following pause.
    for(final p in phrases){
      final shortPaused=p.boundary=='pause'&&p.last-p.first<=5&&p.end-p.start<=3.5&&a0>p.last;
      if((p.markedQuestion||shortPaused)&&q0>=p.first&&q1<=p.last&&p.last<a1){
        q0=p.first;q1=p.last;a0=math.max(a0,p.last+1);break;
      }
    }
    if(q1>=a0||a0>a1)continue;
    final q=joinSpeech(speech,q0,q1),a=joinSpeech(speech,a0,a1);
    final answerStart=speech[a0].start,ae=speech[a1].end;
    final at=math.min(speech[cue!=null&&cue>=a0&&cue<=a1?cue:a1].end,math.max(0.0,duration-.001));
    final h=row['header']?.toString().trim()??'',c=row['cell']?.toString().trim()??'';
    // If we repaired a truncated question, don't retain its old incomplete
    // display label. The user may shorten the complete question in review.
    final repaired=q0!=iq0||q1!=iq1;
    final pair=QaPair(q,a,repaired||h.isEmpty?q:h,a0!=ia0||c.isEmpty?a:c,speech[q0].start,math.min(speech[q1].end,answerStart),answerStart,ae,speech[q0].start,math.max(answerStart,at),suggested:row['useful']!=false&&usefulForTable(q,a));
    if(pair.valid(duration))result.add(pair);
  }
  result.sort((a,b)=>a.qStart.compareTo(b.qStart));
  final unique=<QaPair>[];
  for(final p in result){if(unique.isEmpty||p.qStart>=unique.last.aEnd)unique.add(p);}
  return unique;
}
/// Conservative fallback: explicitly marked questions followed by speech.
/// Candidates require manual review and are never pre-selected.
List<QaPair> markedQuestionFallback(List<SpeechSpan> speech,double duration){
  final phrases=speechPhrases(speech),out=<QaPair>[];
  for(var i=0;i<phrases.length-1;i++){
    final p=phrases[i];
    if(!p.markedQuestion||phrases[i+1].markedQuestion)continue;
    final first=p.last+1;
    var last=phrases[i+1].last;
    for(var j=i+2;j<phrases.length;j++){
      if(phrases[j].markedQuestion||phrases[j].start-speech[last].end>2.0||phrases[j].end-p.end>25)break;
      last=phrases[j].last;
    }
    final a=joinSpeech(speech,first,last),aStart=speech[first].start,aEnd=speech[last].end;
    final pair=QaPair(p.text,a,p.text,a,p.start,math.min(p.end,aStart),aStart,aEnd,p.start,math.max(aStart,math.min(aEnd,duration-.001)),suggested:false);
    if(pair.valid(duration))out.add(pair);
  }
  return out;
}
/// Fast, local Persian question candidates without a language model.
/// Explicit question marks/wording are stronger evidence than a short phrase
/// followed by an affirmative reply. All candidates remain editable.
List<QaPair> quickQuestionCandidates(List<SpeechSpan> speech,double duration){
  final phrases=speechPhrases(speech,pauseThreshold:.24),out=<QaPair>[];
  bool explicit(SpeechPhrase p){
    final text=_plainFa(p.text);
    return p.markedQuestion||RegExp(r'(^|\s)(چرا|چطور|چجوری|چگونه|چقدر|چند|چنده|چندتا|چند تایی|کدام|کدوم|کجا|کی|آیا|چی|چیه|چیست|چه زمانی|میشه|می شود)(\s|$)').hasMatch(text);
  }
  bool reply(SpeechPhrase p)=>RegExp(r'^(بله|آره|اره|نه|خیر|جانم|بفرمایید|درسته|دقیقا|دقیقاً|حتما|حتماً)(\s|$)').hasMatch(_plainFa(p.text));
  bool possible(int i){
    if(i+1>=phrases.length)return false;
    final p=phrases[i];
    if(explicit(p))return true;
    // Elliptical questions, e.g. "همو با همو" followed by "بله".
    return p.last-p.first<=5&&p.end-p.start<=3.5&&p.pauseAfter>=.20&&reply(phrases[i+1]);
  }
  for(var i=0;i<phrases.length-1;i++){
    if(!possible(i)||possible(i+1))continue;
    final p=phrases[i],first=phrases[i+1].first;
    var last=phrases[i+1].last;
    for(var j=i+2;j<phrases.length;j++){
      if(possible(j)||explicit(phrases[j])||phrases[j].start-speech[last].end>2||phrases[j].end-p.end>25)break;
      last=phrases[j].last;
    }
    final answer=joinSpeech(speech,first,last),aStart=speech[first].start,aEnd=speech[last].end;
    final social=const {'جانم','جان','بفرمایید','بفرما','سلام'}.contains(_plainFa(phrases[i+1].text));
    final h=p.text,cell=answer;
    final pair=QaPair(p.text,answer,h,cell,p.start,math.min(p.end,aStart),aStart,aEnd,p.start,math.max(aStart,math.min(aEnd,duration-.001)),suggested:explicit(p)&&!social&&usefulForTable(p.text,answer));
    if(pair.valid(duration)&&(out.isEmpty||pair.qStart>=out.last.aEnd))out.add(pair);
  }
  return out;
}
/// Preserve additional explicitly marked questions missed by the language
/// model without overriding or overlapping already recognized pairs.
List<QaPair> completeReview(List<QaPair> model,List<SpeechSpan> speech,double duration){
  final result=[...model];
  for(final p in markedQuestionFallback(speech,duration)){
    if(!result.any((v)=>p.qStart<v.aEnd&&p.aEnd>v.qStart))result.add(p);
  }
  result.sort((a,b)=>a.qStart.compareTo(b.qStart));
  return result;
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
