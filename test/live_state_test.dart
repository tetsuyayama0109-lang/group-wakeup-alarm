import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:group_wakeup/audio/voice_io.dart';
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

  final clipsCtrl = StreamController<List<VoiceClip>>.broadcast();
  final groupClipCtrl = StreamController<String?>.broadcast();
  final voicesCtrl = StreamController<List<RemoteVoice>>.broadcast();

  @override
  Stream<List<VoiceClip>> clips() => clipsCtrl.stream;
  @override
  Stream<String?> groupClipId() => groupClipCtrl.stream;
  @override
  Stream<List<RemoteVoice>> voicesToMe() => voicesCtrl.stream;
  @override
  Future<String> addClip(String title, int seconds, Uint8List audio) async {
    calls.add('clip $title $seconds');
    return 'r1';
  }

  @override
  Future<void> sendVoice(String memberId, String clipId) async => calls.add('send $memberId $clipId');
  @override
  Future<void> setGroupClip(String clipId) async => calls.add('group $clipId');
  @override
  Future<void> setPlannedMinute(int minute) async => calls.add('plan $minute');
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
    expect(s.alarmVoice.clip.id, 'r9');
    expect(s.alarmVoice.from?.name, 'さき');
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
}
