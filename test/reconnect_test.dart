import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:group_wakeup/calls/reconnect.dart';
import 'package:group_wakeup/data/group_backend.dart';
import 'package:group_wakeup/screens/group_list_screen.dart';
import 'package:group_wakeup/state/models.dart';
import 'package:group_wakeup/widgets/offline_banner.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late List<String> log;
  ReconnectGuard guard() => ReconnectGuard(
    onLost: () => log.add('lost'),
    onRetry: () => log.add('retry'),
    onGiveUp: () => log.add('giveUp'),
  );
  setUp(() => log = []);

  testWidgets('回線：一瞬のとぎれでは何もしない', (tester) async {
    final g = guard()..lost();
    await tester.pump(const Duration(seconds: 1));
    g.connected();
    await tester.pump(const Duration(minutes: 1));
    expect(log, isEmpty);
  });

  testWidgets('回線：切れたらつなぎ直し、戻ったらやめる。また切れたら、もう一度つなぎ直す', (tester) async {
    final g = guard()..lost();
    await tester.pump(const Duration(seconds: 2));
    expect(log, ['lost', 'retry']);
    g.lost(); // 続けて知らせが来ても、数え直さない
    await tester.pump(const Duration(seconds: 7));
    expect(log, ['lost', 'retry', 'retry']);
    g.connected();
    await tester.pump(const Duration(minutes: 1));
    expect(log, ['lost', 'retry', 'retry']);
    g.lost();
    await tester.pump(const Duration(seconds: 2));
    expect(log, ['lost', 'retry', 'retry', 'lost', 'retry']);
    g.dispose();
  });

  testWidgets('回線：30秒戻らなければ、1回だけあきらめる', (tester) async {
    guard().lost();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 28));
    await tester.pump(const Duration(minutes: 1));
    expect(log.where((l) => l == 'giveUp'), hasLength(1));
    expect(log.last, 'giveUp');
  });

  test('つなぐための情報：説明書きより先に届いた分は預かり、古い回の分は捨てる', () {
    final box = CandidateInbox<String>();
    expect(box.add(0, 'a'), isFalse);
    expect(box.add(1, 'b'), isFalse);
    expect(box.open(0), ['a']);
    expect(box.add(0, 'c'), isTrue);
    expect(box.open(1), ['b']);
    expect(box.add(0, '古い'), isFalse);
    expect(box.open(2), isEmpty);
  });

  testWidgets('通信が切れている間だけお知らせを出し、下の画面はそのまま残す', (tester) async {
    final net = StreamController<bool>.broadcast();
    addTearDown(net.close);
    await tester.pumpWidget(
      MaterialApp(
        home: OfflineBanner(
          online: true,
          changes: net.stream,
          child: const Scaffold(body: TextField()),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '書きかけ');
    expect(find.textContaining('通信が切れています'), findsNothing);
    net.add(false);
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('通信が切れています'), findsOneWidget);
    expect(find.text('書きかけ'), findsOneWidget);
    net.add(true);
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('通信が切れています'), findsNothing);
    expect(find.text('書きかけ'), findsOneWidget);
  });

  testWidgets('グループの一覧：通信が戻ったら自動で読み直し、切れても一覧は消えない', (tester) async {
    final net = StreamController<bool>.broadcast();
    addTearDown(net.close);
    var ok = false;
    var loads = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: GroupListScreen(
          network: net.stream,
          load: () async {
            loads++;
            if (!ok) throw StateError('offline');
            return (
              groups: const [GroupSummary(id: 'g1', name: '朝活', memberCount: 3, wokeToday: 1, myMinute: 420)],
              settings: const MySettings(alarmGroupId: 'g1'),
            );
          },
          onOpen: (_) async {},
          onAlarm: (_) async {},
          onCreate: () {},
          onJoin: () {},
        ),
      ),
    );
    await tester.pump();
    expect(find.text('読み込めませんでした'), findsOneWidget);
    ok = true;
    net.add(true);
    await tester.pump();
    await tester.pump();
    expect(find.text('朝活'), findsOneWidget);
    ok = false;
    net.add(true);
    await tester.pump();
    await tester.pump();
    expect(loads, 3);
    expect(find.text('朝活'), findsOneWidget);
    expect(find.text('読み込めませんでした'), findsNothing);
  });
}
