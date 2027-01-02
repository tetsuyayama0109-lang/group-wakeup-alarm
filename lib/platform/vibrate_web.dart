import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

void _vibrate(JSAny pattern) {
  try {
    final nav = web.window.navigator as JSObject;
    if (nav.has('vibrate')) nav.callMethod<JSAny?>('vibrate'.toJS, pattern);
  } catch (_) {
    // ふるわせられなくても、音は鳴る
  }
}

/// 1回ふるわせる（ブルッ・ブルッ）。
void vibrateOnce() => _vibrate([500.toJS, 200.toJS, 500.toJS].toJS);

/// ふるえを止める。
void stopVibration() => _vibrate(0.toJS);
