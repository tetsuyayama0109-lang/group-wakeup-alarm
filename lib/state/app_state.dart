import 'package:flutter/widgets.dart';

import 'models.dart';

/// アプリ全体の状態。いまは仮データで動き、あとでFirebaseにつなぐ。
class AppState extends ChangeNotifier {
  AppState({DateTime? now}) : now = now ?? DateTime(2026, 12, 20, 7, 12) {
    _seed();
  }

  final DateTime now;
  static const meId = 'me';
  final String groupName = '朝活チーム';

  final List<Member> members = [];
  final List<VoiceClip> clips = [];
  final List<ChatMessage> chat = [];
  final List<WorldVoice> _worldVoices = [];
  final Set<String> _hiddenWorld = {};
  final Set<String> _thankedWorld = {};

  late String groupClipId;
  bool worldWakeEnabled = false;
  int worldHour = 6;
  int _clipSeq = 0;

  int get nowMinute => now.hour * 60 + now.minute;
  Member get me => members.firstWhere((m) => m.id == meId);
  List<Member> get others => members.where((m) => m.id != meId).toList();
  VoiceClip get groupClip => clips.firstWhere((c) => c.id == groupClipId);
  int get awakeCount => members.where((m) => m.status == WakeStatus.awake).length;

  Member member(String id) => members.firstWhere((m) => m.id == id);
  VoiceClip clip(String id) => clips.firstWhere((c) => c.id == id);

  void _seed() {
    members.addAll([
      Member(id: meId, name: 'あなた', plannedMinute: 430, status: WakeStatus.sleeping),
      Member(id: 'yuto', name: 'ゆうと', plannedMinute: 390, status: WakeStatus.awake, wokeMinute: 388),
      Member(id: 'saki', name: 'さき', plannedMinute: 420, status: WakeStatus.sleeping),
      Member(id: 'ken', name: 'けん', plannedMinute: 420, status: WakeStatus.sleeping),
      Member(id: 'mio', name: 'みお', plannedMinute: 465),
    ]);
    clips.addAll([
      VoiceClip(id: 'c1', title: 'おはよう！起きて〜', seconds: 6, by: 'あなた'),
      VoiceClip(id: 'c2', title: '遅刻するぞー！', seconds: 8, by: 'あなた'),
      VoiceClip(id: 'c3', title: '朝ごはんできてるよ', seconds: 5, by: 'あなた'),
    ]);
    _clipSeq = clips.length;
    groupClipId = 'c1';
    chat.addAll([
      ChatMessage(kind: ChatKind.text, from: 'saki', text: '明日7時ね、起こしてー', minute: 23 * 60 + 40),
      ChatMessage(kind: ChatKind.text, from: meId, text: 'まかせて', minute: 23 * 60 + 41),
      ChatMessage(kind: ChatKind.system, text: 'ゆうとさんが6:28に起きました（一番乗り）'),
      ChatMessage(kind: ChatKind.voice, from: 'yuto', text: '0:08', minute: 390),
      ChatMessage(kind: ChatKind.text, from: 'yuto', text: 'みんなおはよう！さきとけんまだ寝てる？', minute: 391),
    ]);
    _worldVoices.addAll([
      WorldVoice(id: 'w1', name: 'Ana', country: 'ブラジル', minuteInHour: 6, seconds: 7, caption: '「おはよう！今日もいい一日にしよう」'),
      WorldVoice(id: 'w2', name: 'Jonas', country: 'ドイツ', minuteInHour: 22, seconds: 5, caption: '「起きて！コーヒーが待ってるよ」'),
      WorldVoice(id: 'w3', name: 'Mei', country: '台湾', minuteInHour: 41, seconds: 9, caption: '「おはよう、一緒にがんばろう」'),
      WorldVoice(id: 'w4', name: 'Liam', country: 'カナダ', minuteInHour: 48, seconds: 6, caption: '「グッドモーニング！」'),
    ]);
  }

  // ---- 声を送る ----

  /// 新しく録音した声を送る。ライブラリにも保存する。
  VoiceClip sendNewRecording(String memberId, {int seconds = 8}) {
    final target = member(memberId);
    final clip = _addClip('${target.name}さんへの録音', seconds);
    _deliver(target, clip);
    return clip;
  }

  /// 送らずにライブラリへ保存する。タイトルが空なら「新しい録音 N」。
  VoiceClip saveRecording({String title = '', int seconds = 8}) {
    final t = title.trim();
    final clip = _addClip(t.isEmpty ? '新しい録音 ${_clipSeq + 1}' : t, seconds);
    notifyListeners();
    return clip;
  }

  VoiceClip _addClip(String title, int seconds) {
    final clip = VoiceClip(id: 'c${++_clipSeq}', title: title, seconds: seconds, by: me.name);
    clips.add(clip);
    return clip;
  }

  /// ライブラリの声を送る。
  void sendClip(String memberId, String clipId) => _deliver(member(memberId), clip(clipId));

  void _deliver(Member target, VoiceClip clip) {
    target.voicesReceived++;
    notifyListeners();
  }

  void setGroupClip(String clipId) {
    groupClipId = clip(clipId).id;
    notifyListeners();
  }

  // ---- 起床 ----

  void wakeUp() {
    if (me.status == WakeStatus.awake) return;
    me
      ..status = WakeStatus.awake
      ..wokeMinute = nowMinute;
    chat.add(ChatMessage(kind: ChatKind.system, text: '${me.name}が${formatMinute(nowMinute)}に起きました'));
    notifyListeners();
  }

  void snooze() {
    chat.add(ChatMessage(kind: ChatKind.system, text: '${me.name}が「あと5分」を押しました'));
    notifyListeners();
  }

  // ---- 記録 ----

  /// 指定日の起床順。今日は実際の状態、過去は仮の履歴。未来は空。
  List<WakeRecord> wakeOrder(DateTime day) {
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(day.year, day.month, day.day);
    if (d.isAfter(today)) return const [];
    final List<WakeRecord> rows;
    if (d == today) {
      rows = [
        for (final m in members)
          WakeRecord(
            name: m.name,
            minute: m.wokeMinute,
            late: m.wokeMinute != null && m.wokeMinute! > m.plannedMinute + 10,
          ),
      ];
    } else {
      rows = [
        for (var i = 0; i < members.length; i++)
          () {
            final off = ((d.day * 37 + d.month * 11 + i * 53) % 50) - 25;
            return WakeRecord(name: members[i].name, minute: members[i].plannedMinute + off, late: off > 10);
          }(),
      ];
    }
    rows.sort((a, b) {
      if (a.minute == null) return b.minute == null ? 0 : 1;
      if (b.minute == null) return -1;
      return a.minute!.compareTo(b.minute!);
    });
    return rows;
  }

  /// 自分がその日に寝坊したか。記録がなければ null。
  bool? meLateOn(DateTime day) {
    final rec = wakeOrder(day).where((r) => r.name == me.name && r.minute != null);
    return rec.isEmpty ? null : rec.first.late;
  }

  /// 直近7日間（今日を含む）の一番乗り回数。
  Map<String, int> firstPlaceCounts() {
    final counts = {for (final m in members) m.name: 0};
    for (var i = 0; i < 7; i++) {
      final order = wakeOrder(now.subtract(Duration(days: i)));
      if (order.isNotEmpty && order.first.minute != null) {
        counts[order.first.name] = counts[order.first.name]! + 1;
      }
    }
    return counts;
  }

  // ---- チャット ----

  void sendChatText(String text) {
    final t = text.trim();
    if (t.isEmpty) return;
    chat.add(ChatMessage(kind: ChatKind.text, from: meId, text: t, minute: nowMinute));
    notifyListeners();
  }

  void sendChatVoice({int seconds = 5}) {
    chat.add(
      ChatMessage(kind: ChatKind.voice, from: meId, text: '0:${seconds.toString().padLeft(2, '0')}', minute: nowMinute),
    );
    notifyListeners();
  }

  // ---- せかいの朝クラブ ----

  List<WorldVoice> get worldVoices => _worldVoices.where((v) => !_hiddenWorld.contains(v.id)).toList();
  bool thanked(String id) => _thankedWorld.contains(id);

  void setWorldHour(int hour) {
    worldHour = hour;
    notifyListeners();
  }

  void toggleWorldWake() {
    worldWakeEnabled = !worldWakeEnabled;
    notifyListeners();
  }

  void thankWorld(String id) {
    _thankedWorld.add(id);
    notifyListeners();
  }

  /// 通報。運営の確認が終わるまで表示しない。
  void reportWorld(String id) {
    _hiddenWorld.add(id);
    notifyListeners();
  }

  /// ブロック。いまは仮データなので通報と同じく非表示にする。
  void blockWorld(String id) {
    _hiddenWorld.add(id);
    notifyListeners();
  }
}

/// 画面ツリーにAppStateを渡す。
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
