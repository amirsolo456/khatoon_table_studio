import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/spatial_caption.dart';
import 'package:khatoon_table_studio/offline_qa.dart';
import 'package:khatoon_table_studio/table_model.dart';

void main(){
 test('pause slider regroups timed words without changing text',(){
  const words=[SpeechSpan(0,.2,'ترکیب'),SpeechSpan(.2,.4,'همو'),SpeechSpan(.9,1.1,'با'),SpeechSpan(1.1,1.3,'هترو')];
  final short=captionsFromSpeech(words,5,pauseSeconds:.3,maxCharacters:90,maxSeconds:7);
  final long=captionsFromSpeech(words,5,pauseSeconds:1,maxCharacters:90,maxSeconds:7);
  expect(short.length,2);expect(long.length,1);
  expect(short.first.end,.4);expect(short.last.start,.9);
  expect(short.map((c)=>c.text).join(' '),long.single.text);
  final track=SpatialTrack(cues:short)..speechPause=.3;
  track.speechSource.addAll(words);track.speechFingerprint=track.cueFingerprint;
  final copy=track.copy(5);expect(copy.canRegroup,true);
  copy.cues.first.text='ویرایش دستی';expect(copy.canRegroup,false);
 });

 test('perspective transform maps all four corners',(){
  final p=SurfacePlacement('ground',[.2,.3,.8,.4,.9,.7,.1,.7]);
  expect(SurfacePlacement.validQuad(p.quad),true);
  final m=p.transform(1000,500,100,50)!;
  final corners=[[0.0,0.0],[100.0,0.0],[100.0,50.0],[0.0,50.0]];
  for(var i=0;i<4;i++){
   final x=corners[i][0],y=corners[i][1],z=m[3]*x+m[7]*y+m[15];
   expect((m[0]*x+m[4]*y+m[12])/z,closeTo(p.quad[i*2]*1000,.001));
   expect((m[1]*x+m[5]*y+m[13])/z,closeTo(p.quad[i*2+1]*500,.001));
  }
 });
 test('spatial subtitles round trip with table hidden',(){
  final m=TableDraft(10)..tableVisible=false;
  m.spatial.cues.add(SpatialCue('همو با همو؟',2.6,3.2,placement:SurfacePlacement.manual()));
  final n=TableDraft.fromJson(m.toJson(),10);
  expect(n.tableVisible,false);expect(n.spatial.at(2.7)?.text,'همو با همو؟');expect(n.spatial.at(3.2),isNull);
  expect(n.spatial.cues.single.placement!.quad,m.spatial.cues.single.placement!.quad);
  expect(TableDraft.fromJson({},10).tableVisible,true);
 });
 test('speech is grouped at full phrases',(){
  final result=captionsFromSpeech([const SpeechSpan(2.6,2.8,'همو'),const SpeechSpan(2.8,3,'با'),const SpeechSpan(3,3.2,'همو؟'),const SpeechSpan(3.8,4.1,'بله')],8);
  expect(result.first.text,'همو با همو؟');expect(result.first.start,2.6);expect(result.first.end,lessThanOrEqualTo(3.8));
 });
}
