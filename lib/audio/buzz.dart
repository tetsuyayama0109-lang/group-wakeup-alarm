import 'dart:async';

import '../platform/vibrate.dart';

/// [stop] するまで、くり返しふるわせる（アラーム・着信）。
class Buzz {
  Timer? _timer;

  void start() {
    if (_timer != null) return;
    vibrateOnce();
    _timer = Timer.periodic(const Duration(milliseconds: 1800), (_) => vibrateOnce());
  }

  void stop() {
    if (_timer == null) return;
    _timer?.cancel();
    _timer = null;
    stopVibration();
  }
}
