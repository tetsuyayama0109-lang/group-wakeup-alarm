import 'dart:js_interop';

import 'package:web/web.dart' as web;

web.WakeLockSentinel? _sentinel;

/// 画面を消さないようにする。できたら true。
/// 画面を切り替えたりすると外れるので、おやすみモード中はときどき呼び直す。
Future<bool> keepScreenOn() async {
  if (_sentinel != null && !_sentinel!.released) return true;
  try {
    _sentinel = await web.window.navigator.wakeLock.request('screen').toDart;
    return true;
  } catch (_) {
    return false;
  }
}

/// 画面を消さない設定をやめる。
Future<void> releaseScreen() async {
  final s = _sentinel;
  _sentinel = null;
  if (s != null && !s.released) {
    try {
      await s.release().toDart;
    } catch (_) {}
  }
}
