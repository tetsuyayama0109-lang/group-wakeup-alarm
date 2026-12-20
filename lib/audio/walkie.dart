import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// iPhoneのトランシーバー（Push to Talk）。
/// グループの「チャンネル」に入っておくと、メンバーが話した声が、
/// 相手が何も押さなくても、ロック中のiPhoneからそのまま流れる。
/// iPhone以外（Web・テストなど）では何もしない。
class Walkie {
  Walkie() {
    if (supported) _channel.setMethodCallHandler(_onCall);
  }

  static const _channel = MethodChannel('group_wakeup/ptt');

  bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  final _tokens = StreamController<String>.broadcast();
  final _talks = StreamController<({String groupId, String talkId})>.broadcast();

  /// トランシーバー通知の宛先。届いたらサーバーに保存する。
  Stream<String> get tokens => _tokens.stream;

  /// ロック中などに届いた声。読み込んで鳴らし、終わったら [finished] を呼ぶ。
  Stream<({String groupId, String talkId})> get talks => _talks.stream;

  Future<dynamic> _onCall(MethodCall call) async {
    final a = (call.arguments as Map?)?.cast<String, dynamic>() ?? const {};
    switch (call.method) {
      case 'token':
        if (a['token'] case final String t when t.isNotEmpty) _tokens.add(t);
      case 'talk':
        if ((a['groupId'], a['talkId']) case (final String g, final String t)) _talks.add((groupId: g, talkId: t));
    }
  }

  /// グループのチャンネルに入る（すでに入っていれば何もしない）。
  Future<void> join(String groupId, String groupName) => _invoke('join', {'groupId': groupId, 'name': groupName});

  /// アプリが起きる前に届いていた声があれば受け取る。
  Future<void> flushPending() => _invoke('pending', const {});

  /// 届いた声を流し終えた。
  Future<void> finished() => _invoke('finished', const {});

  Future<void> _invoke(String method, Map<String, Object?> args) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>(method, args);
    } on PlatformException {
      // 許可がない・古いiOSなど。アプリの中での再生だけになる
    } on MissingPluginException {
      // 何もしない
    }
  }
}
