import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/spatial_caption.dart';
import 'package:khatoon_table_studio/spatial_corners.dart';

void main(){
 test('table suggestion survives JSON roundtrip',(){
  final p=SurfacePlacement.fromJson({'type':'table','quad':[.2,.5,.8,.4,.9,.7,.1,.8],'score':.82,'edgeFit':true});
  expect(p.type,'table');expect(p.edgeFit,true);
  expect(SurfacePlacement.fromJson(p.toJson()).quad,p.quad);
  expect(surfaceContains(p,.5,.6),true);
  expect(surfaceContains(p,.5,.1),false);
 });
 test('dragging a corner preserves a valid projective quad',(){
  final p=SurfacePlacement.manual();
  final a=p.moveCorner(0,.24,.68);
  expect(a.quad[0],.24);expect(a.quad[1],.68);
  expect(a.moveCorner(0,.97,.97).quad,a.quad);
  expect(a.transform(1080,1920,500,100),isNotNull);
 });
}
