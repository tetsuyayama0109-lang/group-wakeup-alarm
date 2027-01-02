import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:group_wakeup/audio/native_alarm.dart';
import 'package:group_wakeup/audio/voice_io.dart';
import 'package:group_wakeup/audio/walkie.dart';
import 'package:group_wakeup/calls/live_talk.dart';
import 'package:group_wakeup/data/group_backend.dart';
import 'package:group_wakeup/screens/chat_screen.dart';
import 'package:group_wakeup/screens/incoming_call_screen.dart';
import 'package:group_wakeup/state/app_state.dart';
import 'package:group_wakeup/state/models.dart';
import 'package:group_wakeup/theme.dart';
import 'package:group_wakeup/widgets/account_delete.dart';
import 'package:group_wakeup/widgets/group_exit.dart';
import 'package:group_wakeup/widgets/safety.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp, MaterialPageRoute, Navigator, NavigatorState, Scaffold, SizedBox;

/// サーバーの代わり。送られた操作を記録し、流すデータを手で決められる。
class FakeBackend implements GroupBackend {
  final membersCtrl = StreamController<List<RemoteMember>>.broadcast();
  final messagesCtrl = StreamController<List<ChatMessage>>.broadcast();
  final calls = <String>[];

  @override
  String get uid => 'u1';
  @override
  String get groupId => 'g1';
  @override
  String get groupName => '朝活';
  @override
  String get inviteCode => 'ABC234';

  @override
  Stream<List<RemoteMember>> members() => membersCtrl.stream;
  @override
  Stream<List<ChatMessage>> messages() => messagesCtrl.stream;

  final iconsCtrl = StreamController<Map<String, MemberIcon>>.broadcast();
  bool failIcon = false;
  @override
  Stream<Map<String, MemberIcon>> icons() => iconsCtrl.stream;
  @override
  Future<void> setIcon(MemberIcon? icon) async {
    if (failIcon) throw StateError('offline');
    calls.add('icon ${icon?.symbol} ${icon?.color}');
  }

  @override
  Future<void> markAwake(DateTime at) async => calls.add('awake ${at.hour}:${at.minute}');
  @override
  Future<void> addMessage(ChatKind kind, String text, {Uint8List? audio}) async =>
      calls.add('msg ${kind.name} $text${audio == null ? '' : ' audio${audio.length}'}');
  @override
  Future<void> addVoiceTo(String memberId) async => calls.add('voice $memberId');
  @override
  Future<void> sendFeedback(String text) async => calls.add('feedback $text');

  final clipsCtrl = StreamController<List<VoiceClip>>.broadcast();
  final groupClipCtrl = StreamController<String?>.broadcast();
  final voicesCtrl = StreamController<List<RemoteVoice>>.broadcast();

  @override
  Stream<List<VoiceClip>> clips() => clipsCtrl.stream;
  @override
  Stream<String?> groupClipId() => groupClipCtrl.stream;
  @override
  Stream<List<RemoteVoice>> voicesToMe() => voicesCtrl.stream;
  final sentCtrl = StreamController<List<RemoteVoice>>.broadcast();
  @override
  Stream<List<RemoteVoice>> voicesFromMe() => sentCtrl.stream;
  @override
  Future<void> markVoiceHeard(String voiceId) async => calls.add('heard $voiceId');
  @override
  Future<String> addClip(String title, int seconds, Uint8List audio) async {
    calls.add('clip $title $seconds');
    return 'r1';
  }

  @override
  Future<void> sendVoice(String memberId, String clipId) async => calls.add('send $memberId $clipId');
  @override
  Future<void> cleanupOld(Duration keep) async => cleanups.add(keep);
  final cleanups = <Duration>[];
  @override
  Future<void> setGroupClip(String clipId) async => calls.add('group $clipId');

  final talksCtrl = StreamController<List<Talk>>.broadcast();
  @override
  Stream<List<Talk>> talks() => talksCtrl.stream;
  @override
  Future<void> sendTalk(Uint8List audio, int seconds) async => calls.add('talk $seconds');
  @override
  Future<Talk?> talk(String id) async => savedTalk;
  Talk? savedTalk;
  @override
  Future<Talk?> voiceTalk(String id) async => savedTalk;
  final directCtrl = StreamController<List<Talk>>.broadcast();
  @override
  Stream<List<Talk>> directTalks() => directCtrl.stream;
  @override
  Future<void> sendDirectTalk(String to, Uint8List audio, int seconds) async => calls.add('direct $to $seconds');
  @override
  Future<Talk?> directTalk(String id) async => savedTalk;
  @override
  Future<void> savePttToken(String token) async => calls.add('ptt $token');

  final groupWakeCtrl = StreamController<GroupWake?>.broadcast();
  @override
  Stream<GroupWake?> groupWake() => groupWakeCtrl.stream;
  @override
  Future<void> setGroupWake(int minute, String byName) async => calls.add('groupWake $minute');
  @override
  Future<void> applyGroupWake(int minute, int version) async => calls.add('apply $minute $version');
  @override
  Future<void> setPlannedMinute(int minute) async => calls.add('plan $minute');

  final wakeCtl = StreamController<List<WakeLog>>.broadcast();
  @override
  Future<void> logWake(DateTime at, int plannedMinute) async => calls.add('log ${dayKey(at)} $plannedMinute');
  @override
  Stream<List<WakeLog>> wakeLogs() => wakeCtl.stream;

  final worldCtl = StreamController<List<WorldPost>>.broadcast();
  final blockedCtl = StreamController<Map<String, String>>.broadcast();
  int? watchedHour;
  @override
  Stream<List<WorldPost>> worldPosts(int hour) {
    watchedHour = hour;
    return worldCtl.stream;
  }

  @override
  Future<void> postWorld(int hour, String name, {String text = '', Uint8List? audio, int seconds = 0}) async =>
      calls.add('world $hour $name $text${audio == null ? '' : ' voice$seconds'}');
  @override
  Future<void> deleteWorldPost(int hour, String postId) async => calls.add('wdel $postId');
  @override
  Future<void> reportWorldPost(int hour, String postId, String postUid) async => calls.add('report $postId $postUid');
  @override
  Stream<Map<String, String>> blockedUsers() => blockedCtl.stream;
  bool failSafety = false;
  void _safety(String call) {
    if (failSafety) throw StateError('offline');
    calls.add(call);
  }

  @override
  Future<void> reportMember(String targetUid, ReportReason reason, {String? messageId}) async =>
      _safety('reportMember $targetUid ${reason.name} $messageId');
  @override
  Future<void> blockUser(String uid, String name) async => _safety('block $uid $name');
  @override
  Future<void> unblockUser(String uid) async => _safety('unblock $uid');
  @override
  Stream<bool> worldRulesAgreed() => const Stream.empty();
  @override
  Future<void> agreeWorldRules() async => calls.add('agree');

  /// 最初に届く設定（このグループのアラームがオン）。そのあとは settingsCtrl で変える。
  MySettings initialSettings = const MySettings(alarmGroupId: 'g1');
  final settingsCtrl = StreamController<MySettings>.broadcast();
  @override
  Stream<MySettings> mySettings() async* {
    yield initialSettings;
    yield* settingsCtrl.stream;
  }

  @override
  Future<void> setPlayVoices(bool on) async => calls.add('playVoices $on');
  @override
  Future<void> setPlayTalks(bool on) async => calls.add('playTalks $on');
  @override
  Future<void> setAlarmGroup(String? groupId) async => calls.add('alarmGroup $groupId');

  final ownerCtrl = StreamController<String?>.broadcast();
  bool failExit = false;
  @override
  Stream<String?> groupOwner() => ownerCtrl.stream;
  @override
  Future<void> leaveGroup(String myName) async {
    if (failExit) throw StateError('offline');
    calls.add('leave $myName');
    ownerCtrl.add(null); // 抜けると、グループが読めなくなった知らせも届く
  }

  @override
  Future<void> deleteGroup() async => calls.add('delete');
}

class FakeNativeAlarm extends NativeAlarm {
  final calls = <String>[];
  @override
  bool get supported => true;
  @override
  Future<bool> schedule({required int minute, required String title, Uint8List? wav}) async {
    calls.add('schedule $minute $title ${wav?.length ?? 0}');
    return true;
  }

  @override
  Future<void> cancel() async => calls.add('cancel');

  @override
  Future<void> stopRinging() async => calls.add('stop');
}

/// iPhoneのトランシーバーの代わり。端末に声の通知が届いたことにできる。
class FakeWalkie extends Walkie {
  final arrived = StreamController<({String groupId, String talkId})>.broadcast();
  int finishedCount = 0;
  final buttons = StreamController<({bool on, String groupId})>.broadcast();
  bool pressed = false;
  int stopped = 0;
  String? replyTo;

  /// iPhoneの「話す」ボタンを押す・離す。
  void press(bool on) {
    pressed = on;
    buttons.add((on: on, groupId: 'g1'));
  }

  @override
  Stream<({bool on, String groupId})> get transmits => buttons.stream;
  @override
  bool get transmitting => pressed;
  @override
  Future<void> stopTransmitting() async => stopped++;
  @override
  Future<void> showReplyTo(String? name) async => replyTo = name;
  @override
  bool get supported => true;
  @override
  Stream<({String groupId, String talkId})> get talks => arrived.stream;
  @override
  Future<void> join(String groupId, String groupName) async {}
  @override
  Future<void> flushPending() async {}
  @override
  Future<void> finished() async => finishedCount++;
}

/// リアルタイムのトランシーバーの代わり。相手が話し始めた・やめたことにできる。
class FakeLive implements LiveTalk {
  @override
  final speaking = ValueNotifier<String?>(null);
  @override
  final connected = ValueNotifier<Set<String>>(const {});
  @override
  Future<void> start(List<String> to) async {}
  @override
  Future<Set<String>> stop() async => connected.value;
  @override
  void setListening(bool on) {}
  @override
  bool heardLiveRecently(String from, {Duration within = const Duration(seconds: 90)}) => false;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  final now = DateTime(2026, 12, 20, 7, 12);

  Future<(FakeBackend, AppState)> setup() async {
    final b = FakeBackend();
    final s = AppState.live(b, now: now, voice: FakeVoiceIO());
    b.membersCtrl.add([
      const RemoteMember(id: 'u1', name: 'てつや', plannedMinute: 430),
      RemoteMember(id: 'u2', name: 'さき', plannedMinute: 420, wokeAt: DateTime(2026, 12, 20, 6, 50)),
      RemoteMember(id: 'u3', name: 'けん', plannedMinute: 420, wokeAt: DateTime(2026, 12, 19, 6, 40)),
      const RemoteMember(id: 'u4', name: 'みお', plannedMinute: 465),
    ]);
    await Future<void>.delayed(Duration.zero);
    return (b, s);
  }

  test('サーバーのメンバーから今朝の状態を決める（昨日起きた記録は数えない）', () async {
    final (_, s) = await setup();
    expect(s.me.name, 'あなた');
    expect(s.member('u2').status, WakeStatus.awake);
    expect(s.member('u2').wokeMinute, 410);
    expect(s.member('u3').status, WakeStatus.sleeping);
    expect(s.member('u4').status, WakeStatus.beforeAlarm);
    expect(s.inviteCode, 'ABC234');
  });

  test('人のアイコン：届いたら出て、メンバーが読み直されても残る。読めなくても困らない', () async {
    final (b, s) = await setup();
    expect(s.member('u2').icon, isNull);
    b.iconsCtrl.add({'u2': const MemberIcon(symbol: 'paw', color: 3)});
    await Future<void>.delayed(Duration.zero);
    expect(s.member('u2').icon?.symbol, 'paw');
    b.membersCtrl.add([
      const RemoteMember(id: 'u1', name: 'てつや', plannedMinute: 430),
      RemoteMember(id: 'u2', name: 'さき', plannedMinute: 420, wokeAt: DateTime(2026, 12, 20, 6, 50)),
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(s.member('u2').icon?.color, 3);
    expect(s.wakeOrder(now).first.icon?.symbol, 'paw');
    b.iconsCtrl.addError(StateError('読めない'));
    await Future<void>.delayed(Duration.zero);
    expect(s.lastError, isNull);
  });

  test('自分のアイコンを変える・戻す。保存できなければ、前のまま理由を返す', () async {
    final (b, s) = await setup();
    b.iconsCtrl.add({'u2': const MemberIcon(symbol: 'paw')});
    await Future<void>.delayed(Duration.zero);
    expect(await s.setMyIcon(const MemberIcon(symbol: 'sun', color: 2)), isNull);
    expect(b.calls, contains('icon sun 2'));
    expect(s.me.icon?.symbol, 'sun');
    expect(s.member('u2').icon?.symbol, 'paw', reason: 'ほかの人のアイコンは変わらない');
    b.failIcon = true;
    expect(await s.setMyIcon(null), contains('保存できませんでした'));
    expect(s.me.icon?.symbol, 'sun');
    b.failIcon = false;
    expect(await s.setMyIcon(null), isNull);
    expect(s.me.icon, isNull);
  });

  test('ご意見はサーバーに送られる', () async {
    final (b, s) = await setup();
    expect(await s.sendFeedback('アラームが小さい'), isNull);
    expect(b.calls.last, 'feedback アラームが小さい');
  });

  test('夜や夜中に押した「起きた！」は、次の朝には残らない', () async {
    final b = FakeBackend();
    final s = AppState.live(b, now: DateTime(2026, 12, 21, 6, 30), voice: FakeVoiceIO());
    b.membersCtrl.add([
      const RemoteMember(id: 'u1', name: 'てつや', plannedMinute: 420),
      RemoteMember(id: 'u2', name: 'さき', plannedMinute: 420, wokeAt: DateTime(2026, 12, 20, 23, 30)), // 前の夜
      RemoteMember(id: 'u3', name: 'けん', plannedMinute: 420, wokeAt: DateTime(2026, 12, 21, 1, 10)), // 夜中
      RemoteMember(id: 'u4', name: 'みお', plannedMinute: 420, wokeAt: DateTime(2026, 12, 21, 6, 5)), // 今朝
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(s.member('u2').status, WakeStatus.beforeAlarm);
    expect(s.member('u3').status, WakeStatus.beforeAlarm);
    expect(s.member('u4').status, WakeStatus.awake);
    // 朝に、もう一度「起きた！」を押せる
    s.wakeUp();
    expect(s.me.status, WakeStatus.awake);
    expect(morningStart(DateTime(2026, 12, 21, 1, 10), 420), DateTime(2026, 12, 20, 3));
    expect(morningStart(DateTime(2026, 12, 21, 6, 30), 420), DateTime(2026, 12, 21, 3));
  });

  test('起きた・チャット・声を送る操作はサーバーに送られる', () async {
    final (b, s) = await setup();
    s.wakeUp();
    s.sendChatText(' おはよう ');
    await Future<void>.delayed(Duration.zero);
    expect(b.calls, ['awake 7:12', 'log 2026-12-20 430', 'msg system てつやさんが7:12に起きました', 'msg text おはよう']);
  });

  test('チャットの声は、録音をつけて送る（見た目だけの「声」は送らない）', () async {
    final (b, s) = await setup();
    final wav = wavFromPcm16(Uint8List(22050 * 3));
    expect(await s.sendChatVoice(audio: wav, seconds: 3), isNull);
    await Future<void>.delayed(Duration.zero);
    expect(b.calls.last, 'msg voice 0:03 audio${wav.length}');
  });

  test('本番では見本のデータを一切出さない（録音・記録・世界）', () async {
    final (_, s) = await setup();
    expect(s.clips, isEmpty);
    expect(s.worldPosts, isEmpty);
    expect(s.groupClip.id, 'builtin:beep', reason: '録音がないあいだは標準の電子音');
    final yesterday = now.subtract(const Duration(days: 1));
    expect(s.wakeOrder(yesterday), isEmpty);
    expect(s.meLateOn(yesterday), isNull);
    // 一番乗りは、今朝本当に起きた「さき」の1回だけ
    expect(s.firstPlaceCounts().values.fold<int>(0, (a, b) => a + b), 1);
  });

  test('過去の記録は、サーバーに残った本物の起床記録だけから作る', () async {
    final (b, s) = await setup();
    b.wakeCtl.add(const [
      WakeLog(uid: 'u2', day: '2026-12-19', minute: 400, planned: 420),
      WakeLog(uid: 'u1', day: '2026-12-19', minute: 450, planned: 420),
    ]);
    await Future<void>.delayed(Duration.zero);
    final order = s.wakeOrder(DateTime(2026, 12, 19));
    expect(order.map((r) => r.minute), [400, 450]);
    expect(s.meLateOn(DateTime(2026, 12, 19)), isTrue);
    expect(s.wakeOrder(DateTime(2026, 12, 18)), isEmpty);
  });

  test('チャットはサーバーから届いたものがそのまま一覧になる', () async {
    final (b, s) = await setup();
    b.messagesCtrl.add([ChatMessage(kind: ChatKind.text, text: 'やあ', from: 'u2', minute: 400)]);
    await Future<void>.delayed(Duration.zero);
    expect(s.chat.single.text, 'やあ');
  });

  test('録音を送ると、サーバーに保存してから相手に届ける', () async {
    final (b, s) = await setup();
    final wav = wavFromPcm16(Uint8List(voiceSampleRate * 2 * 4));
    s.sendNewRecording('u3', audio: wav, seconds: 4);
    await Future<void>.delayed(Duration.zero);
    expect(b.calls, containsAll(['clip けんさんへの録音 4', 'send u3 r1']));
  });

  test('サーバーの録音が一覧に入り、届いた声がアラームで鳴る', () async {
    final (b, s) = await setup();
    final wav = wavFromPcm16(Uint8List(100));
    b.clipsCtrl.add([VoiceClip(id: 'r9', title: '起きて', seconds: 2, by: '', audio: wav, ownerId: 'u2', remote: true)]);
    b.voicesCtrl.add([RemoteVoice(from: 'u2', clipId: 'r9', at: now)]);
    await Future<void>.delayed(Duration.zero);
    expect(s.clip('r9').by, 'さき');
    expect(s.alarmVoice.clip.id, 'builtin:beep', reason: 'アラームの音は設定した目覚まし音のまま');
    expect(s.voicesForMe.single.from?.name, 'さき', reason: 'ホームの「あなたに届いた声」に出る');
    s.setGroupClip('r9');
    expect(b.calls, contains('group r9'));
  });

  test('アラームの時刻を変えるとサーバーにも保存する', () async {
    final (b, s) = await setup();
    s.setAlarmTime(400);
    expect(b.calls, contains('plan 400'));
    expect(s.me.plannedMinute, 400);
    s.dispose();
  });

  test('せかいの朝クラブ：部屋ごとに本物の投稿だけを出し、投稿・通報・ブロック・削除はサーバーに送る', () async {
    final (b, s) = await setup();
    expect(b.watchedHour, 6);
    s.setWorldHour(7);
    expect(b.watchedHour, 7);
    b.worldCtl.add([
      WorldPost(id: 'p1', uid: 'x', name: 'たろう', hour: 7, at: now, text: 'おはよう'),
      WorldPost(id: 'p2', uid: 'y', name: 'はなこ', hour: 7, at: now, text: 'やあ'),
      WorldPost(id: 'p3', uid: 'u1', name: 'てつや', hour: 7, at: now, text: '起きた'),
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(s.worldPosts.map((p) => p.id), ['p1', 'p2', 'p3']);
    expect(s.isMyWorldPost(s.worldPosts.last), isTrue);

    expect(await s.postWorld(text: '  おはよう！ '), isNull);
    expect(await s.postWorld(text: '   '), isNull);
    expect(await s.postWorld(text: 'あ' * 301), isNotNull);

    await s.reportWorld(s.worldPosts.first);
    expect(s.worldPosts.map((p) => p.id), ['p2', 'p3']);
    await s.block(s.worldPosts.first.uid, s.worldPosts.first.name);
    expect(s.worldPosts.map((p) => p.id), ['p3']);
    await s.deleteWorldPost(s.worldPosts.first);
    expect(s.worldPosts, isEmpty);
    expect(
      b.calls.where(
        (c) => c.startsWith('world') || c.startsWith('report') || c.startsWith('block') || c.startsWith('wdel'),
      ),
      ['world 7 てつや おはよう！', 'report p1 x', 'block y はなこ', 'wdel p3'],
    );
  });

  test('iPhoneでは、起きる時刻と目覚まし音で端末のアラームを入れ直す（変わったときだけ）', () async {
    final b = FakeBackend();
    final alarm = FakeNativeAlarm();
    final s = AppState.live(b, now: now, voice: FakeVoiceIO(), nativeAlarm: alarm);
    b.membersCtrl.add([
      const RemoteMember(id: 'u1', name: 'てつや', plannedMinute: 430),
      const RemoteMember(id: 'u2', name: 'さき', plannedMinute: 420),
    ]);
    await Future<void>.delayed(Duration.zero);
    // 声が届いていなければ、標準の電子音で鳴らす
    final beep = s.builtinClip('builtin:beep')!.audio!.length;
    expect(alarm.calls, ['schedule 430 起きる時間です $beep']);

    s.setAlarmTime(400);
    expect(alarm.calls.last, 'schedule 400 起きる時間です $beep');

    final wav = wavFromPcm16(Uint8List(100));
    b.clipsCtrl.add([VoiceClip(id: 'r9', title: '起きて', seconds: 2, by: '', audio: wav, ownerId: 'u2', remote: true)]);
    b.voicesCtrl.add([RemoteVoice(from: 'u2', clipId: 'r9', at: now)]);
    await Future<void>.delayed(Duration.zero);
    expect(alarm.calls.last, 'schedule 400 起きる時間です $beep', reason: '届いた声ではアラームの音を変えない');

    final before = alarm.calls.length;
    s.wakeUp();
    expect(alarm.calls.sublist(before), ['stop'], reason: '端末が鳴らしている音は止めるが、同じ内容なら入れ直さない');

    s.setAlarmOn(false);
    expect(alarm.calls.last, 'cancel');
    s.dispose();
  });

  test('標準のアラーム音をグループの音にでき、ほかの人あての録音は勝手に鳴らない', () async {
    final (b, s) = await setup();
    final wav = wavFromPcm16(Uint8List(100));
    b.clipsCtrl.add([VoiceClip(id: 'r1', title: 'みおさんへ', seconds: 2, by: '', audio: wav, ownerId: 'u2', remote: true)]);
    await Future<void>.delayed(Duration.zero);
    expect(s.alarmVoice.clip.id, 'builtin:beep');
    s.setGroupClip('builtin:chime');
    expect(b.calls, contains('group builtin:chime'));
    expect(s.alarmVoice.clip.title, 'チャイム');
    expect(s.alarmVoice.clip.audio, isNotNull);
    expect(s.builtinClips.length, 4);
  });

  test('みんなの起きる時刻を決めると、全員のアラームがその時刻になる', () async {
    final (b, s) = await setup();
    s.setGroupWakeTime(390);
    await Future<void>.delayed(Duration.zero);
    expect(s.me.plannedMinute, 390);
    expect(b.calls, contains('groupWake 390'));
    expect(b.calls, contains('plan 390'));

    // ほかのメンバーが 6:00 に決めた → 自分のアラームも合わせて、合わせたことを記録
    b.calls.clear();
    b.groupWakeCtrl.add(const GroupWake(minute: 360, byName: 'さき', version: 1000));
    await Future<void>.delayed(Duration.zero);
    expect(s.me.plannedMinute, 360);
    expect(s.groupWake?.byName, 'さき');
    expect(b.calls, ['apply 360 1000']);

    // 合わせたあとに自分で変えるのは自由。同じ版では戻されない
    s.setAlarmTime(375);
    b.membersCtrl.add([const RemoteMember(id: 'u1', name: 'てつや', plannedMinute: 375, groupWakeSeen: 1000)]);
    b.groupWakeCtrl.add(const GroupWake(minute: 360, byName: 'さき', version: 1000));
    await Future<void>.delayed(Duration.zero);
    expect(s.me.plannedMinute, 375);
  });

  test('トランシーバー：押して話すと全員に送り、開いている間に届いたほかの人の声はすぐ流れる', () async {
    final voice = FakeVoiceIO();
    final b = FakeBackend();
    final s = AppState.live(b, now: now, voice: voice);
    b.membersCtrl.add([const RemoteMember(id: 'u1', name: 'てつや', plannedMinute: 430)]);
    await Future<void>.delayed(Duration.zero);

    expect(await s.startTalk(), isTrue);
    expect(s.talking, isTrue);
    expect(await s.endTalk(), isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(b.calls, contains('talk 3'));

    // 開いたときに残っていた声は鳴らさない
    final old = wavFromPcm16(Uint8List(10));
    b.talksCtrl.add([Talk(id: 't0', from: 'u2', seconds: 1, at: now, audio: old)]);
    await Future<void>.delayed(Duration.zero);
    expect(voice.lastPlayed, isNot(same(old)));

    // そのあと届いたほかの人の声はすぐ流れる。自分の声は流さない
    final mine = wavFromPcm16(Uint8List(20));
    final hers = wavFromPcm16(Uint8List(30));
    b.talksCtrl.add([
      Talk(id: 't0', from: 'u2', seconds: 1, at: now, audio: old),
      Talk(id: 't1', from: 'u2', seconds: 1, at: now, audio: hers),
      Talk(id: 't2', from: 'u1', seconds: 1, at: now, audio: mine),
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(voice.lastPlayed, same(hers));
    expect(s.talks.length, 3);
  });

  testWidgets('着信中は着信音をくり返し、拒否すると止まる。届いていた声はそのあとに流す', (tester) async {
    final b = FakeBackend();
    final voice = FakeVoiceIO();
    final s = AppState.live(b, now: now, voice: voice);
    b.membersCtrl.add([
      const RemoteMember(id: 'u1', name: 'てつや', plannedMinute: 430),
      const RemoteMember(id: 'u2', name: 'さき', plannedMinute: 430),
    ]);
    b.talksCtrl.add(const []);
    await tester.pumpWidget(
      AppScope(
        state: s,
        child: MaterialApp(theme: buildTheme(), home: const Scaffold()),
      ),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(MaterialPageRoute<void>(builder: (_) => const IncomingCallScreen(callerId: 'u2')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(s.callRinging, isTrue);
    expect(voice.lastLooped, isTrue);
    final ring = voice.lastPlayed;

    final hers = wavFromPcm16(Uint8List(30));
    b.talksCtrl.add([Talk(id: 't1', from: 'u2', seconds: 1, at: now, audio: hers)]);
    await tester.pump();
    expect(voice.lastPlayed, same(ring));

    await tester.tap(find.byTooltip('拒否'));
    await tester.pump();
    expect(s.callRinging, isFalse);
    expect(voice.lastPlayed, same(hers));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });

  test('着信音は3秒で、音割れしない', () {
    final wav = ringtoneWav();
    expect(wavDuration(wav), const Duration(seconds: 3));
    final d = ByteData.sublistView(wav, 44);
    var peak = 0;
    for (var i = 0; i < d.lengthInBytes; i += 2) {
      final v = d.getInt16(i, Endian.little).abs();
      if (v > peak) peak = v;
    }
    expect(peak, inInclusiveRange(8000, 32000));
  });

  group('トランシーバーで会話', () {
    Future<(FakeBackend, AppState, FakeLive)> open() async {
      final b = FakeBackend();
      final s = AppState.live(b, now: now, voice: FakeVoiceIO());
      final live = FakeLive();
      s.live = live;
      b.membersCtrl.add([
        const RemoteMember(id: 'u1', name: 'てつや', plannedMinute: 430),
        const RemoteMember(id: 'u2', name: 'さき', plannedMinute: 430),
        const RemoteMember(id: 'u3', name: 'けん', plannedMinute: 430),
      ]);
      await Future<void>.delayed(Duration.zero);
      return (b, s, live);
    }

    test('2人ともオンにしたときだけ、会話になる', () async {
      final (_, s, live) = await open();
      live.speaking.value = 'u2';
      expect(s.talkPartner, isNull);
      await s.startTalk(to: 'u2');
      expect(s.talkPartner, 'u2');
      live.speaking.value = 'u3';
      expect(s.talkPartner, isNull);
      s.dispose();
    });

    test('会話していた相手からの電話だけ、そのまま出る', () async {
      final (_, s, live) = await open();
      live.speaking.value = 'u2';
      expect(s.canSwitchToCall('u2'), isFalse); // 自分のマイクがオフ
      await s.startTalk(to: 'u2');
      live.speaking.value = null; // 相手が電話に切り替えた
      expect(s.canSwitchToCall('u2'), isTrue);
      expect(s.canSwitchToCall('u3'), isFalse);
      s.debugNow = now.add(const Duration(seconds: 30));
      expect(s.canSwitchToCall('u2'), isFalse); // 時間がたったら、ふつうに着信画面を出す
      s.dispose();
    });

    test('グループ全員に話しているとき・自分が話すのをやめたあとは、そのまま出ない', () async {
      final (_, s, live) = await open();
      live.speaking.value = 'u2';
      await s.startTalk();
      expect(s.talkPartner, 'u2');
      expect(s.canSwitchToCall('u2'), isFalse);
      await s.endTalk();
      await s.startTalk(to: 'u2');
      await s.endTalk();
      expect(s.canSwitchToCall('u2'), isFalse);
      s.dispose();
    });

    test('電話に切り替えるときは、録音を送らない', () async {
      final (b, s, live) = await open();
      live.speaking.value = 'u2';
      await s.startTalk(to: 'u2');
      await s.endTalk(send: false);
      await Future<void>.delayed(Duration.zero);
      expect(s.talking, isFalse);
      expect(b.calls.where((c) => c.startsWith('direct')), isEmpty);
      s.dispose();
    });
  });

  group('iPhoneアプリのトランシーバー', () {
    final hers = wavFromPcm16(Uint8List(30));
    Talk talk(String id, {String? to}) => Talk(id: id, from: 'u2', to: to, seconds: 1, at: now, audio: hers);

    Future<(FakeBackend, AppState, FakeVoiceIO, FakeWalkie)> open(WidgetTester tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final b = FakeBackend();
      final voice = FakeVoiceIO();
      final w = FakeWalkie();
      final s = AppState.live(b, now: now, voice: voice, walkie: w);
      b.membersCtrl.add([
        const RemoteMember(id: 'u1', name: 'てつや', plannedMinute: 430),
        const RemoteMember(id: 'u2', name: 'さき', plannedMinute: 430),
      ]);
      b.talksCtrl.add(const []);
      b.directCtrl.add(const []);
      await tester.pump();
      return (b, s, voice, w);
    }

    testWidgets('端末に通知が来なければ、少し待ってアプリが流す。遅れて来ても二重に流さない', (tester) async {
      final (b, s, voice, w) = await open(tester);
      b.talksCtrl.add([talk('t1')]);
      await tester.pump();
      expect(voice.lastPlayed, isNull);
      await tester.pump(AppState.nativeTalkWait);
      expect(voice.lastPlayed, same(hers));

      final again = wavFromPcm16(Uint8List(40));
      b.savedTalk = Talk(id: 't1', from: 'u2', seconds: 1, at: now, audio: again);
      w.arrived.add((groupId: 'g1', talkId: 't1'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(voice.lastPlayed, same(hers));
      expect(w.finishedCount, 1);
      s.dispose();
    });

    testWidgets('端末が流した声は、アプリでは流さない', (tester) async {
      final (b, s, voice, w) = await open(tester);
      final native = wavFromPcm16(Uint8List(40));
      b.savedTalk = Talk(id: 't1', from: 'u2', seconds: 1, at: now, audio: native);
      b.talksCtrl.add([talk('t1')]);
      await tester.pump();
      w.arrived.add((groupId: 'g1', talkId: 't1'));
      await tester.pump();
      expect(voice.lastPlayed, same(native));
      await tester.pump(AppState.nativeTalkWait);
      await tester.pump(const Duration(seconds: 2));
      expect(voice.lastPlayed, same(native));
      s.dispose();
    });

    testWidgets('個人あての声も、お知らせが出て流れる', (tester) async {
      final (b, s, voice, _) = await open(tester);
      final notices = <Talk>[];
      s.incomingDirect.listen(notices.add);
      b.directCtrl.add([talk('d1', to: 'u1')]);
      await tester.pump();
      expect(notices.single.id, 'd1');
      await tester.pump(AppState.nativeTalkWait);
      expect(voice.lastPlayed, same(hers));
      s.dispose();
    });

    testWidgets('ロック画面の「話す」ボタン：最後に自分だけへ話した人に、録音が届く', (tester) async {
      final (b, s, _, w) = await open(tester);
      w.press(true);
      await tester.pump();
      expect(s.talking, isTrue);
      expect(s.talkingTo, isNull); // まだ声が届いていなければ、グループ全員へ
      w.press(false);
      await tester.pump();
      expect(s.talking, isFalse);
      expect(b.calls, contains('talk 3'));

      b.savedTalk = Talk(id: 'd1', from: 'u2', to: 'u1', seconds: 1, at: now, audio: hers);
      w.arrived.add((groupId: 'g1', talkId: 'd:d1'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(w.replyTo, 'さき');
      w.press(true);
      await tester.pump();
      expect(s.talkingTo, 'u2');
      w.press(false);
      await tester.pump();
      expect(b.calls, contains('direct u2 3'));
      s.dispose();
    });

    testWidgets('「話す」ボタンを押したまま30秒たったら、送って終わりにする', (tester) async {
      final (b, s, _, w) = await open(tester);
      w.press(true);
      await tester.pump();
      await tester.pump(const Duration(seconds: AppState.maxTalkSeconds));
      await tester.pump();
      expect(s.talking, isFalse);
      expect(w.stopped, 1);
      expect(b.calls, contains('talk 3'));
      s.dispose();
    });

    testWidgets('「声を送る」の声も、画面を消している間に届いたら流して「聞いた」にする', (tester) async {
      final (b, s, voice, w) = await open(tester);
      b.savedTalk = Talk(id: 'x1', from: 'u2', to: 'u1', seconds: 1, at: now, audio: hers);
      w.arrived.add((groupId: 'g1', talkId: 'v:x1'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(voice.lastPlayed, same(hers));
      expect(w.finishedCount, 1);

      // 流さない設定なら流さない。端末の「話し中」はちゃんと終わらせる
      voice.lastPlayed = null;
      s.setPlayVoices(false);
      w.arrived.add((groupId: 'g1', talkId: 'v:x2'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(voice.lastPlayed, isNull);
      expect(w.finishedCount, 2);
      s.dispose();
    });

    testWidgets('受け取りをオフにしていたら流さない', (tester) async {
      final (b, s, voice, _) = await open(tester);
      s.setPlayTalks(false);
      b.talksCtrl.add([talk('t1')]);
      await tester.pump();
      await tester.pump(AppState.nativeTalkWait);
      expect(voice.lastPlayed, isNull);
      s.dispose();
    });
  });

  test('個人あてのトランシーバー：その人にだけ送り、自分あての声はすぐ流れてお知らせが出る', () async {
    final voice = FakeVoiceIO();
    final b = FakeBackend();
    final s = AppState.live(b, now: now, voice: voice);
    b.membersCtrl.add([
      const RemoteMember(id: 'u1', name: 'てつや', plannedMinute: 430),
      const RemoteMember(id: 'u2', name: 'さき', plannedMinute: 430),
    ]);
    await Future<void>.delayed(Duration.zero);

    expect(await s.startTalk(to: 'u2'), isTrue);
    expect(s.talkingTo, 'u2');
    expect(await s.endTalk(), isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(b.calls, contains('direct u2 3'));
    expect(b.calls, isNot(contains('talk 3')));
    expect(s.talkingTo, isNull);

    final notices = <Talk>[];
    s.incomingDirect.listen(notices.add);
    b.directCtrl.add(const []);
    await Future<void>.delayed(Duration.zero);
    final hers = wavFromPcm16(Uint8List(30));
    b.directCtrl.add([Talk(id: 'd1', from: 'u2', to: 'u1', seconds: 2, at: now, audio: hers)]);
    await Future<void>.delayed(Duration.zero);
    expect(voice.lastPlayed, same(hers));
    expect(notices.single.id, 'd1');
    expect(s.talksWith('u2').length, 1);
  });

  test('開いている間に届いた「声を送る」の声は、すぐ1回流れる（開いたときにあった声は流さない）', () async {
    final voice = FakeVoiceIO();
    final b = FakeBackend();
    final s = AppState.live(b, now: now, voice: voice);
    b.membersCtrl.add([
      const RemoteMember(id: 'u1', name: 'てつや', plannedMinute: 430),
      const RemoteMember(id: 'u2', name: 'さき', plannedMinute: 430),
    ]);
    final old = wavFromPcm16(Uint8List(10));
    final fresh = wavFromPcm16(Uint8List(40));
    final arrived = <String>[];
    s.incomingVoice.listen(arrived.add);
    // 開いたとき：すでにあった声
    b.voicesCtrl.add([RemoteVoice(from: 'u2', clipId: 'old', at: now)]);
    b.clipsCtrl.add([VoiceClip(id: 'old', title: 'a', seconds: 1, by: '', audio: old, ownerId: 'u2', remote: true)]);
    await Future<void>.delayed(Duration.zero);
    expect(voice.lastPlayed, isNull);

    // 新しい声：届いた知らせが先、録音があとから届いても流れる
    b.voicesCtrl.add([
      RemoteVoice(from: 'u2', clipId: 'new', at: now.add(const Duration(minutes: 1))),
      RemoteVoice(from: 'u2', clipId: 'old', at: now),
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(voice.lastPlayed, isNull);
    b.clipsCtrl.add([
      VoiceClip(id: 'old', title: 'a', seconds: 1, by: '', audio: old, ownerId: 'u2', remote: true),
      VoiceClip(id: 'new', title: 'b', seconds: 2, by: '', audio: fresh, ownerId: 'u2', remote: true),
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(voice.lastPlayed, same(fresh));
    expect(arrived, ['u2']);

    // 同じ声は二度流さない
    voice.lastPlayed = null;
    b.clipsCtrl.add([VoiceClip(id: 'new', title: 'b', seconds: 2, by: '', audio: fresh, ownerId: 'u2', remote: true)]);
    await Future<void>.delayed(Duration.zero);
    expect(voice.lastPlayed, isNull);
  });

  test('届いた声を流したら「聞いた」と送った人に知らせ、送った人には聞いたかが見える', () async {
    final voice = FakeVoiceIO();
    final b = FakeBackend();
    final s = AppState.live(b, now: now, voice: voice);
    b.membersCtrl.add([
      const RemoteMember(id: 'u1', name: 'てつや', plannedMinute: 430),
      const RemoteMember(id: 'u2', name: 'さき', plannedMinute: 430),
    ]);
    final wav = wavFromPcm16(Uint8List(40));
    b.voicesCtrl.add(<RemoteVoice>[]);
    b.clipsCtrl.add([VoiceClip(id: 'c1', title: 'a', seconds: 1, by: '', audio: wav, ownerId: 'u2', remote: true)]);
    await Future<void>.delayed(Duration.zero);
    b.voicesCtrl.add([RemoteVoice(id: 'v1', from: 'u2', to: 'u1', clipId: 'c1', at: now)]);
    await Future<void>.delayed(Duration.zero);
    expect(voice.lastPlayed, same(wav));
    expect(b.calls.where((c) => c == 'heard v1').length, 1);
    // 同じ声は二度知らせない
    s.markVoiceHeard('v1');
    await Future<void>.delayed(Duration.zero);
    expect(b.calls.where((c) => c == 'heard v1').length, 1);

    // 自分が送った声：まだ → 聞いた
    expect(s.sentVoiceHeard('u2'), isNull);
    b.sentCtrl.add([RemoteVoice(id: 'v2', from: 'u1', to: 'u2', clipId: 'c1', at: now)]);
    await Future<void>.delayed(Duration.zero);
    expect(s.sentVoiceHeard('u2'), isFalse);
    b.sentCtrl.add([RemoteVoice(id: 'v2', from: 'u1', to: 'u2', clipId: 'c1', at: now, heardAt: now)]);
    await Future<void>.delayed(Duration.zero);
    expect(s.sentVoiceHeard('u2'), isTrue);
  });

  test('アラームが鳴っている最中に声が届いたら、その声を1回流す。アラームの音は目覚まし音のまま', () async {
    final (b, s) = await setup();
    expect(s.alarmVoice.clip.id, 'builtin:beep');
    final wav = wavFromPcm16(Uint8List(100));
    b.clipsCtrl.add([VoiceClip(id: 'r0', title: 'x', seconds: 2, by: '', audio: wav, ownerId: 'u2', remote: true)]);
    b.voicesCtrl.add(<RemoteVoice>[]);
    await Future<void>.delayed(Duration.zero);
    s.alarmRinging = true;
    b.clipsCtrl.add([VoiceClip(id: 'r1', title: '起きて', seconds: 2, by: '', audio: wav, ownerId: 'u2', remote: true)]);
    b.voicesCtrl.add([RemoteVoice(from: 'u2', clipId: 'r1', at: now)]);
    await Future<void>.delayed(Duration.zero);
    expect(s.alarmVoice.clip.id, 'builtin:beep');
    expect(s.hasRingVoice, isTrue);
    final v = s.takeRingVoice()!;
    expect(v.clip.id, 'r1');
    expect(v.from?.name, 'さき');
    expect(s.hasRingVoice, isFalse);
  });

  test('「あと5分」の間に声が届いたら、待たずにすぐ鳴る', () async {
    final (b, s) = await setup();
    s.armAlarm();
    s.snooze();
    expect(s.snoozeUntil, isNotNull);
    expect(s.alarmTarget!.isAfter(now), isTrue);
    b.voicesCtrl.add([RemoteVoice(from: 'u2', clipId: 'r1', at: now)]);
    await Future<void>.delayed(Duration.zero);
    expect(s.alarmTarget, now);
  });

  test('起きる時刻から3時間を過ぎたら「寝坊中」ではなく「記録なし」', () {
    expect(notAwakeStatus(6 * 60, 7 * 60), WakeStatus.beforeAlarm);
    expect(notAwakeStatus(7 * 60, 7 * 60), WakeStatus.sleeping);
    expect(notAwakeStatus(9 * 60 + 59, 7 * 60), WakeStatus.sleeping);
    expect(notAwakeStatus(10 * 60, 7 * 60), WakeStatus.noRecord);
    expect(notAwakeStatus(15 * 60, 7 * 60), WakeStatus.noRecord);
  });

  test('開いたときに、24時間より前の声を片づける。送った録音はライブラリに出さない', () async {
    final (b, s) = await setup();
    expect(b.cleanups, [const Duration(hours: 24)]);
    final other = s.members.firstWhere((m) => m.id != s.me.id);
    s.sendNewRecording(other.id, seconds: 2);
    expect(s.clips.any((c) => c.title.endsWith(AppState.sentSuffix)), isTrue);
    expect(s.libraryClips.any((c) => c.title.endsWith(AppState.sentSuffix)), isFalse);
    s.saveRecording(title: '${other.name}さんへ送った声', seconds: 2);
    expect(s.libraryClips.any((c) => c.title == '${other.name}さんへ送った声'), isTrue);
  });

  test('「声のメッセージを流す」をオフにすると、届いた声は流さず、お知らせだけ出る', () async {
    final voice = FakeVoiceIO();
    final b = FakeBackend();
    final s = AppState.live(b, now: now, voice: voice);
    b.membersCtrl.add([
      const RemoteMember(id: 'u1', name: 'てつや', plannedMinute: 430),
      const RemoteMember(id: 'u2', name: 'さき', plannedMinute: 430),
    ]);
    final arrived = <String>[];
    s.incomingVoice.listen(arrived.add);
    b.voicesCtrl.add(const []);
    b.clipsCtrl.add(const []);
    await Future<void>.delayed(Duration.zero);

    s.setPlayVoices(false);
    await Future<void>.delayed(Duration.zero);
    expect(b.calls, contains('playVoices false'));
    final fresh = wavFromPcm16(Uint8List(40));
    b.voicesCtrl.add([RemoteVoice(from: 'u2', clipId: 'new', at: now.add(const Duration(minutes: 1)))]);
    b.clipsCtrl.add([VoiceClip(id: 'new', title: 'b', seconds: 2, by: '', audio: fresh, ownerId: 'u2', remote: true)]);
    await Future<void>.delayed(Duration.zero);
    expect(voice.lastPlayed, isNull);
    expect(arrived, ['u2']);
  });

  test('トランシーバーの声を流すかはグループごと。このグループでオフなら流れない', () async {
    final voice = FakeVoiceIO();
    final b = FakeBackend();
    final s = AppState.live(b, now: now, voice: voice);
    b.membersCtrl.add([const RemoteMember(id: 'u1', name: 'てつや', plannedMinute: 430)]);
    b.talksCtrl.add(const []);
    await Future<void>.delayed(Duration.zero);

    // ほかのグループ（g2）だけオフ：このグループでは流れる
    b.settingsCtrl.add(const MySettings(alarmGroupId: 'g1', mutedTalks: {'g2'}));
    await Future<void>.delayed(Duration.zero);
    expect(s.playTalks, isTrue);

    // このグループ（g1）をオフ
    b.settingsCtrl.add(const MySettings(alarmGroupId: 'g1', mutedTalks: {'g1'}));
    await Future<void>.delayed(Duration.zero);
    expect(s.playTalks, isFalse);
    final hers = wavFromPcm16(Uint8List(30));
    b.talksCtrl.add([Talk(id: 't1', from: 'u2', seconds: 1, at: now, audio: hers)]);
    await Future<void>.delayed(Duration.zero);
    expect(voice.lastPlayed, isNull);
    expect(s.talks.length, 1);

    // オンに戻すと、次からは流れる
    b.settingsCtrl.add(const MySettings(alarmGroupId: 'g1'));
    final next = wavFromPcm16(Uint8List(20));
    b.talksCtrl.add([
      Talk(id: 't1', from: 'u2', seconds: 1, at: now, audio: hers),
      Talk(id: 't2', from: 'u2', seconds: 1, at: now, audio: next),
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(voice.lastPlayed, same(next));
  });

  test('録音で届いたトランシーバーの声は、1人分を最後まで流してから次の人を流す', () async {
    final voice = FakeVoiceIO();
    final b = FakeBackend();
    final s = AppState.live(b, now: now, voice: voice);
    b.membersCtrl.add([const RemoteMember(id: 'u1', name: 'てつや', plannedMinute: 430)]);
    b.talksCtrl.add(const []);
    await Future<void>.delayed(Duration.zero);

    const tenth = voiceSampleRate ~/ 10 * 2; // 16bit：これで0.1秒
    final first = wavFromPcm16(Uint8List(tenth * 2)); // 0.2秒（流し終わって次まで0.6秒）
    final second = wavFromPcm16(Uint8List(tenth));
    b.talksCtrl.add([
      Talk(id: 'a', from: 'u2', seconds: 1, at: now, audio: first),
      Talk(id: 'b', from: 'u3', seconds: 1, at: now, audio: second),
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(voice.lastPlayed, same(first));
    expect(s.queuedVoices, 2);

    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(voice.lastPlayed, same(first), reason: '1人目の途中では、次の人を流さない');

    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(voice.lastPlayed, same(second));
    await Future<void>.delayed(const Duration(milliseconds: 700));
    expect(s.queuedVoices, 0);
  });


  test('アラームはグループごとのスイッチ。オンにできるのは1つだけで、ほかのグループがオンならこちらは鳴らない', () async {
    final b = FakeBackend()..initialSettings = const MySettings(alarmGroupId: 'g2');
    final s = AppState.live(b, now: now, voice: FakeVoiceIO()); // 今は7:12
    b.membersCtrl.add([const RemoteMember(id: 'u1', name: 'てつや', plannedMinute: 7 * 60 + 30)]);
    await Future<void>.delayed(Duration.zero);
    expect(s.alarmOn, isFalse);
    expect(s.alarmOnElsewhere, isTrue);

    s.armAlarm();
    s.debugNow = DateTime(2026, 12, 20, 7, 30, 10);
    expect(s.alarmDue, isFalse, reason: 'ほかのグループのアラームがオンなので鳴らない');

    // こちらをオンにすると、ほかのグループはオフになる（設定は1つだけ）
    s.setAlarmOn(true);
    expect(b.calls, contains('alarmGroup g1'));
    expect(s.alarmOn, isTrue);
    expect(s.alarmOnElsewhere, isFalse);
    expect(s.alarmDue, isTrue);

    // オフにすると、どのグループも鳴らない
    s.setAlarmOn(false);
    expect(b.calls.last, 'alarmGroup null');
    expect(s.alarmOn, isFalse);
    expect(s.alarmOnElsewhere, isFalse);
  });

  test('ほかのグループのアラームがオンなら、iPhoneの端末のアラームはこのグループでは入れ直さない', () async {
    final b = FakeBackend()..initialSettings = const MySettings(alarmGroupId: 'g2');
    final alarm = FakeNativeAlarm();
    final s = AppState.live(b, now: now, voice: FakeVoiceIO(), nativeAlarm: alarm);
    b.membersCtrl.add([const RemoteMember(id: 'u1', name: 'てつや', plannedMinute: 430)]);
    await Future<void>.delayed(Duration.zero);
    expect(alarm.calls, isEmpty);

    s.setAlarmOn(true);
    expect(alarm.calls.single, startsWith('schedule 430 '));
  });

  Future<(FakeBackend, AppState, FakeNativeAlarm, List<String>)> exitSetup({String alarmGroup = 'g1'}) async {
    final b = FakeBackend()..initialSettings = MySettings(alarmGroupId: alarmGroup);
    final alarm = FakeNativeAlarm();
    final closed = <String>[];
    final s = AppState.live(b, now: now, voice: FakeVoiceIO(), nativeAlarm: alarm)
      ..groups = GroupActions(showList: () {}, onClosed: closed.add);
    addTearDown(s.dispose);
    b.membersCtrl.add([
      const RemoteMember(id: 'u1', name: 'てつや', plannedMinute: 430),
      const RemoteMember(id: 'u2', name: 'みお', plannedMinute: 430),
    ]);
    await Future<void>.delayed(Duration.zero);
    return (b, s, alarm, closed);
  }

  test('グループを抜けると、端末のアラームを消して、お知らせは1回だけ出して一覧に戻る', () async {
    final (b, s, alarm, closed) = await exitSetup();
    expect(await s.leaveGroup(), isNull);
    await Future<void>.delayed(Duration.zero);
    expect(b.calls, contains('leave てつや'));
    expect(alarm.calls.last, 'cancel');
    expect(closed, ['「朝活」を抜けました']);
  });

  test('ほかのグループのアラームがオンなら、抜けても端末のアラームは消さない', () async {
    final (_, s, alarm, closed) = await exitSetup(alarmGroup: 'g2');
    await s.leaveGroup();
    expect(alarm.calls, isEmpty);
    expect(closed, hasLength(1));
  });

  test('抜けられなかったら、そのまま残って理由を返す', () async {
    final (b, s, alarm, closed) = await exitSetup();
    b.failExit = true;
    expect(await s.leaveGroup(), contains('うまくいきませんでした'));
    expect(closed, isEmpty);
    expect(alarm.calls, isNot(contains('cancel')));
  });

  test('ほかの人がグループを削除したら、一覧に戻る', () async {
    final (b, _, alarm, closed) = await exitSetup();
    b.ownerCtrl.add(null);
    await Future<void>.delayed(Duration.zero);
    expect(closed.single, contains('朝活'));
    expect(alarm.calls.last, 'cancel');
  });

  testWidgets('削除のボタンは作った人にだけ出て、確かめてから削除する', (tester) async {
    final b = FakeBackend();
    final s = AppState.live(b, now: now, voice: FakeVoiceIO());
    await tester.pumpWidget(
      AppScope(
        state: s,
        child: const MaterialApp(home: Scaffold(body: GroupExitButtons())),
      ),
    );
    b.membersCtrl.add([
      const RemoteMember(id: 'u1', name: 'てつや', plannedMinute: 430),
      const RemoteMember(id: 'u2', name: 'みお', plannedMinute: 430),
    ]);
    b.ownerCtrl.add('u2');
    await tester.pump();
    await tester.pump();
    expect(find.text('グループを抜ける'), findsOneWidget);
    expect(find.text('グループを削除する'), findsNothing);

    b.ownerCtrl.add('u1');
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('グループを削除する'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('やめる'));
    await tester.pumpAndSettle();
    expect(b.calls, isNot(contains('delete')));

    await tester.tap(find.text('グループを削除する'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('削除する'));
    await tester.pumpAndSettle();
    expect(b.calls, contains('delete'));
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });

  test('ブロックすると、その人のチャットと声が消え、解除すると戻る。保存できなければ元のまま', () async {
    final (b, s) = await setup();
    b.messagesCtrl.add([
      ChatMessage(id: 'm1', kind: ChatKind.text, text: 'いやな文', from: 'u2'),
      ChatMessage(id: 'm2', kind: ChatKind.text, text: 'おはよう', from: 'u3'),
      ChatMessage(id: 'm3', kind: ChatKind.system, text: 'さきさんが6:50に起きました', from: 'u2'),
    ]);
    b.clipsCtrl.add([VoiceClip(id: 'c1', title: '声', seconds: 1, by: '', audio: Uint8List(10), ownerId: 'u2', remote: true)]);
    b.voicesCtrl.add([RemoteVoice(id: 'v1', from: 'u2', to: 'u1', clipId: 'c1', at: now)]);
    await Future<void>.delayed(Duration.zero);
    expect(s.voicesForMe, hasLength(1));
    b.failSafety = true;
    expect(await s.block('u2', 'さき'), contains('保存できませんでした'));
    expect(s.isBlocked('u2'), isFalse);
    expect(s.chat, hasLength(3));
    b.failSafety = false;
    expect(await s.block('u2', 'さき'), isNull);
    expect(b.calls.last, 'block u2 さき');
    expect(s.chat.map((m) => m.id), ['m2', 'm3']);
    expect(s.voicesForMe, isEmpty);
    // ブロック中に新しく届いても、お知らせも未読も出ない
    b.messagesCtrl.add([...s.chat, ChatMessage(id: 'm4', kind: ChatKind.text, text: 'ねえ', from: 'u2')]);
    await Future<void>.delayed(Duration.zero);
    expect(s.unreadChat, 0);
    expect(await s.unblock('u2'), isNull);
    expect(s.chat.map((m) => m.id), contains('m4'));
  });

  testWidgets('チャットの「…」から理由を選んで通報でき、そのメッセージは消える。送れなければ残る', (tester) async {
    final b = FakeBackend();
    final s = AppState.live(b, now: now, voice: FakeVoiceIO());
    addTearDown(s.dispose);
    await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: AppScope(state: s, child: const ChatScreen())));
    b.membersCtrl.add([
      const RemoteMember(id: 'u1', name: 'てつや', plannedMinute: 430),
      const RemoteMember(id: 'u2', name: 'さき', plannedMinute: 420),
    ]);
    b.messagesCtrl.add([
      ChatMessage(id: 'm1', kind: ChatKind.text, text: 'いやな文', from: 'u2'),
      ChatMessage(id: 'm2', kind: ChatKind.text, text: '自分の文', from: 'u1'),
    ]);
    await tester.pumpAndSettle();
    expect(find.byType(SafetyMenu), findsOneWidget, reason: '自分のメッセージには出ない');
    Future<void> report() async {
      await tester.tap(find.byType(SafetyMenu));
      await tester.pumpAndSettle();
      await tester.tap(find.text('このメッセージを通報する'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('いやがらせ・悪口'));
      await tester.pumpAndSettle();
    }

    b.failSafety = true;
    await report();
    expect(find.textContaining('通報を送れませんでした'), findsOneWidget);
    expect(find.text('いやな文'), findsOneWidget);
    b.failSafety = false;
    await report();
    expect(b.calls.last, 'reportMember u2 harassment m1');
    expect(find.text('いやな文'), findsNothing);
    expect(find.textContaining('通報しました'), findsOneWidget);
  });

  testWidgets('アカウントの削除は、確かめてから動く。失敗したら理由が出て、もう一度押せる', (tester) async {
    var count = 0;
    var fail = true;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          body: AccountDeleteButton(
            delete: () async {
              count++;
              if (fail) throw StateError('offline');
            },
          ),
        ),
      ),
    );
    Future<void> press(String answer) async {
      await tester.tap(find.text('アカウントを削除する'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(answer));
      await tester.pumpAndSettle();
    }

    await press('やめる');
    expect(count, 0);
    await press('削除する');
    expect(count, 1);
    expect(find.textContaining('削除できませんでした'), findsOneWidget);
    fail = false;
    await press('削除する');
    expect(count, 2);
  });
}
