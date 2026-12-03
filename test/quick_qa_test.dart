import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/offline_qa.dart';

void main(){
 test('elliptical question kept complete and reviewable',(){
  final s=[const SpeechSpan(2.6,2.8,'همو'),const SpeechSpan(2.8,3,'با'),const SpeechSpan(3,3.2,'همو'),const SpeechSpan(3.7,4,'بله'),const SpeechSpan(4,4.5,'مناسب است')];
  final p=quickQuestionCandidates(s,8).single;
  expect(p.question,'همو با همو');expect(p.qStart,2.6);expect(p.qEnd,3.2);
  expect(p.suggested,false);
 });
 test('explicit Persian question and reply',(){
  final s=[const SpeechSpan(1,1.2,'قیمت'),const SpeechSpan(1.2,1.6,'چنده'),const SpeechSpan(2,2.5,'دو میلیون')];
  final p=quickQuestionCandidates(s,8).single;
  expect(p.question,'قیمت چنده');expect(p.answer,'دو میلیون');expect(p.suggested,true);
 });
 test('polite response not selected',(){
  final s=[const SpeechSpan(0,.5,'خانم حسن پور؟'),const SpeechSpan(.8,1.2,'جانم')];
  expect(quickQuestionCandidates(s,5).single.suggested,false);
 });
 test('statement without question evidence not fabricated',(){
  final s=[const SpeechSpan(0,1,'این سرنگ پنج سی سی است'),const SpeechSpan(1.5,2,'ساخت ترکیه')];
  expect(quickQuestionCandidates(s,5),isEmpty);
 });
}
