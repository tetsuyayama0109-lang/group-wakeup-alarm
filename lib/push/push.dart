import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

/// 通知（プッシュ）を受け取れるようにする。iPhoneアプリだけ。
///
/// 声が届いたときや電話のときに、サーバー（functions/）がこの端末に通知を送る。
/// 送り先がわかるように、端末の通知用IDを users/{uid}.fcmToken に保存する。
class Push {
  Push._();

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// 通知の許可をもらい、通知用IDを保存する。失敗しても、アプリはそのまま使える。
  static Future<void> register(String uid) async {
    if (!supported) return;
    try {
      final m = FirebaseMessaging.instance;
      final perm = await m.requestPermission(alert: true, sound: true, badge: true);
      if (perm.authorizationStatus == AuthorizationStatus.denied) return;
      // アプリを開いているあいだも、通知を画面上に出す
      await m.setForegroundNotificationPresentationOptions(alert: true, sound: true, badge: true);
      // 新しい登録方式（FID）はiPhoneでは標準でオフのため、いまは通知用トークンを使う
      // ignore: deprecated_member_use
      final token = await m.getToken();
      if (token != null) await _save(uid, token);
      // ignore: deprecated_member_use
      m.onTokenRefresh.listen((t) => _save(uid, t));
    } catch (_) {
      // 通知が使えなくても、ほかの機能には関係ない
    }
  }

  static Future<void> _save(String uid, String token) => FirebaseFirestore.instance.collection('users').doc(uid).set({
    'fcmToken': token,
    'platform': 'ios',
  }, SetOptions(merge: true));
}
