import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

bool get isOnline => web.window.navigator.onLine;

StreamController<bool>? _changes;

/// つながったら true、切れたら false。
Stream<bool> get networkChanges {
  final open = _changes;
  if (open != null) return open.stream;
  final c = _changes = StreamController<bool>.broadcast();
  web.window.addEventListener('online', ((web.Event _) => c.add(true)).toJS);
  web.window.addEventListener('offline', ((web.Event _) => c.add(false)).toJS);
  return c.stream;
}
