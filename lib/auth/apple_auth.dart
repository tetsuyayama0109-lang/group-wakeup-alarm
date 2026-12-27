import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../platform/web_audio.dart';

/// Appleアカウントでのログイン（Sign in with Apple）。
///
/// 最初は名前なし（匿名）のアカウントで使い始める。Appleとつなぐと、
/// Safari・ホーム画面のWAKE・別のスマホのどこからでも、同じアカウント（グループと記録）で使える。
/// ログイン情報が消えても、Appleでログインし直せば元のグループに戻れる。
class AppleAuth {
  AppleAuth._();

  /// Web版とAndroid版の設定（Apple Developer の Services ID と、Firebase への登録）が終わったら true にする。
  /// 終わる前に出すと、押しても動かないボタンになる。
  static const ready = false;

  /// iPhoneアプリか。iPhoneの中のログイン画面を使うので、Services ID は要らない（FirebaseでAppleをオンにするだけ）。
  static bool get _iosApp => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// ボタンを出すか。Web版は準備ができるまで本番に出さず、
  /// 見た目を確かめるためにお試しURL（group-wakeup--pr…）にだけ出す。
  static bool get available => ready || _iosApp || (kIsWeb && Uri.base.host.startsWith('group-wakeup--'));

  /// アカウントが切り替わった（別のAppleアカウントに入った）ときに増える。アプリ全体で作り直す合図。
  static final accountChanged = ValueNotifier<int>(0);

  static User? get _user => FirebaseAuth.instance.currentUser;

  /// Appleとつながっているか。
  static bool get linked => _user?.providerData.any((p) => p.providerId == 'apple.com') ?? false;

  /// つながっているAppleアカウントのメールアドレス（取得できた場合）。
  static String? get email {
    final u = _user;
    if (u == null) return null;
    for (final p in u.providerData) {
      if (p.providerId == 'apple.com') return p.email ?? u.email;
    }
    return null;
  }

  static OAuthProvider get _provider => OAuthProvider('apple.com')
    ..addScope('email')
    ..addScope('name');

  /// 今のアカウントをAppleとつなぐ。グループや記録はそのまま。
  ///
  /// そのAppleアカウントがすでに別のWAKEのアカウントとつながっていたら、そちらに入り直す
  /// （前に使っていたアカウントに戻る）。戻り値は画面に出す一言。
  static Future<String> link() async {
    try {
      return await _link();
    } finally {
      // ログインの画面から戻ると、iPhoneでは音の仕組みが無音のままになることがある。次のタップで作り直す
      markWebAudioStale();
    }
  }

  static Future<String> _link() async {
    final u = _user;
    if (u == null) return 'ログインの準備ができていません。もう一度試してください';
    try {
      if (kIsWeb) {
        await u.linkWithPopup(_provider);
      } else {
        await u.linkWithProvider(_provider);
      }
      return 'Appleアカウントとつなぎました';
    } on FirebaseAuthException catch (e) {
      if (e.code == 'credential-already-in-use' || e.code == 'email-already-in-use') {
        final cred = e.credential;
        if (cred != null) {
          await FirebaseAuth.instance.signInWithCredential(cred);
        } else {
          await _signIn();
        }
        accountChanged.value++;
        return 'このAppleアカウントで使っていたアカウントに切り替えました';
      }
      if (e.code == 'provider-already-linked') return 'すでにAppleアカウントとつながっています';
      return _message(e);
    }
  }

  /// Appleアカウントでログインする（前に使っていたアカウントに戻る）。
  /// つないでいないAppleアカウントなら、新しいアカウントとして始まる。
  static Future<String?> signIn() async {
    try {
      await _signIn();
      accountChanged.value++;
      return null;
    } on FirebaseAuthException catch (e) {
      return _message(e);
    } finally {
      markWebAudioStale();
    }
  }

  static Future<void> _signIn() async {
    if (kIsWeb) {
      await FirebaseAuth.instance.signInWithPopup(_provider);
    } else {
      await FirebaseAuth.instance.signInWithProvider(_provider);
    }
  }

  static String _message(FirebaseAuthException e) => switch (e.code) {
    'popup-closed-by-user' || 'cancelled-popup-request' || 'web-context-canceled' => 'ログインをやめました',
    'popup-blocked' => 'ログインの画面が開けませんでした。もう一度押してください',
    'operation-not-allowed' => 'Appleログインがまだオンになっていません',
    'network-request-failed' => '通信を確認して、もう一度試してください',
    'unauthorized-domain' => 'このページからはAppleログインが使えません。本番（group-wakeup.web.app）で試してください',
    _ => 'うまくいきませんでした（${e.code}）',
  };
}
