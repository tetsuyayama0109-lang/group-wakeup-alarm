import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:group_wakeup/data/group_backend.dart';
import 'package:group_wakeup/state/app_state.dart';
import 'package:group_wakeup/state/models.dart';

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

  @override
  Future<void> markAwake(DateTime at) async => calls.add('awake ${at.hour}:${at.minute}');
  @override
  Future<void> addMessage(ChatKind kind, String text) async => calls.add('msg ${kind.name} $text');
  @override
  Future<void> addVoiceTo(String memberId) async => calls.add('voice $memberId');
}

void main() {
  final now = DateTime(2026, 12, 20, 7, 12);

  Future<(FakeBackend, AppState)> setup() async {
    final b = FakeBackend();
    final s = AppState.live(b, now: now);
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

  test('起きた・チャット・声を送る操作はサーバーに送られる', () async {
    final (b, s) = await setup();
    s.wakeUp();
    s.sendChatText(' おはよう ');
    s.sendClip('u3', 'c1');
    await Future<void>.delayed(Duration.zero);
    expect(b.calls, ['awake 7:12', 'msg system てつやさんが7:12に起きました', 'msg text おはよう', 'voice u3']);
  });

  test('チャットはサーバーから届いたものがそのまま一覧になる', () async {
    final (b, s) = await setup();
    b.messagesCtrl.add([ChatMessage(kind: ChatKind.text, text: 'やあ', from: 'u2', minute: 400)]);
    await Future<void>.delayed(Duration.zero);
    expect(s.chat.single.text, 'やあ');
  });
}
