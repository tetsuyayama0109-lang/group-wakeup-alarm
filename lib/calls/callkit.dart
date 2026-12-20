import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';

import 'call_service.dart';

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

  Future<void> start() async {
    if (!supported) return;
    _events = FlutterCallkitIncoming.onEvent.listen(_onEvent);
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

  Future<void> _onEvent(CallEvent? e) async {
    switch (e) {
      case CallEventActionDidUpdateDevicePushTokenVoip():
        await _saveVoipToken();
      case CallEventActionCallAccept(:final callKitParams):
        final id = _callIdOf(callKitParams);
        if (id != null) {
          await _service.answer(id);
          await FlutterCallkitIncoming.setCallConnected(callKitParams.id);
        }
      case CallEventActionCallDecline(:final callKitParams):
        final id = _callIdOf(callKitParams);
        if (id != null) await _service.decline(id);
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
        appName: 'グループ目覚まし',
        handle: 'グループ目覚まし',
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
