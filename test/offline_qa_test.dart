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
}
