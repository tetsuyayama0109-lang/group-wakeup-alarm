/// iPhoneのSafariでも、タップしていないとき（アラームの時刻）に音を鳴らすための仕組み。
/// ブラウザでは Web Audio を使う。ほかの環境では何もしない。
library;

export 'web_audio_stub.dart' if (dart.library.js_interop) 'web_audio_web.dart';
