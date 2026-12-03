import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/playback_clock.dart';
void main(){
 test('smoothstep covers pixel distance at any duration and frame rate',(){
  expect(remainingPixels(120,0,.8),120);
  expect(remainingPixels(120,.4,.8),60);
  expect(remainingPixels(120,.8,.8),0);
  expect(remainingPixels(120,2,.8),0);
  expect(remainingPixels(240,.4,.8),120);
  expect(remainingPixels(120,.01,.8),greaterThan(119));
  expect(remainingPixels(120,.79,.8),lessThan(1));
  for(final fps in [24,30,60,120]){
   var last=120.0;
   for(var frame=0;frame<=fps;frame++){
    final next=remainingPixels(120,frame/fps,.8);
    expect(next,lessThanOrEqualTo(last));last=next;
   }
   expect(last,0);
  }
 });
 test('clock interpolates, caps stale samples, and resets after seeking',(){
  final c=PlaybackClock();c.reset(5,0);
  expect(c.frame(.016,20),closeTo(5.016,.00001));
  expect(c.frame(.033,20),closeTo(5.033,.00001));
  c.observe(5.07,.08);
  expect(c.frame(.1,20),closeTo(5.09,.00001));
  expect(c.frame(1,20),closeTo(5.25,.00001));
  c.observe(5.2,1);expect(c.frame(1,20),closeTo(5.25,.00001));
  c.reset(2,2);expect(c.frame(2,20),2);
 });
}
