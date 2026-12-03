import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/offline_qa.dart';
import 'package:khatoon_table_studio/table_model.dart';
void main(){
 test('timestamps derived from actual spans, not generated numbers',(){
  final speech=[const SpeechSpan(1,2,'قیمت چنده؟'),const SpeechSpan(3,4,'پنج میلیون'),const SpeechSpan(4,5,'تومان')];
  final pairs=parseQaPairs('{"pairs":[{"q0":0,"q1":0,"a0":1,"a1":2,"cue":2,"header":"قیمت","cell":"۵ میلیون تومان"}]}',speech,10);
  expect(pairs.single.qAt,1);expect(pairs.single.aAt,5);
  final m=buildQaTable(TableDraft(10),pairs,10);
  expect(m.headerTimes.single,1);expect(m.rows.single.single.at,5);
  expect(m.rows.single.single.followsHeader,false);
 });
 test('invalid model indices are rejected',(){
  expect(parseQaPairs('{"pairs":[{"q0":0,"q1":0,"a0":0,"a1":9}]}',[const SpeechSpan(0,1,'test')],10),isEmpty);
 });
 test('whole elliptical question is restored before answer',(){
  final speech=[const SpeechSpan(2.6,2.8,'همو'),const SpeechSpan(2.8,3,'با'),const SpeechSpan(3,3.2,'همو؟'),const SpeechSpan(3.6,4,'بله'),const SpeechSpan(4,4.5,'چندقلوزا')];
  final pairs=parseQaPairs('{"pairs":[{"q0":2,"q1":2,"a0":3,"a1":4,"cue":4,"header":"جفت‌گیری","cell":"چندقلوزا"}]}',speech,8);
  expect(pairs.single.question,'همو با همو؟');
  expect(pairs.single.qStart,2.6);expect(pairs.single.qEnd,3.2);
  expect(pairs.single.aStart,3.6);
 });
 test('phrases preserve word indices and pause boundaries',(){
  final speech=[const SpeechSpan(2.6,2.8,'همو'),const SpeechSpan(2.8,3,'با'),const SpeechSpan(3,3.2,'همو'),const SpeechSpan(3.7,4,'بله')];
  final p=speechPhrases(speech);
  expect(p.first.text,'همو با همو');expect(p.first.first,0);expect(p.first.last,2);expect(p.first.boundary,'pause');
  expect(p.last.first,3);
 });
 test('polite call and response remains reviewable but not suggested',(){
  final speech=[const SpeechSpan(0,.5,'خانم حسن پور؟'),const SpeechSpan(.7,1,'جانم')];
  final p=parseQaPairs('{"pairs":[{"q0":0,"q1":0,"a0":1,"a1":1}]}',speech,5);
  expect(p.single.suggested,false);
  expect(markedQuestionFallback(speech,5).single.suggested,false);
 });
 test('short paused question without question mark is restored',(){
  final s=[const SpeechSpan(2.6,2.8,'همو'),const SpeechSpan(2.8,3,'با'),const SpeechSpan(3,3.2,'همو'),const SpeechSpan(3.7,4,'بله')];
  final p=parseQaPairs('{"pairs":[{"q0":2,"q1":2,"a0":3,"a1":3,"header":"همو","cell":"بله"}]}',s,8).single;
  expect(p.question,'همو با همو');expect(p.header,'همو با همو');expect(p.qStart,2.6);expect(p.qEnd,3.2);
 });
}
