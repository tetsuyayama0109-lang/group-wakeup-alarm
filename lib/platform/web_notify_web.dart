import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

bool get webPushSupported {
  try {
    final w = web.window as JSObject;
    final nav = web.window.navigator as JSObject;
    return w.has('Notification') && w.has('PushManager') && nav.has('serviceWorker');
  } catch (_) {
    return false;
  }
}

String get webNotifyPermission {
  if (!webPushSupported) return 'default';
  try {
    return web.Notification.permission;
  } catch (_) {
    return 'default';
  }
}

bool get iosSafariNotInstalled {
  try {
    final ua = web.window.navigator.userAgent;
    final ios = ua.contains('iPhone') || ua.contains('iPad');
    if (!ios) return false;
    final standalone = web.window.matchMedia('(display-mode: standalone)').matches;
    return !standalone;
  } catch (_) {
    return false;
  }
}
