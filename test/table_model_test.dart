import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/table_model.dart';
void main(){
test('new table inherits style and geometry but owns text and timing',(){
 final first=TableDraft(30,rowCount:2,columnCount:4);
 first.x=.12;first.y=.24;first.w=.7;first.h=.3;
 first.headerFontSize=65;first.opacity=.55;first.headers[0]='old';
 first.rows[0][0].text='old cell';first.rows[0][0].clip.fontSize=72;
 first.rows[0][0].clip.end=8;
 final second=first.newStyledTable(12);
 expect(second.rows.length,2);expect(second.headers.length,4);
 expect(second.x,first.x);expect(second.y,first.y);expect(second.w,first.w);expect(second.h,first.h);
 expect(second.opacity,first.opacity);expect(second.headerFontSize,65);
 expect(second.headers[0],'');expect(second.rows[0][0].text,'');
 expect(second.rows[0][0].clip.fontSize,72);expect(second.rows[0][0].clip.end,isNull);
 expect(second.start,12);expect(second.end,30);expect(second.rows[0][0].at,12);
 second.rows[0][0].clip.fontSize=20;second.headers[0]='new';
 expect(first.rows[0][0].clip.fontSize,72);expect(first.headers[0],'old');
});
test('header and cell styles round trip independently',(){
 final d=TableDraft(20);
 d.headerAnimation='zoom';d.animation='up';d.headerAnimationDuration=.9;d.animationDuration=.3;
 d.headerSound='chime';d.sound='click';d.headerSoundVolume=.8;d.soundVolume=.2;
 d.headerFontSize=65;d.cellFontSize=30;d.headerColor=0xff7dd3fc;d.cellColor=0xffffffff;
 d.headerBold=false;d.cellBold=true;
 final e=TableDraft.fromJson(d.toJson(),20);
 expect(e.headerAnimation,'zoom');expect(e.animation,'up');expect(e.headerAnimationDuration,.9);expect(e.animationDuration,.3);
 expect(e.headerSound,'chime');expect(e.sound,'click');expect(e.headerSoundVolume,.8);expect(e.soundVolume,.2);
 expect(e.headerFontSize,65);expect(e.cellFontSize,30);expect(e.headerColor,0xff7dd3fc);expect(e.cellColor,0xffffffff);
 expect(e.headerBold,false);expect(e.cellBold,true);
 e.headerFontSize=120;e.cellFontSize=0;e.normalize(20);expect(e.headerFontSize,95);expect(e.cellFontSize,15);
});
test('legacy shared effects migrate to both groups',(){
 final d=TableDraft.fromJson({'animation':'right','animationDuration':.8,'sound':'pop','soundVolume':.7},20);
 expect(d.headerAnimation,'right');expect(d.animation,'right');expect(d.headerAnimationDuration,.8);
 expect(d.headerSound,'pop');expect(d.headerSoundVolume,.7);
});

test('column time updates inherited cells and preserves manual overrides',(){
 final d=TableDraft(30);
 d.rows[0][0].text='۱۰۰٪';
 d.rows[1][0].at=12;
 d.setHeaderTime(0,8);
 expect(d.rows[0][0].at,8);
 expect(d.rows[1][0].at,12);
 expect(d.rows[0][1].at,0);
 d.setHeaderTime(0,10);
 expect(d.rows[0][0].at,10);
 expect(d.rows[1][0].at,12);
 d.rows[1][0].inherit(d.headerTimes[0]);
 d.resize(4,4);
 expect(d.rows[3][0].at,10);
 expect(d.rows[1][0].followsHeader,true);
});
test('header time JSON and old proposals remain compatible',(){
 final d=TableDraft(20);d.headers[0]='همو';d.setHeaderTime(0,4);d.rows[0][0].text='جو';d.rows[1][0].at=9;
 final e=TableDraft.fromJson(d.toJson(),20);
 expect(e.headerTimes[0],4);expect(e.rows[0][0].at,4);expect(e.rows[0][0].followsHeader,true);
 expect(e.rows[1][0].at,9);expect(e.rows[1][0].followsHeader,false);
 expect(e.revealTimes.toList(),[4,4]);
 e.start=6;e.normalize(20);expect(e.headerTimes[0],6);expect(e.rows[0][0].at,6);
 final old=TableDraft.fromJson({'start':2,'headers':['الف'],'rows':[[{'text':'ب','at':7}],[{'text':'ج'}]]},20);
 expect(old.headerTimes[0],2);expect(old.rows[0][0].at,7);expect(old.rows[1][0].at,2);
});
test('style round trip and validation',(){final d=TableDraft(12);d.animation='zoom';d.animationDuration=.7;d.cornerRadius=.2;d.sound='pop';d.soundVolume=.6;final e=TableDraft.fromJson(d.toJson(),12);expect(e.animation,'zoom');expect(e.animationDuration,.7);expect(e.cornerRadius,.2);expect(e.sound,'pop');expect(e.soundVolume,.6);final bad=TableDraft.fromJson({'animation':'invalid','cornerRadius':2,'soundVolume':-1},12);expect(bad.animation,'fade');expect(bad.cornerRadius,.45);expect(bad.soundVolume,0);});test('resize preserves existing cells',(){final d=TableDraft(30);d.rows[0][0].text='جو';d.resize(4,4);expect(d.rows[0][0].text,'جو');expect(d.rows.length,4);expect(d.headers.length,4);});test('normalize keeps geometry and reveal times within video bounds',(){final d=TableDraft(20);d.x=.9;d.w=.7;d.start=2;d.end=12;d.rows[0][0].at=30;d.normalize(20);expect(d.x,closeTo(.3,.00001));expect(d.rows[0][0].at,20);});test('JSON round trip retains Persian text and timing',(){final d=TableDraft(20);d.headers[0]='ویژگی';d.rows[0][1]=TableCellData('آلمان',4.2);final e=TableDraft.fromJson(d.toJson(),20);expect(e.headers[0],'ویژگی');expect(e.rows[0][1].text,'آلمان');expect(e.rows[0][1].at,4.2);});}
