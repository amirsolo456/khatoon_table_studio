import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/spatial_caption.dart';
import 'package:khatoon_table_studio/spatial_corners.dart';

void main(){
 test('split covers entire duration, including gaps and a crossing cue',(){
  final t=SpatialTrack(cues:[SpatialCue('متن فارسی',5,9)]);
  t.ensureRegions(22.7);
  expect(t.splitRegion(7,22.7),true);
  expect(t.splitRegion(15,22.7),true);
  final a=SurfacePlacement.manual(),b=SurfacePlacement('table',[.2,.5,.8,.55,.9,.8,.1,.7]);
  t.regions[0].placement=a;t.regions[1].placement=b;t.regions[1].style='chalk';
  expect(t.cues.length,1);expect(t.cues.single.start,5);expect(t.cues.single.end,9);
  expect(t.placementAt(t.at(6),6).quad,a.quad);expect(t.placementAt(t.at(7),7).quad,b.quad);
  final copy=t.copy(22.7);
  expect(copy.regions.length,3);expect(copy.regions.last.end,22.7);
  expect(copy.regionAt(7)!.style,'chalk');expect(copy.regionAt(7)!.placement!.quad,b.quad);
  expect(copy.regionAt(15),same(copy.regions.last));
  expect(copy.moveBoundary(0,8),true);expect(copy.regions[1].start,8);expect(copy.regions[0].end,8);
  expect(copy.joinNext(0),true);expect(copy.regions.first.end,15);
 });
 test('legacy cue placement persists until a region overrides it',(){
  final p=SurfacePlacement.manual(y:.4);
  final t=SpatialTrack(cues:[SpatialCue('نمونه',1,3,placement:p)]);
  t.ensureRegions(5);
  expect(t.placementAt(t.at(2),2),same(p));
  expect(t.splitRegion(0,5),false);expect(t.splitRegion(5,5),false);
 });
 test('similarity preserves all relative edge lengths',(){
  final p=SurfacePlacement('manual',[.2,.3,.6,.35,.7,.6,.15,.55]);
  final q=p.similarity(frameWidth:300,frameHeight:600,fromX:120,fromY:260,toX:130,toY:280,scale:.8,radians:.2);
  double edge(SurfacePlacement s,int a,int b)=>(Offset(s.quad[a*2]*300,s.quad[a*2+1]*600)-Offset(s.quad[b*2]*300,s.quad[b*2+1]*600)).distance;
  for(var i=0;i<4;i++){expect(edge(q,i,(i+1)%4),closeTo(edge(p,i,(i+1)%4)*.8,.001));}
  expect(SurfacePlacement.validQuad(q.quad),true);
  final out=p.similarity(frameWidth:300,frameHeight:600,fromX:100,fromY:250,toX:600,toY:-400,scale:7,radians:.6);
  expect(SurfacePlacement.validQuad(out.quad),true);
 });
 test('two finger gesture rebase prevents jump',(){
  final p=SurfacePlacement('manual',[.2,.3,.6,.35,.7,.6,.15,.55]);
  const size=Size(300,600);final g=QuadGestureController();
  g.down(1,const Offset(60,180),size,p);
  final a=g.move(1,const Offset(66,186),size,p);
  expect(a.quad[0],closeTo(.22,.0001));
  g.down(2,const Offset(140,240),size,a);
  final b=g.move(2,const Offset(140,240),size,a);
  for(var i=0;i<8;i++){expect(b.quad[i],closeTo(a.quad[i],.0001));}
  final c=g.move(2,const Offset(155,255),size,b);g.up(2,c);
  final d=g.move(1,const Offset(69,189),size,c);
  for(var i=0;i<4;i++){expect(d.quad[i*2]-c.quad[i*2],closeTo(.01,.0001));expect(d.quad[i*2+1]-c.quad[i*2+1],closeTo(.005,.0001));}
 });
}
