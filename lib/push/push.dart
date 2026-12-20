import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../platform/web_notify.dart';

/// 通知（プッシュ）を受け取れるようにする。iPhoneアプリと、Web版（ホーム画面に追加したiPhoneを含む）。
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

  /// Web版の通知の公開鍵（Firebaseの「ウェブプッシュ証明書」）。
  static const _vapidKey = 'BD5-qrGQ5ZBH6lIr_GGGdyY7nZ1TPPGAn8PCra4lZpsczAvBNC1dv_JFFfgMyUbe6ZwtNQz6zati7lcip_mebCM';

  /// Web版で「通知をオンにする」を出すか（使えて、まだ聞いていないとき）。
  static bool get webCanAsk => kIsWeb && webPushSupported && webNotifyPermission == 'default';

  /// Web版で通知がオンになっているか。
  static bool get webEnabled => kIsWeb && webPushSupported && webNotifyPermission == 'granted';

  /// iPhoneのSafariで、ホーム画面に追加せずに開いているか（通知を受け取れない）。
  static bool get webNeedsInstall => kIsWeb && iosSafariNotInstalled && !webPushSupported;

  /// Web版：通知の許可をもらって、届け先を保存する。iPhoneでは、ボタンを押したときに呼ぶ必要がある。
  /// 許可されたら true。
  static Future<bool> enableWeb(String uid) async {
    if (!kIsWeb || !webPushSupported) return false;
    try {
      final perm = await FirebaseMessaging.instance.requestPermission(alert: true, sound: true, badge: true);
      if (perm.authorizationStatus != AuthorizationStatus.authorized) return false;
      await _saveWebToken(uid);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Web版：すでに許可されていれば、届け先を保存し直す（開くたびに。変わることがあるため）。
  static Future<void> refreshWeb(String uid) async {
    if (!webEnabled) return;
    try {
      await _saveWebToken(uid);
    } catch (_) {}
  }

  static Future<void> _saveWebToken(String uid) async {
    // ignore: deprecated_member_use
    final token = await FirebaseMessaging.instance.getToken(vapidKey: _vapidKey);
    if (token == null) return;
    await FirebaseFirestore.instance.collection('users').doc(uid).set({
      'webTokens': FieldValue.arrayUnion([token]),
    }, SetOptions(merge: true));
  }

  static Future<void> _save(String uid, String token) => FirebaseFirestore.instance.collection('users').doc(uid).set({
    'fcmToken': token,
    'platform': 'ios',
  }, SetOptions(merge: true));
}
