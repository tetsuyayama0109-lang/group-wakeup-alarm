import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_wakeup/widgets/feedback_sheet.dart';

void main() {
  Future<void> open(WidgetTester tester, Future<String?> Function(String) send) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: FeedbackButton(send: send)))));
    await tester.tap(find.byType(FeedbackButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'アラームが小さい');
    await tester.pump();
  }

  testWidgets('ご意見が送れなかったら、シートを開いたまま中に理由を出す', (tester) async {
    await open(tester, (_) async => '送れませんでした');
    await tester.tap(find.text('送る'));
    await tester.pumpAndSettle();
    expect(find.text('送れませんでした'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget, reason: '書いた内容は消さない');
  });

  testWidgets('ご意見が送れたら、シートを閉じてお礼を出す', (tester) async {
    String? got;
    await open(tester, (t) async {
      got = t;
      return null;
    });
    await tester.tap(find.text('送る'));
    await tester.pumpAndSettle();
    expect(got, 'アラームが小さい');
    expect(find.byType(TextField), findsNothing);
    expect(find.text('ありがとうございます！ 送りました'), findsOneWidget);
  });
}
