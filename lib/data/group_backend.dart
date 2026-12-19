import 'dart:typed_data';

import '../state/models.dart';

/// サーバー側から見たメンバー。起床状態はアプリ側で時刻から決める。
class RemoteMember {
  const RemoteMember({
    required this.id,
    required this.name,
    required this.plannedMinute,
    this.wokeAt,
    this.voicesReceived = 0,
  });

  final String id;
  final String name;
  final int plannedMinute;
  final DateTime? wokeAt;
  final int voicesReceived;
}

/// グループのデータの出し入れ。本番はFirestore、テストでは偽物を使う。
abstract class GroupBackend {
  String get uid;
  String get groupId;
  String get groupName;
  String get inviteCode;

  Stream<List<RemoteMember>> members();
  Stream<List<ChatMessage>> messages();

  Future<void> markAwake(DateTime at);
  Future<void> addMessage(ChatKind kind, String text);
  Future<void> addVoiceTo(String memberId);

  /// グループのライブラリ（みんなの録音）。
  Stream<List<VoiceClip>> clips();

  /// グループの目覚まし音に選ばれている録音。未設定なら null。
  Stream<String?> groupClipId();

  /// 今日自分あてに届いた声の録音ID。新しい順。
  Stream<List<RemoteVoice>> voicesToMe();

  /// 録音をライブラリに保存し、そのIDを返す。
  Future<String> addClip(String title, int seconds, Uint8List audio);

  /// 録音を相手に送る（相手の「声N件」も増やす）。
  Future<void> sendVoice(String memberId, String clipId);

  Future<void> setGroupClip(String clipId);

  /// 自分の起きる時刻を変える。
  Future<void> setPlannedMinute(int minute);

  /// 起きた記録を残す（1日1回）。カレンダーとランキングに使う。
  Future<void> logWake(DateTime at, int plannedMinute);

  /// 直近の起きた記録（みんなの分）。
  Stream<List<WakeLog>> wakeLogs();
}

/// 1日1回の「起きた」記録。
class WakeLog {
  const WakeLog({required this.uid, required this.day, required this.minute, required this.planned});

  final String uid;

  /// 'yyyy-MM-dd'
  final String day;
  final int minute;
  final int planned;
}

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// 自分あてに届いた声。
class RemoteVoice {
  const RemoteVoice({required this.from, required this.clipId, required this.at});

  final String from;
  final String clipId;
  final DateTime at;
}
