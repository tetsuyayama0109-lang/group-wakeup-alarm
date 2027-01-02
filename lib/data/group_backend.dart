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
    this.groupWakeSeen = 0,
  });

  final String id;
  final String name;
  final int plannedMinute;
  final DateTime? wokeAt;
  final int voicesReceived;

  /// この人が最後に合わせた「みんなの起きる時刻」の版（設定された時刻のミリ秒）。
  final int groupWakeSeen;
}

/// その人の設定（どの端末でも同じ）。users/{uid} に置く。
class MySettings {
  const MySettings({this.mutedVoices = const {}, this.mutedTalks = const {}, this.alarmGroupId});

  /// 届いた「声のメッセージ」を自動で流さないグループ。
  final Set<String> mutedVoices;

  /// トランシーバーの声を流さないグループ。
  final Set<String> mutedTalks;

  /// アラームがオンのグループ（オンにできるのは1つだけ）。null はどのグループもオフ。
  final String? alarmGroupId;
}

/// グループ一覧に出す、1つのグループのようす。
class GroupSummary {
  const GroupSummary({
    required this.id,
    required this.name,
    required this.memberCount,
    required this.wokeToday,
    required this.myMinute,
  });

  final String id;
  final String name;
  final int memberCount;

  /// 今朝起きた人数。
  final int wokeToday;

  /// このグループでの自分の起きる時刻（0:00からの分）。
  final int? myMinute;
}

/// グループ共通の起きる時刻。
class GroupWake {
  const GroupWake({required this.minute, required this.byName, required this.version});

  final int minute;
  final String byName;

  /// 設定された時刻（ミリ秒）。変わったら新しい設定。
  final int version;
}

/// グループのデータの出し入れ。本番はFirestore、テストでは偽物を使う。
abstract class GroupBackend {
  String get uid;
  String get groupId;
  String get groupName;
  String get inviteCode;

  Stream<List<RemoteMember>> members();
  Stream<List<ChatMessage>> messages();

  /// メンバーが自分で決めたアイコン（メンバーのIDごと）。
  Stream<Map<String, MemberIcon>> icons();

  /// 自分のアイコンを変える（入っているグループ全部）。null なら文字のアイコンに戻す。
  Future<void> setIcon(MemberIcon? icon);

  Future<void> markAwake(DateTime at);
  /// チャットに送る。声のメッセージは [audio]（WAV）をつける。
  Future<void> addMessage(ChatKind kind, String text, {Uint8List? audio});
  Future<void> addVoiceTo(String memberId);

  /// 「ご意見・こまったこと」を作った人に送る。
  Future<void> sendFeedback(String text);

  /// グループのライブラリ（みんなの録音）。
  Stream<List<VoiceClip>> clips();

  /// グループの目覚まし音に選ばれている録音。未設定なら null。
  Stream<String?> groupClipId();

  /// 今日自分あてに届いた声の録音ID。新しい順。
  Stream<List<RemoteVoice>> voicesToMe();

  /// 自分が送った声（今日の分）。相手が聞いたかを見る。
  Stream<List<RemoteVoice>> voicesFromMe();

  /// 届いた声を聞いた、と送った人に知らせる。
  Future<void> markVoiceHeard(String voiceId);

  /// 録音をライブラリに保存し、そのIDを返す。
  Future<String> addClip(String title, int seconds, Uint8List audio);

  /// 録音を相手に送る（相手の「声N件」も増やす）。
  Future<void> sendVoice(String memberId, String clipId);

  /// 24時間より前の、声を送った記録・トランシーバーの録音・自分が送った声の録音を消す。
  /// 無料プランでは自動で消す仕組み（サーバーの定期実行）が使えないので、アプリを開いたときに消す。
  Future<void> cleanupOld(Duration keep);

  Future<void> setGroupClip(String clipId);

  /// トランシーバーの声（最近のもの、古い順）。
  Stream<List<Talk>> talks();

  /// トランシーバーで話した声を、グループ全員に送る。
  Future<void> sendTalk(Uint8List audio, int seconds);

  /// 自分あて・自分から送った、個人あてのトランシーバーの声（最近1時間、古い順）。
  Stream<List<Talk>> directTalks();

  /// 1人にだけトランシーバーの声を送る。
  Future<void> sendDirectTalk(String to, Uint8List audio, int seconds);

  /// 個人あての声を1つ読み込む（ロック中に届いたとき）。
  Future<Talk?> directTalk(String id);

  /// トランシーバーの声を1件読む（iPhoneのロック中に届いたときに使う）。
  Future<Talk?> talk(String id);

  /// 「声を送る」で届いた声を1件、録音ごと読む（iPhoneのロック中に届いたときに使う）。
  Future<Talk?> voiceTalk(String id);

  /// iPhoneのトランシーバー通知の宛先を保存する。
  Future<void> savePttToken(String token);

  /// グループ共通の起きる時刻。未設定なら null。
  Stream<GroupWake?> groupWake();

  /// グループ共通の起きる時刻を決める。
  Future<void> setGroupWake(int minute, String byName);

  /// 自分の起きる時刻を、みんなの時刻（version の版）に合わせたことを記録する。
  Future<void> applyGroupWake(int minute, int version);

  /// 自分の起きる時刻を変える。
  Future<void> setPlannedMinute(int minute);

  /// 起きた記録を残す（1日1回）。カレンダーとランキングに使う。
  Future<void> logWake(DateTime at, int plannedMinute);

  /// 直近の起きた記録（みんなの分）。
  Stream<List<WakeLog>> wakeLogs();

  // ---- せかいの朝クラブ（アプリを使う全員のオープンチャット） ----

  /// その時間帯の部屋の新しい投稿（古い順）。
  Stream<List<WorldPost>> worldPosts(int hour);

  /// 文字か声を投稿する。
  Future<void> postWorld(int hour, String name, {String text = '', Uint8List? audio, int seconds = 0});

  /// 自分の投稿を消す。
  Future<void> deleteWorldPost(int hour, String postId);

  /// 運営に通報する。
  Future<void> reportWorldPost(int hour, String postId, String postUid);

  /// グループの人やチャットを、運営に通報する。
  Future<void> reportMember(String targetUid, ReportReason reason, {String? messageId});

  /// ブロックした人（ユーザーIDと、ブロックしたときの名前）。その人からの声や電話はサーバーが止める。
  Stream<Map<String, String>> blockedUsers();
  Future<void> blockUser(String uid, String name);
  Future<void> unblockUser(String uid);

  /// せかいの朝クラブのルールに同意したか。
  Stream<bool> worldRulesAgreed();
  Future<void> agreeWorldRules();

  /// 声の受け取りとアラームの設定。
  Stream<MySettings> mySettings();

  /// このグループの声のメッセージ・トランシーバーの声を流すか。
  Future<void> setPlayVoices(bool on);
  Future<void> setPlayTalks(bool on);

  /// アラームをオンにするグループ。null ならどのグループもオフ。
  Future<void> setAlarmGroup(String? groupId);

  /// グループを削除できる人（作った人。抜けたら次に入った人）。グループがなくなった・自分が外れたら null。
  Stream<String?> groupOwner();

  /// グループを抜ける。最後の1人なら、グループごと削除する。
  Future<void> leaveGroup(String myName);

  /// グループを全員分まとめて削除する（作った人だけ）。
  Future<void> deleteGroup();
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
/// トランシーバーで話した声（グループ全員に届く）。
class Talk {
  const Talk({required this.id, required this.from, required this.seconds, required this.at, this.audio, this.to});

  final String id;
  final String from;

  /// 個人あてのときの相手。グループ全員あてなら null。
  final String? to;
  final int seconds;
  final DateTime at;
  final Uint8List? audio;
}

class RemoteVoice {
  const RemoteVoice({this.id = '', required this.from, this.to = '', required this.clipId, required this.at, this.heardAt});

  final String id;
  final String from;
  final String to;
  final String clipId;
  final DateTime at;

  /// 受け取った人が聞いた時刻。まだなら null。
  final DateTime? heardAt;
}
