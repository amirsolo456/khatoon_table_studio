import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/table_model.dart';

void main(){
 test('legacy drafts default to no shadows',(){
  final d=TableDraft.fromJson({},20);
  expect(d.headerShadow.enabled,false);
  expect(d.cellShadow.enabled,false);
 });
 test('independent text shadow styles round trip',(){
  final d=TableDraft(20);
  d.headerShadow..enabled=true..color=0xff000000..opacity=.9..blur=15..dx=-4..dy=12;
  d.cellShadow..enabled=true..color=0xffffffff..opacity=.3..blur=0..dx=3..dy=-6;
  final e=TableDraft.fromJson(d.toJson(),20);
  expect(e.headerShadow.toJson(),d.headerShadow.toJson());
  expect(e.cellShadow.toJson(),d.cellShadow.toJson());
  e.headerShadow.enabled=false;
  expect(e.cellShadow.enabled,true);
 });
 test('invalid settings are bounded and non-finite numbers rejected',(){
  final s=TextShadowStyle.fromJson({'enabled':true,'color':123,'opacity':3,'blur':-2,'dx':-80,'dy':80});
  expect(s.color,0xff000000);expect(s.opacity,1);expect(s.blur,0);
  expect(s.dx,-30);expect(s.dy,30);
  expect(TextShadowStyle.fromJson({'blur':double.nan}).blur,12);
 });
}
