import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/offline_ai.dart';
import 'package:khatoon_table_studio/spatial_caption.dart';
import 'package:khatoon_table_studio/offline_qa.dart';

void main(){
 test('normalize only orthography, not guessed words',(){
  expect(normalizePersianSpeech('  يك   قوچ همو؟ '),'یک قوچ همو؟');
  expect(normalizePersianSpeech('هترو، افشاری؛ ۵ سی‌سی'),'هترو، افشاری؛ ۵ سی‌سی');
 });
 test('phrase-based speech keeps entire spoken text and source timing',(){
  final cues=captionsFromSpeech([const SpeechSpan(1,3.2,'همو با همو؟'),const SpeechSpan(3.5,5.4,'بله، مناسب است.')],8);
  expect(cues.length,2);
  expect(cues.first.text,'همو با همو؟');
  expect(cues.first.start,1);
  expect(cues.first.end,3.2);
  expect(cues.last.text,'بله، مناسب است.');
 });
}
