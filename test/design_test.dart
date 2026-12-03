import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/table_model.dart';
void main(){
 test('design preserves structure text and timing',(){
  final d=TableDraft(20,rowCount:4,columnCount:3);
  const id=TrackId(1,0);
  d.title='title';d.rows[0][0].text='a';d.setTrackBoundary(id,true,4);d.setTrackBoundary(id,false,12);
  d.textClip(id).color=0xff000000;
  for(final design in tableDesigns){
   d.applyDesign(design.id);
   expect(d.rows.length,4);expect(d.headers.length,3);expect(d.title,'title');
   expect(d.trackText(id),'a');expect(d.trackStart(id),4);expect(d.trackEnd(id),12);
   expect(d.trackColor(id),0xff000000);
   expect(TableDraft.fromJson(d.toJson(),20).designId,design.id);
  }
 });
 test('text shadow is independent and survives serialization',(){
  final d=TableDraft(20);const a=TrackId(0,0),b=TrackId(0,1);
  d.textClip(a).shadow=TextShadowStyle()..enabled=true..dy=15;
  final e=TableDraft.fromJson(d.toJson(),20);
  expect(e.trackShadow(a).enabled,true);expect(e.trackShadow(a).dy,15);
  expect(e.trackShadow(b).enabled,false);
  e.textClip(a).shadow=null;expect(e.trackShadow(a).enabled,false);
 });
}
