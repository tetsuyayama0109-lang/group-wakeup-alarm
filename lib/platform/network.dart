/// 通信がつながっているかを知る。ブラウザだけ。ほかの環境では、いつもつながっている扱い。
library;

export 'network_stub.dart' if (dart.library.js_interop) 'network_web.dart';
