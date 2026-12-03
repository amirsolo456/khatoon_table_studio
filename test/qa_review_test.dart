import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:khatoon_table_studio/offline_qa.dart';
import 'package:khatoon_table_studio/qa_review.dart';
void main(){
 testWidgets('delete a social pair and undo without selecting it',(tester)async{
  final p=QaPair('خانم حسن پور؟','جانم','نام','جانم',0,.5,.6,1,0,.9,suggested:false);
  await tester.pumpWidget(MaterialApp(home:QaReviewPage(result:QaAnalysis([], [p]),duration:5,listen:(a,b)async{})));
  await tester.pumpAndSettle();
  expect(find.byTooltip('حذف سؤال و جواب'),findsOneWidget);
  await tester.ensureVisible(find.byTooltip('حذف سؤال و جواب'));
  await tester.tap(find.byTooltip('حذف سؤال و جواب'));await tester.pumpAndSettle();
  expect(find.byTooltip('حذف سؤال و جواب'),findsNothing);
  expect(find.text('ساخت جدول (0/۵)'),findsOneWidget);
  await tester.tap(find.text('بازگردانی'));await tester.pumpAndSettle();
  expect(find.byTooltip('حذف سؤال و جواب'),findsOneWidget);
  expect(find.text('ساخت جدول (0/۵)'),findsOneWidget);
 });
}
