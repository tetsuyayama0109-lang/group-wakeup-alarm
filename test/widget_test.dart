import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:flutter/widgets.dart' show EditableText, NavigatorState, Navigator, Scrollable, ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:group_wakeup/audio/voice_io.dart';
import 'package:group_wakeup/main.dart';
import 'package:group_wakeup/screens/alarm_screen.dart';
import 'package:group_wakeup/data/group_backend.dart';
import 'package:group_wakeup/screens/group_list_screen.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp, MaterialPageRoute, Switch;
import 'package:group_wakeup/state/app_state.dart';
import 'package:group_wakeup/state/models.dart';

void main() {
  group('AppState', () {
    test('新しい録音を送るとライブラリに保存され、相手の受信数が増える', () {
      final s = AppState(voice: FakeVoiceIO());
      final before = s.clips.length;
      s.sendNewRecording('saki');
      expect(s.clips.length, before + 1);
      expect(s.member('saki').voicesReceived, 1);
    });

    test('ライブラリに直接録音を保存できる（タイトル空なら自動の名前）', () {
      final s = AppState(voice: FakeVoiceIO());
      final n = s.clips.length;
      expect(s.saveRecording(title: '  起きろ〜  ').title, '起きろ〜');
      expect(s.saveRecording().title, startsWith('新しい録音'));
      expect(s.clips.length, n + 2);
      expect(s.others.every((m) => m.voicesReceived == 0), isTrue);
    });

    test('ライブラリの声をグループの音にできる', () {
      final s = AppState(voice: FakeVoiceIO());
      s.setGroupClip('c2');
      expect(s.groupClip.title, '遅刻するぞー！');
    });

    test('起きたを押すと今朝の起床順に入り、チャットに通知が流れる', () {
      final s = AppState(voice: FakeVoiceIO());
      expect(s.wakeOrder(s.now).first.name, 'ゆうと');
      s.wakeUp();
      final order = s.wakeOrder(s.now);
      expect(order[1].name, 'あなた');
      expect(order[1].minute, s.nowMinute);
      expect(s.chat.last.kind, ChatKind.system);
    });

    test('未来の日は記録が空、過去の日は全員分ある', () {
      final s = AppState(voice: FakeVoiceIO());
      expect(s.wakeOrder(s.now.add(const Duration(days: 1))), isEmpty);
      expect(s.wakeOrder(s.now.subtract(const Duration(days: 3))).length, s.members.length);
    });

    test('通報した世界の声は表示されない', () {
      final s = AppState(voice: FakeVoiceIO());
      s.reportWorld(s.worldPosts.firstWhere((p) => p.id == 'w1'));
      expect(s.worldPosts.map((v) => v.id), isNot(contains('w1')));
    });

    test('空のチャットは送られない', () {
      final s = AppState(voice: FakeVoiceIO());
      final n = s.chat.length;
      s.sendChatText('   ');
      expect(s.chat.length, n);
      s.sendChatText('おはよう');
      expect(s.chat.length, n + 1);
    });
  });

  testWidgets('ホームに寝ている人の「声を送る」が出て、録音画面に進める', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(GroupWakeupApp(state: AppState(voice: FakeVoiceIO())));
    expect(find.text('今朝のみんな'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('声を送る').first, 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('声を送る'), findsWidgets);

    await tester.ensureVisible(find.text('声を送る').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('声を送る').first);
    await tester.pumpAndSettle();
    expect(find.text('さきさんへ目覚ましボイス'), findsOneWidget);
  });

  testWidgets('各画面がエラーなく開く', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(GroupWakeupApp(state: AppState(voice: FakeVoiceIO())));
    for (final label in ['チャット', '記録', '世界', 'ライブラリ']) {
      await tester.tap(find.byKey(ValueKey('tab-$label')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: label);
    }
    await tester.tap(find.byKey(const ValueKey('tab-ホーム')));
    await tester.pumpAndSettle();
    for (final label in ['アラーム画面', '着信画面']) {
      await tester.scrollUntilVisible(find.text(label), 200, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: label);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('ライブラリ画面から録音して保存できる', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final state = AppState(voice: FakeVoiceIO());
    await tester.pumpWidget(GroupWakeupApp(state: state));
    await tester.tap(find.byKey(const ValueKey('tab-ライブラリ')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('新しく録音'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(EditableText), 'テスト録音');
    await tester.tap(find.bySemanticsLabel('録音を開始'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('録音を停止'));
    await tester.pump();
    await tester.tap(find.text('保存する'));
    await tester.pumpAndSettle();

    expect(state.clips.last.title, 'テスト録音');
    await tester.scrollUntilVisible(find.text('テスト録音'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('テスト録音'), findsOneWidget);
  });

  test('WAVの見出しと長さ', () {
    final wav = wavFromPcm16(Uint8List(voiceSampleRate * 2 * 5));
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    expect(wavSeconds(wav), 5);
  });

  test('アラームはおやすみモード中だけ、次に来る起きる時刻に鳴る', () {
    final s = AppState(voice: FakeVoiceIO()); // 今は7:12
    s.setAlarmTime(7 * 60 + 30);
    expect(s.alarmDue, isFalse); // おやすみモードでない
    s.armAlarm();
    expect(s.alarmDue, isFalse); // 7:30はまだ
    s.debugNow = DateTime(2026, 12, 20, 7, 29, 59);
    expect(s.alarmDue, isFalse);
    s.debugNow = DateTime(2026, 12, 20, 7, 30);
    expect(s.alarmDue, isTrue);
    s.setAlarmOn(false);
    expect(s.alarmDue, isFalse);
    s.setAlarmOn(true);
    s.snooze();
    expect(s.alarmDue, isFalse);
    s.debugNow = DateTime(2026, 12, 20, 7, 35);
    expect(s.alarmDue, isTrue);
    s.wakeUp();
    expect(s.alarmDue, isFalse);
    expect(s.alarmStopped, isTrue);
  });

  test('その日に「起きた！」を押したあとでも、おやすみモードにすれば次の時刻に鳴る', () {
    final s = AppState(voice: FakeVoiceIO()); // 今は7:12
    s.wakeUp();
    s.setAlarmTime(7 * 60 + 20);
    s.armAlarm();
    expect(s.alarmStopped, isFalse);
    s.debugNow = DateTime(2026, 12, 20, 7, 20);
    expect(s.alarmDue, isTrue);
  });

  test('過ぎた時刻でおやすみモードにすると、次の日のその時刻に鳴る', () {
    final s = AppState(voice: FakeVoiceIO()); // 今は7:12
    s.setAlarmTime(7 * 60);
    s.armAlarm();
    expect(s.alarmDue, isFalse);
    expect(s.alarmTarget, DateTime(2026, 12, 21, 7));
    s.debugNow = DateTime(2026, 12, 21, 7, 0, 30);
    expect(s.alarmDue, isTrue);
  });

  test('声がないときは電子音（3秒）が鳴る', () {
    final io = FakeVoiceIO();
    final s = AppState(voice: io);
    expect(s.ringOnce(), 3);
    expect(wavSeconds(io.lastPlayed!), 3);
  });

  test('アラームは止めるまでくり返し鳴る（音のあとに少し間を入れる）', () {
    final io = FakeVoiceIO();
    final s = AppState(voice: io);
    s.ringLoop();
    expect(io.lastLooped, isTrue);
    expect(io.stopped, isFalse);
    // 電子音（3秒）のあとに0.8秒の間
    final wav = io.lastPlayed!;
    final rate = ByteData.sublistView(wav, 24, 28).getUint32(0, Endian.little);
    expect((wav.length - 44) / (rate * 2), closeTo(3.8, 0.01));
  });

  test('くり返し用の間は、16bit・モノラルのWAVにだけ足す', () {
    final wav = wavFromPcm16(Uint8List(voiceSampleRate * 2));
    final padded = withTrailingSilence(wav, const Duration(seconds: 1));
    expect(padded.length, wav.length + voiceSampleRate * 2);
    expect(wavSeconds(padded), 2);
    final broken = Uint8List(10);
    expect(withTrailingSilence(broken, const Duration(seconds: 1)), same(broken));
  });

  testWidgets('アラーム画面は戻る操作では閉じず、「起きた！」で止まる', (tester) async {
    final io = FakeVoiceIO();
    final state = AppState(voice: io);
    await tester.pumpWidget(GroupWakeupApp(state: state));
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute<void>(builder: (_) => const AlarmScreen()));
    await tester.pumpAndSettle();
    expect(io.lastLooped, isTrue);

    // 戻る操作（Androidの戻るボタンなど）では閉じない
    await nav.maybePop();
    await tester.pumpAndSettle();
    expect(find.text('起きた！'), findsOneWidget);
    expect(io.stopped, isFalse);

    await tester.tap(find.text('起きた！'));
    await tester.pumpAndSettle();
    expect(find.text('起きた！'), findsNothing);
    expect(io.stopped, isTrue);
  });

  testWidgets('おやすみモードが小さい画面でもはみ出さない', (tester) async {
    tester.view.physicalSize = const Size(750, 1334);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final state = AppState(voice: FakeVoiceIO())..setAlarmOn(false);
    await tester.pumpWidget(GroupWakeupApp(state: state));
    state.setAlarmOn(true);
    state.setAlarmTime(9 * 60);
    await tester.pump();
    await tester.scrollUntilVisible(find.text('おやすみモード'), 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('おやすみモード'));
    await tester.pump();
    await tester.tap(find.text('おやすみモード'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('9:00 に鳴ります'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('終わる'));
    await tester.pumpAndSettle();
  });

  testWidgets('「時刻を設定」ボタンでアラームの時刻を変えられる', (tester) async {
    tester.view.physicalSize = const Size(750, 1334);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final state = AppState(voice: FakeVoiceIO());
    await tester.pumpWidget(GroupWakeupApp(state: state));
    await tester.pump();
    await tester.scrollUntilVisible(find.text('時刻を設定'), 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('時刻を設定'));
    await tester.pumpAndSettle();
    expect(find.text('時刻を設定'), findsOneWidget);
    await tester.tap(find.text('時刻を設定'));
    await tester.pumpAndSettle();
    await tester.drag(find.byKey(const ValueKey('wheel-hour')), const Offset(0, -48));
    await tester.pumpAndSettle();
    final before = state.me.plannedMinute;
    final expected = ((before ~/ 60 + 1) % 24) * 60 + before % 60;
    await tester.tap(find.text('${formatMinute(expected)} に設定する'));
    await tester.pumpAndSettle();
    expect(state.me.plannedMinute, expected);
  });

  testWidgets('せかいの朝クラブ：はじめての投稿でルールに同意すると投稿できる', (tester) async {
    tester.view.physicalSize = const Size(750, 1334);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final state = AppState(voice: FakeVoiceIO());
    await tester.pumpWidget(GroupWakeupApp(state: state));
    await tester.tap(find.byKey(const ValueKey('tab-世界')));
    await tester.pumpAndSettle();
    state.setWorldHour(6);
    await tester.pumpAndSettle();
    expect(find.text('一緒にがんばろう'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('world-input')), 'はじめまして');
    await tester.tap(find.byTooltip('送る'));
    await tester.pumpAndSettle();
    expect(find.text('せかいの朝クラブのルール'), findsOneWidget);
    await tester.tap(find.text('同意して投稿する'));
    await tester.pumpAndSettle();
    expect(find.text('はじめまして'), findsOneWidget);
    expect(state.worldRulesAgreed, isTrue);
  });

  testWidgets('グループの一覧：選ぶと開き、アラームのスイッチはオンにできるのが1つだけ', (tester) async {
    final opened = <String>[];
    final alarms = <String?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: GroupListScreen(
          load: () async => (
            groups: const [
              GroupSummary(id: 'g1', name: '朝活', memberCount: 3, wokeToday: 1, myMinute: 420),
              GroupSummary(id: 'g2', name: '家族', memberCount: 4, wokeToday: 2, myMinute: 390),
            ],
            settings: const MySettings(alarmGroupId: 'g1'),
          ),
          onOpen: (id) async => opened.add(id),
          onAlarm: (id) async => alarms.add(id),
          onCreate: () {},
          onJoin: () {},
        ),
      ),
    );
    await tester.pump();
    expect(find.text('朝活'), findsOneWidget);
    expect(find.text('3人 · 今朝 1人が起きた'), findsOneWidget);
    expect(find.text('あなたの起きる時刻 6:30'), findsOneWidget);
    expect(find.text('アラーム オン'), findsOneWidget);
    expect(find.text('グループを作る'), findsOneWidget);
    expect(find.text('招待コードで入る'), findsOneWidget);

    // 家族をオンにすると、朝活はオフになる
    await tester.tap(find.byType(Switch).last);
    await tester.pump();
    expect(alarms, ['g2']);
    expect(find.text('アラーム オン'), findsOneWidget);
    final switches = tester.widgetList<Switch>(find.byType(Switch)).map((s) => s.value).toList();
    expect(switches, [false, true]);
    await tester.pump(const Duration(seconds: 4)); // お知らせが消えるまで

    await tester.tap(find.text('家族'));
    await tester.pump();
    expect(opened, ['g2']);
  });
}
