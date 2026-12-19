/// 画面が自動で消えないようにする（おやすみモード用）。
/// ブラウザでは Screen Wake Lock を使う。ほかの環境では何もしない。
library;

export 'wake_lock_stub.dart' if (dart.library.js_interop) 'wake_lock_web.dart';
