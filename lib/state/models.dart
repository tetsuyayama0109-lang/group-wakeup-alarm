import 'dart:typed_data';

import 'package:flutter/widgets.dart';

/// 起床ステータス。
/// 起きた / 寝坊中（起きる時刻から3時間まで） / 起きる時刻の前 / 今日は記録なし（3時間を過ぎた）
enum WakeStatus { awake, sleeping, beforeAlarm, noRecord }

/// 起きる時刻を過ぎてから、この分数のあいだだけ「寝坊中」と出す。過ぎたら「今日は記録なし」。
const lateWindowMinutes = 180;

/// 1回の「朝」は、起きる時刻の4時間前から始まる（次の日の同じ時刻まで）。
/// 夜や夜中に押した「起きた！」は、次の朝には残らない。
const morningStartsHoursBefore = 4;

/// [now] がふくまれる「朝」の始まり。
DateTime morningStart(DateTime now, int plannedMinute) {
  var s = DateTime(now.year, now.month, now.day, plannedMinute ~/ 60, plannedMinute % 60)
      .subtract(const Duration(hours: morningStartsHoursBefore));
  if (s.isAfter(now)) s = s.subtract(const Duration(days: 1));
  return s;
}

/// [wokeAt] の「起きた！」が、今の朝の分か。
bool wokeThisMorning(DateTime? wokeAt, DateTime now, int plannedMinute) =>
    wokeAt != null && !wokeAt.isBefore(morningStart(now, plannedMinute));

/// まだ起きていない人の状態。
WakeStatus notAwakeStatus(int nowMinute, int plannedMinute) {
  if (nowMinute < plannedMinute) return WakeStatus.beforeAlarm;
  if (nowMinute < plannedMinute + lateWindowMinutes) return WakeStatus.sleeping;
  return WakeStatus.noRecord;
}

/// 人が自分で決めたアイコン。写真か、絵（[symbol]）と色のどちらか。
class MemberIcon {
  const MemberIcon({this.photo, this.symbol, this.color = 0});

  /// 正方形の小さなJPEG。
  final Uint8List? photo;

  /// 絵の名前（widgets/common.dart の iconSymbols）。
  final String? symbol;

  /// 絵のうしろの色（theme.dart の coverColors の番号）。
  final int color;
}

/// グループのメンバー。
class Member {
  Member({
    required this.id,
    required this.name,
    required this.plannedMinute,
    this.status = WakeStatus.beforeAlarm,
    this.wokeMinute,
    this.voicesReceived = 0,
    this.icon,
  });

  final String id;
  final String name;

  /// 起床予定時刻（0:00からの分）。
  int plannedMinute;
  WakeStatus status;

  /// 起きた時刻（0:00からの分）。まだなら null。
  int? wokeMinute;
  int voicesReceived;

  /// 自分で決めたアイコン。なければ null（名前の1文字目を出す）。
  MemberIcon? icon;

  String get initial => name.characters.first;
}

/// 録音ライブラリの1件。
class VoiceClip {
  VoiceClip({
    required this.id,
    required this.title,
    required this.seconds,
    required this.by,
    this.audio,
    this.ownerId,
    this.remote = false,
  });

  final String id;
  final String title;
  final int seconds;
  final String by;

  /// 録音した声（WAV）。見本の声は null で、再生できない。
  final Uint8List? audio;

  /// 録音した人。見本の声は null。
  final String? ownerId;

  /// サーバーから届いたもの。
  final bool remote;

  bool get playable => audio != null;

  String get lengthLabel => '0:${seconds.toString().padLeft(2, '0')}';
}

enum ChatKind { text, voice, system }

/// グループチャットの1件。
class ChatMessage {
  ChatMessage({required this.kind, required this.text, this.id, this.from, this.minute, this.audio});

  /// サーバーでの番号（通報に使う）。デモでは null。
  final String? id;
  final ChatKind kind;
  final String text;

  /// 送った人のメンバーID。システムメッセージは null。
  final String? from;
  final int? minute;

  /// 声のメッセージの録音（WAV）。以前の、録音のない「声」は null。
  final Uint8List? audio;
}

/// 通報の理由。[name] をサーバーに残す（firestore.rules の一覧と合わせる）。
enum ReportReason {
  harassment('いやがらせ・悪口'),
  sexual('性的な内容'),
  impersonation('なりすまし'),
  spam('宣伝・勧誘'),
  other('そのほか');

  const ReportReason(this.label);
  final String label;
}

/// 「せかいの朝クラブ」（同じ時間帯に起きる人のオープンチャット）の投稿。
class WorldPost {
  WorldPost({
    required this.id,
    required this.uid,
    required this.name,
    required this.hour,
    required this.at,
    this.text = '',
    this.audio,
    this.seconds = 0,
  });

  final String id;

  /// 投稿した人のユーザーID。
  final String uid;
  final String name;

  /// 部屋（4〜8時台）。
  final int hour;
  final DateTime at;
  final String text;

  /// 声の投稿ならWAV。
  final Uint8List? audio;
  final int seconds;

  bool get isVoice => audio != null;
}

/// ランキングやカレンダーの1行。
class WakeRecord {
  const WakeRecord({required this.name, this.minute, this.late = false, this.icon});

  final String name;
  final int? minute;
  final bool late;
  final MemberIcon? icon;
}

String formatMinute(int minute) => '${minute ~/ 60}:${(minute % 60).toString().padLeft(2, '0')}';
