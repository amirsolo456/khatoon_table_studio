import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/table_model.dart';
import 'package:khatoon_table_studio/timeline_snap.dart';
void main(){
 test('scale and ruler subdivide coherently down to milliseconds',(){
  expect(const TimelineScale(16).step,1);
  expect(const TimelineScale(160).step,.1);
  expect(const TimelineScale(1600).step,.01);
  expect(const TimelineScale(16000).step,.001);
  for(final scale in [8.0,16.0,52.0,160.0,1600.0,16000.0]){
    final s=TimelineScale(scale);
    expect(s.majorEvery,greaterThanOrEqualTo(1));
    expect(s.step*s.majorEvery*scale,greaterThanOrEqualTo(48-1e-8));
  }
 });
 test('grid snapping, free movement and magnetic alignment',(){
  const scale=TimelineScale(160);
  expect(resolveSnap(raw:3.26,min:0,max:10,scale:scale,enabled:true).time,3.3);
  expect(resolveSnap(raw:3.26,min:0,max:10,scale:scale,enabled:false).time,3.26);
  final r=resolveSnap(raw:3.26,min:0,max:10,scale:scale,enabled:true,anchors:[const SnapAnchor(3.24,'other')]);
  expect(r.time,3.24);expect(r.magnetic,true);
 });
 test('millisecond grid and exact non-grid boundary',(){
  const scale=TimelineScale(16000);
  expect(resolveSnap(raw:3.1234,min:0,max:10,scale:scale,enabled:true).time,3.123);
  expect(resolveSnap(raw:9.9997,min:0,max:9.9997,scale:scale,enabled:true).time,9.9997);
  final r=resolveSnap(raw:1.2,min:1.234,max:1.25,scale:const TimelineScale(16),enabled:true);
  expect(r.time,inInclusiveRange(1.234,1.25));
 });
 test('all three track types support independent millisecond trim',(){
  final d=TableDraft(20);
  for(final id in [const TrackId(-1,0),const TrackId(0,0),const TrackId(1,0)]){
   d.setTrackBoundary(id,true,2.123);
   d.setTrackBoundary(id,false,2.125);
   expect(d.trackStart(id),2.123);expect(d.trackEnd(id),2.125);
  }
  final copy=TableDraft.fromJson(d.toJson(),20);
  expect(copy.trackEnd(const TrackId(1,0)),2.125);
 });
}
