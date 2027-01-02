/// 端末をふるわせる（アラーム・着信）。
/// ブラウザでは Vibration API を使う（iPhoneのSafariは対応していないので、何も起きない）。
library;

export 'vibrate_stub.dart' if (dart.library.js_interop) 'vibrate_web.dart';
