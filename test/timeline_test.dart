import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/table_model.dart';
void main(){
 test('track count changes without losing surviving text clips',(){
  final d=TableDraft(30,rowCount:2,columnCount:3);
  expect(d.tracks.length,10);
  final id=TrackId(1,1);
  d.rows[0][1].text='جو';d.textClip(id).end=15;
  d.resize(4,4);
  expect(d.tracks.length,21);expect(d.trackText(id),'جو');expect(d.trackEnd(id),15);
 });
 test('trim detaches cell start and end while inherited tracks follow',(){
  final d=TableDraft(20);
  const h=TrackId(0,0),c=TrackId(1,0),other=TrackId(2,0);
  d.setTrackBoundary(h,true,5);
  expect(d.trackStart(c),5);expect(d.trackStart(other),5);
  d.setTrackBoundary(c,true,7);
  d.setTrackBoundary(c,false,12);
  d.setTrackBoundary(h,true,6);
  expect(d.trackStart(c),7);expect(d.trackStart(other),6);expect(d.trackEnd(c),12);
  d.setTrackBoundary(const TrackId(-1,0),false,18);
  expect(d.trackEnd(other),18);expect(d.trackEnd(c),12);
 });
 test('text exit animation hides independently and survives JSON',(){
  final d=TableDraft(20);
  const id=TrackId(0,0);d.headers[0]='عنوان';d.setTrackBoundary(id,true,2);d.setTrackBoundary(id,false,8);
  d.textClip(id)..entryAnimation='none'..exitAnimation='fade'..exitDuration=2..fontSize=60..color=0xff000000..bold=false;
  final e=TableDraft.fromJson(d.toJson(),20),w=e.window(id);
  expect(w.motionAt(1).visible,false);expect(w.motionAt(2).entry,1);expect(w.motionAt(7).exit,.5);expect(w.motionAt(8).visible,false);
  expect(e.trackFont(id),60);expect(e.trackColor(id),0xff000000);expect(e.trackBold(id),false);
  expect(e.window(const TrackId(0,1)).end,20);
 });
 test('short text clips compress both animation durations',(){
  final w=ClipWindow(2,3,'fade',2,'zoom',2);
  expect(w.entryDuration,.5);expect(w.exitDuration,.5);expect(w.motionAt(2.5).entry,1);
 });
}
