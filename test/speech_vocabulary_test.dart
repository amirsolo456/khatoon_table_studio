import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/offline_ai.dart';
import 'package:khatoon_table_studio/offline_qa.dart';
void main(){
 test('genetic vocabulary correction preserves ordinary همه',(){
  const words=[SpeechSpan(0,.2,'ترکیب'),SpeechSpan(.2,.4,'همه'),SpeechSpan(.4,.6,'با'),SpeechSpan(.6,.8,'همه،'),SpeechSpan(.8,1,'اترو'),SpeechSpan(2,2.2,'همه'),SpeechSpan(2.2,2.4,'مردم')];
  final fixed=correctSpeechVocabulary(words,'همو، هترو');
  expect(fixed.map((s)=>s.text).toList(),['ترکیب','همو','با','همو،','هترو','همه','مردم']);
  expect(fixed[1].start,.2);
 });
 test('explicit aliases and prompt',(){
  expect(correctSpeechVocabulary([const SpeechSpan(0,1,'همه')],'همه=همو').single.text,'همو');
  expect(speechPrompt('همه=همو'),contains('همو'));
  expect(speechPrompt('همه=همو'),isNot(contains('همه=')));
 });
}
