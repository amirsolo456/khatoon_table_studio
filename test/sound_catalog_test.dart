import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/sound_catalog.dart';
import 'package:khatoon_table_studio/table_model.dart';
void main(){
 test('all bundled sound ids are unique and files exist',(){
  expect(studioSounds.length,41);
  expect(studioSounds.map((e)=>e.id).toSet().length,41);
  for(final s in studioSounds){if(s.asset!=null)expect(File(s.asset!).lengthSync(),greaterThan(44));}
 });
 test('new sounds survive project round trip',(){
  final d=TableDraft(20)..headerSound='kenney_question_001'..sound='price_ping';
  final e=TableDraft.fromJson(d.toJson(),20);
  expect(e.headerSound,d.headerSound);expect(e.sound,d.sound);
 });
}
