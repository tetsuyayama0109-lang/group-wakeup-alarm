import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';

import 'call_service.dart';

/// 着信の行き先。サーバーの VoIP 通知に入っている、どのグループのどの電話か。
typedef CallTarget = ({String groupId, String callId});

/// 着信に付いている情報から行き先を読む。開いているグループの中で出した着信には groupId が無いので null。
CallTarget? callTargetOf(Map<String, dynamic>? extra) {
  final groupId = extra?['groupId'], callId = extra?['callId'];
  if (groupId is! String || groupId.isEmpty || callId is! String || callId.isEmpty) return null;
  return (groupId: groupId, callId: callId);
}

/// iPhoneの標準の着信画面（CallKit）とつなぐ。ロック中でも普通の電話のように鳴る。
///
/// アプリを閉じているときは、サーバー（functions/）から届く VoIP 通知で iPhone が着信画面を出す。
/// アプリを開いているときは、ここで着信画面を出す。
class CallKitBridge {
  CallKitBridge(this._service, this._nameOf);

  final CallService _service;
  final String Function(String uid) _nameOf;
  StreamSubscription<CallEvent?>? _events;
  String? _shownUuid;

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// 着信画面の操作。受け口は1つしか使えない（2つ作ると先のほうに届かなくなる）ので、みんなでこれを聞く。
  static final events = FlutterCallkitIncoming.onEvent;

  /// アプリが閉じている間に「応答」した電話。
  static Future<CallKitParams?> accepted() async =>
      (await FlutterCallkitIncoming.activeCalls()).where((p) => p.isAccepted).firstOrNull;

  /// 電話に出る。もう切れていたり、出られなかったりしたら、iPhoneの通話画面を閉じる。
  static Future<void> answer(CallService service, String callId, String uuid) async {
    try {
      await service.answer(callId);
    } catch (_) {
      await service.hangUp();
    }
    if (service.current.value?.id == callId) {
      await FlutterCallkitIncoming.setCallConnected(uuid);
    } else {
      await FlutterCallkitIncoming.endCall(uuid);
    }
  }

  Future<void> start() async {
    if (!supported) return;
    _events = events.listen(_onEvent);
    _service.incoming.addListener(_onIncoming);
    _service.current.addListener(_onCurrent);
    await _saveVoipToken();
  }

  Future<void> _saveVoipToken() async {
    try {
      final token = await FlutterCallkitIncoming.getDevicePushTokenVoIP();
      if (token == null || token.isEmpty) return;
      await FirebaseFirestore.instance.collection('users').doc(_service.uid).set({
        'voipToken': token,
      }, SetOptions(merge: true));
    } catch (_) {
      // 着信通知が使えなくても、ほかの機能には関係ない
    }
  }

  String? _callIdOf(CallKitParams p) => p.extra?['callId'] as String?;

  /// このグループの電話か。ほかのグループの電話は、アプリの外枠（main.dart）が受ける。
  bool _isMine(CallKitParams p) => (callTargetOf(p.extra)?.groupId ?? _service.groupId) == _service.groupId;

  Future<void> _onEvent(CallEvent? e) async {
    switch (e) {
      case CallEventActionDidUpdateDevicePushTokenVoip():
        await _saveVoipToken();
      case CallEventActionCallAccept(:final callKitParams):
        final id = _callIdOf(callKitParams);
        if (id != null && _isMine(callKitParams)) await answer(_service, id, callKitParams.id);
      case CallEventActionCallDecline(:final callKitParams):
        final id = _callIdOf(callKitParams);
        if (id != null && _isMine(callKitParams)) await _service.decline(id);
      case CallEventActionCallEnded():
        await _service.hangUp();
      default:
        break;
    }
  }

  Future<void> _onIncoming() async {
    final c = _service.incoming.value;
    if (c == null || c.uuid.isEmpty) {
      final shown = _shownUuid;
      if (shown != null && _service.current.value?.uuid != shown) {
        await FlutterCallkitIncoming.endCall(shown);
      }
      _shownUuid = null;
      return;
    }
    // VoIP通知ですでに出ていれば、同じ通話IDなので重ならない
    final active = await FlutterCallkitIncoming.activeCalls();
    if (active.any((p) => p.id == c.uuid)) {
      _shownUuid = c.uuid;
      return;
    }
    _shownUuid = c.uuid;
    await FlutterCallkitIncoming.showCallkitIncoming(
      CallKitParams(
        id: c.uuid,
        nameCaller: _nameOf(c.peerId),
        appName: 'WAKE',
        handle: 'WAKE',
        type: 0,
        duration: 60000,
        extra: {'callId': c.id},
        ios: const IOSParams(handleType: 'generic', supportsVideo: false, audioSessionMode: 'voiceChat'),
      ),
    );
  }

  Future<void> _onCurrent() async {
    // 相手が切ったら、iPhoneの通話画面も閉じる
    if (_service.current.value == null && _service.phase.value == CallPhase.ended) {
      await FlutterCallkitIncoming.endAllCalls();
    }
  }

  Future<void> dispose() async {
    await _events?.cancel();
    _service.incoming.removeListener(_onIncoming);
    _service.current.removeListener(_onCurrent);
  }
}
