import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/table_model.dart';
import 'package:khatoon_table_studio/timeline.dart';

void main(){
 testWidgets('timeline controls live inside compact ruler menu',(tester)async{
   final clock=ValueNotifier<double>(0);
   final m=TableDraft(24);
   var snap=true;
   await tester.pumpWidget(MaterialApp(home:Scaffold(body:StatefulBuilder(builder:(context,update)=>TrackTimeline(
     model:m,clock:clock,disabled:false,selected:null,snapEnabled:snap,initialZoom:52,
     onSnapChanged:(v)=>update(()=>snap=v),onZoomChanged:(_){},onSelect:(_){},onText:(_){},
     onEdge:(_,__) {},onTrim:(_,__,___){},onSeek:(_){},onTrimStart:(){},
   )))));
   await tester.pumpAndSettle();
   expect(find.text('تایم‌لاین'),findsNothing);
   expect(find.text('زمان'),findsOneWidget);
   await tester.tap(find.text('زمان'));
   await tester.pumpAndSettle();
   expect(find.text('خاموش کردن Snap'),findsOneWidget);
   await tester.tap(find.text('خاموش کردن Snap'));
   await tester.pumpAndSettle();
   expect(snap,false);
   await tester.pumpWidget(const SizedBox.shrink());
   clock.dispose();
 });
}
