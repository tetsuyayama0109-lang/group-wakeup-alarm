/// ブラウザの通知の状態を調べる。ブラウザ以外では何もしない。
library;

export 'web_notify_stub.dart' if (dart.library.js_interop) 'web_notify_web.dart';
