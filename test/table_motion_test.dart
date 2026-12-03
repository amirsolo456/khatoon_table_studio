import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/table_model.dart';
void main(){
 test('new table ends with video and exit completes at exact endpoint',(){
  final d=TableDraft(22.66);
  expect(d.end,22.66);
  d.start=2;d.end=18;d.tableEntryDuration=1;d.tableExitDuration=2;d.normalize(22.66);
  expect(d.motionAt(1.99).visible,false);
  expect(d.motionAt(2).entry,0);
  expect(d.motionAt(2.5).entry,closeTo(.5,1e-9));
  expect(d.motionAt(3).entry,1);
  expect(d.exitStart,16);
  expect(d.motionAt(16).exit,1);
  expect(d.motionAt(17).exit,closeTo(.5,1e-9));
  expect(d.motionAt(18).visible,false);
  expect(d.motionAt(19,guide:true).visible,true);
 });
 test('short interval compresses transitions and none is immediate',(){
  final d=TableDraft(20)..start=5..end=6..tableEntryDuration=2..tableExitDuration=2;
  d.normalize(20);
  expect(d.effectiveEntryDuration,.5);expect(d.effectiveExitDuration,.5);
  expect(d.motionAt(5.5).entry,1);expect(d.motionAt(5.5).exit,1);
  d.tableExitAnimation='none';expect(d.effectiveEntryDuration,1);
  expect(d.effectiveExitDuration,0);expect(d.motionAt(5.9).exit,1);
  expect(d.motionAt(6).visible,false);
 });
 test('early exit preserves header and cell cues for later extension',(){
  final d=TableDraft(20);d.setHeaderTime(0,12);d.rows[1][0].at=14;
  d.end=8;d.normalize(20);
  expect(d.headerTimes[0],12);expect(d.rows[0][0].at,12);expect(d.rows[1][0].at,14);
  final e=TableDraft.fromJson(d.toJson(),20);
  expect(e.end,8);expect(e.rows[1][0].at,14);
  e.end=20;e.normalize(20);expect(e.headerTimes[0],12);
 });
 test('entry and exit style and duration round trip independently',(){
  final d=TableDraft(20)..tableEntryAnimation='right'..tableExitAnimation='zoom'..tableEntryDuration=.75..tableExitDuration=1.2;
  final e=TableDraft.fromJson(d.toJson(),20);
  expect(e.tableEntryAnimation,'right');expect(e.tableExitAnimation,'zoom');
  expect(e.tableEntryDuration,.75);expect(e.tableExitDuration,1.2);
  e.tableExitAnimation='bad';e.tableExitDuration=50;e.normalize(20);
  expect(e.tableExitAnimation,'fade');expect(e.tableExitDuration,2.5);
 });
}
