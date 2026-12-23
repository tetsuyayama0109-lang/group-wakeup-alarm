import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../platform/web_audio.dart';

/// Appleアカウント（Sign in with Apple）でのログイン。
///
/// Googleと同じく、最初は名前なし（匿名）で使い始めて、あとからAppleとつなげる。
/// つなぐと、Safari・ホーム画面のWAKE・別のスマホのどこからでも、同じアカウント
/// （グループと記録）で使える。
///
/// 使うには Firebase の「Apple」ログインをオンにしておくこと（下の手順参照）。
/// オンになっていないと `operation-not-allowed` が返り、画面に「まだオンになっていません」と出る。
class AppleAuth {
  AppleAuth._();

  /// アカウントが切り替わった（別のAppleアカウントに入った）ときに増える。アプリ全体で作り直す合図。
  static final accountChanged = ValueNotifier<int>(0);

  static User? get _user => FirebaseAuth.instance.currentUser;

  /// Appleとつながっているか。
  static bool get linked => _user?.providerData.any((p) => p.providerId == 'apple.com') ?? false;

  /// つながっているAppleアカウントのメールアドレス（非公開リレーの場合もある）。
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
  /// そのAppleアカウントがすでに別のWAKEのアカウントとつながっていたら、そちらに入り直す。
  /// 戻り値は画面に出す一言。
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
