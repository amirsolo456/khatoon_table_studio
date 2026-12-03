import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/caption_text.dart';
import 'package:khatoon_table_studio/spatial_caption.dart';
void main(){
 test('SRT keeps text and precise times',(){
  final cues=parseCaptionSrt('1\n00:00:01,200 --> 00:00:03,450\nهمو با همو؟\n\n2\n00:00:04,000 --> 00:00:06,000\nبله',8);
  expect(cues.length,2);expect(cues.first.start,1.2);expect(cues.first.end,3.45);expect(cues.first.text,'همو با همو؟');
 });
 test('reject invalid and overlapping SRT',(){
  expect(()=>parseCaptionSrt('1\n00:00:00,000 --> 00:00:09,000\nمتن',8),throwsFormatException);
  expect(()=>parseCaptionSrt('1\n00:00:01,000 --> 00:00:04,000\nالف\n\n2\n00:00:03,000 --> 00:00:05,000\nب',8),throwsFormatException);
 });
 test('replace speech without deleting regions',(){
  final t=SpatialTrack(cues:[SpatialCue('قبلی',1,2)]);
  t.ensureRegions(8);t.splitRegion(3,8);t.regions[1].style='chalk';t.enabled=false;
  installCaptions(t,[SpatialCue('جدید',2,5)],8);
  expect(t.enabled,true);expect(t.cues.single.text,'جدید');expect(t.regions.length,2);expect(t.regions[1].style,'chalk');
 });
 test('untimed fallback is bounded and retains words',(){
  final spans=approximateSpeech('یک دو سه چهار پنج شش هفت هشت',.5,8);
  expect(spans.map((s)=>s.text).join(' '),'یک دو سه چهار پنج شش هفت هشت');
  expect(spans.first.start,.5);expect(spans.last.end,8);
 });
}
