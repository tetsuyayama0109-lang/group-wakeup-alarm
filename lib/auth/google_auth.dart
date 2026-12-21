import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../platform/web_audio.dart';

/// Googleアカウントでのログイン。
///
/// 最初は名前なし（匿名）のアカウントで使い始める。Googleとつなぐと、
/// Safari・ホーム画面のWAKE・別のスマホのどこからでも、同じアカウント（グループと記録）で使える。
class GoogleAuth {
  GoogleAuth._();

  /// アカウントが切り替わった（別のGoogleアカウントに入った）ときに増える。アプリ全体で作り直す合図。
  static final accountChanged = ValueNotifier<int>(0);

  static User? get _user => FirebaseAuth.instance.currentUser;

  /// Googleとつながっているか。
  static bool get linked => _user?.providerData.any((p) => p.providerId == 'google.com') ?? false;

  /// つながっているGoogleアカウントのメールアドレス。
  static String? get email {
    final u = _user;
    if (u == null) return null;
    for (final p in u.providerData) {
      if (p.providerId == 'google.com') return p.email ?? u.email;
    }
    return null;
  }

  static GoogleAuthProvider get _provider => GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'});

  /// 今のアカウントをGoogleとつなぐ。グループや記録はそのまま。
  ///
  /// そのGoogleアカウントがすでに別のWAKEのアカウントとつながっていたら、そちらに入り直す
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
      return 'Googleアカウントとつなぎました';
    } on FirebaseAuthException catch (e) {
      if (e.code == 'credential-already-in-use' || e.code == 'email-already-in-use') {
        final cred = e.credential;
        if (cred != null) {
          await FirebaseAuth.instance.signInWithCredential(cred);
        } else {
          await _signIn();
        }
        accountChanged.value++;
        return 'このGoogleアカウントで使っていたアカウントに切り替えました';
      }
      if (e.code == 'provider-already-linked') return 'すでにGoogleアカウントとつながっています';
      return _message(e);
    }
  }

  /// Googleアカウントでログインする（前に使っていたアカウントに戻る）。
  /// つないでいないGoogleアカウントなら、新しいアカウントとして始まる。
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
    'operation-not-allowed' => 'Googleログインがまだオンになっていません',
    'network-request-failed' => '通信を確認して、もう一度試してください',
    'unauthorized-domain' => 'このページからはGoogleログインが使えません。本番（group-wakeup.web.app）で試してください',
    _ => 'うまくいきませんでした（${e.code}）',
  };
}
