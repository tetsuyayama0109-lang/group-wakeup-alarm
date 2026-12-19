import 'dart:typed_data';

import 'package:flutter/widgets.dart';

/// 起床ステータス。
enum WakeStatus { awake, sleeping, beforeAlarm }

/// グループのメンバー。
class Member {
  Member({
    required this.id,
    required this.name,
    required this.plannedMinute,
    this.status = WakeStatus.beforeAlarm,
    this.wokeMinute,
    this.voicesReceived = 0,
  });

  final String id;
  final String name;

  /// 起床予定時刻（0:00からの分）。
  final int plannedMinute;
  WakeStatus status;

  /// 起きた時刻（0:00からの分）。まだなら null。
  int? wokeMinute;
  int voicesReceived;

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
  ChatMessage({required this.kind, required this.text, this.from, this.minute});

  final ChatKind kind;
  final String text;

  /// 送った人のメンバーID。システムメッセージは null。
  final String? from;
  final int? minute;
}

/// 「せかいの朝クラブ」に届いた声。
class WorldVoice {
  WorldVoice({
    required this.id,
    required this.name,
    required this.country,
    required this.minuteInHour,
    required this.seconds,
    required this.caption,
  });

  final String id;
  final String name;
  final String country;
  final int minuteInHour;
  final int seconds;
  final String caption;
}

/// ランキングやカレンダーの1行。
class WakeRecord {
  const WakeRecord({required this.name, this.minute, this.late = false});

  final String name;
  final int? minute;
  final bool late;
}

String formatMinute(int minute) => '${minute ~/ 60}:${(minute % 60).toString().padLeft(2, '0')}';
