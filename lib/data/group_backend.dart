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
}
