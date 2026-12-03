import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/table_model.dart';

void main(){
 test('legacy color defaults are design-specific',(){
  final d=TableDraft.fromJson({'designId':'gold'},10);
  expect(d.backgroundColor,d.design.background);
  expect(d.tableHeaderBackground,d.design.headerBackground);
  expect(d.lineColor,d.design.line);
 });
 test('custom colors and opacity round trip independently',(){
  final d=TableDraft(10)..backgroundColorOverride=0xff12ab34..lineColorOverride=0xfffedcba..opacity=.27;
  final c=TableDraft.fromJson(d.toJson(),10);
  expect(c.backgroundColor,0xff12ab34);
  expect(c.tableHeaderBackground,0xff12ab34);
  expect(c.lineColor,0xfffedcba);
  expect(c.opacity,.27);
  c.transparency=1;
  expect(c.backgroundColor,d.backgroundColor);
  expect(c.lineColor,d.lineColor);
 });
 test('reset design and reject invalid colors',(){
  final d=TableDraft.fromJson({'backgroundColorOverride':-1,'lineColorOverride':0x123456},10);
  expect(d.backgroundColorOverride,isNull);
  expect(d.lineColor,0xff123456);
  d.backgroundColorOverride=0xff010203;
  d.applyDesign('light');
  expect(d.backgroundColorOverride,isNull);
  expect(d.lineColorOverride,isNull);
  expect(d.backgroundColor,d.design.background);
 });
}
