import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/table_model.dart';

void main() {
  test('two finger scale preserves touch anchor and aspect ratio', () {
    final d = TableDraft(30)..x=.2..y=.2..w=.4..h=.2;
    d.transformGeometry(oldFocusX:.3,oldFocusY:.25,newFocusX:.35,newFocusY:.3,scale:1.5);
    expect(d.w,closeTo(.6,1e-9));
    expect(d.h,closeTo(.3,1e-9));
    expect(d.x,closeTo(.2,1e-9));
    expect(d.y,closeTo(.225,1e-9));
    expect(d.w/d.h,closeTo(2,1e-9));
  });
  test('translation does not change size', () {
    final d = TableDraft(30)..x=.2..y=.2..w=.4..h=.2;
    d.transformGeometry(oldFocusX:.4,oldFocusY:.3,newFocusX:.5,newFocusY:.4,scale:1);
    expect(d.x,closeTo(.3,1e-9));
    expect(d.y,closeTo(.3,1e-9));
    expect(d.w,closeTo(.4,1e-9));
    expect(d.h,closeTo(.2,1e-9));
  });
  test('pinch clamps scale uniformly and keeps table within video', () {
    final d = TableDraft(30)..x=.2..y=.2..w=.4..h=.2;
    d.transformGeometry(oldFocusX:.4,oldFocusY:.3,newFocusX:1,newFocusY:1,scale:100);
    expect(d.w,closeTo(1,1e-9));
    expect(d.h,closeTo(.5,1e-9));
    expect(d.x,closeTo(0,1e-9));
    expect(d.y,closeTo(.5,1e-9));
    d.transformGeometry(oldFocusX:.5,oldFocusY:.75,newFocusX:0,newFocusY:0,scale:.001);
    expect(d.w,closeTo(.16,1e-9));
    expect(d.h,closeTo(.08,1e-9));
    expect(d.x,0);expect(d.y,0);
  });
  test('invalid scale does not corrupt geometry or timing', () {
    final d=TableDraft(30);
    d.setHeaderTime(0,5);
    final before=d.toJson().toString();
    d.transformGeometry(oldFocusX:.1,oldFocusY:.1,newFocusX:.2,newFocusY:.2,scale:double.nan);
    expect(d.toJson().toString(),before);
    d.transformGeometry(oldFocusX:.1,oldFocusY:.1,newFocusX:.2,newFocusY:.2,scale:.5);
    expect(d.headerTimes[0],5);
    expect(d.rows[0][0].at,5);
  });
}
