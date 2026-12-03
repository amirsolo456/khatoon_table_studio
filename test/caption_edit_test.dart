import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/caption_text.dart';
import 'package:khatoon_table_studio/spatial_caption.dart';
import 'package:khatoon_table_studio/offline_qa.dart';

void main(){
 test('one second pauses group words without changing their sequence',(){
  final cues=captionsFromSpeech([const SpeechSpan(0,.3,'سلام'),const SpeechSpan(.8,1.3,'وقتتون بخیر'),const SpeechSpan(2.4,3.2,'پلاک گردنی')],5,pauseSeconds:1,maxCharacters:90,maxSeconds:7);
  expect(cues.length,2);expect(cues.first.text,'سلام وقتتون بخیر');expect(cues.last.start,2.4);
 });
 test('split and merge preserve region boundaries',(){
  final t=SpatialTrack(cues:[SpatialCue('سلام وقتتون بخیر',0,4)]);
  t.ensureRegions(6);t.splitRegion(2,6);t.regions[1].style='chalk';
  expect(splitCaptionRow(t,0,4),true);
  expect(t.cues.map((c)=>c.text),['سلام','وقتتون بخیر']);
  expect(t.cues[0].end,t.cues[1].start);
  expect(mergeCaptionRows(t,0),true);expect(t.cues.single.text,'سلام وقتتون بخیر');expect(t.cues.single.end,4);
  expect(t.regions.length,2);expect(t.regions[1].start,2);expect(t.regions[1].style,'chalk');
 });
 test('split rejects a single word',(){
  final t=SpatialTrack(cues:[SpatialCue('افشاری',0,2)]);
  expect(splitCaptionRow(t,0,2),false);expect(t.cues.length,1);
 });
}
