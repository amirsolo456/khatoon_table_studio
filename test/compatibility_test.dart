import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/table_model.dart';

void main(){
 test('legacy draft retains its default appearance and visibility',(){
  final d=TableDraft.fromJson({'opacity':.82,'title':'جدول'},20);
  expect(d.opacity,.82);expect(d.showTitle,true);
  expect(d.transparency,closeTo(.18,1e-9));
 });
 test('full transparency is retained through normalization and JSON',(){
  final d=TableDraft(20);d.transparency=1;d.normalize(20);
  expect(d.opacity,0);
  final e=TableDraft.fromJson(d.toJson(),20);
  expect(e.transparency,1);
  e.transparency=0;expect(e.opacity,1);
  e.applyDesign('text');expect(e.opacity,0);
 });
 test('title visibility and geometry reset preserve text and timing',(){
  final d=TableDraft(20)..title='جدول';
  d.applyDesign('floating');expect(d.showTitle,false);
  d.showTitleOverride=true;d.headers[0]='سرستون';d.setHeaderTime(0,5);
  d.rows[0][0].text='متن';d.rows[0][0].at=7;
  d.transformGeometry(oldFocusX:.3,oldFocusY:.3,newFocusX:.4,newFocusY:.4,scale:.7);
  final e=TableDraft.fromJson(d.toJson(),20);
  expect(e.showTitle,true);expect(e.title,'جدول');
  e.resetGeometry();
  expect(e.w,.9);expect(e.h,.35);expect(e.x,.05);expect(e.y,.12);
  expect(e.headers[0],'سرستون');expect(e.headerTimes[0],5);
  expect(e.rows[0][0].text,'متن');expect(e.rows[0][0].at,7);
 });
}
