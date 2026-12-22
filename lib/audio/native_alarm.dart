import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 端末の本物のアラーム（iPhoneはAlarmKit、Androidは端末のアラーム）。画面を消していても鳴る。
/// Web・テストなどでは何もしない。
class NativeAlarm {
  const NativeAlarm();

  static const _channel = MethodChannel('group_wakeup/alarm');

  bool get supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);

  /// 毎日 minute（0:00からの分）に鳴るように入れ直す。wav があればその声で鳴る。
  /// 許可がない・古いiOSなどで入れられなかったら false。
  Future<bool> schedule({required int minute, required String title, Uint8List? wav}) async {
    if (!supported) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('schedule', {
        'hour': minute ~/ 60,
        'minute': minute % 60,
        'title': title,
        'wav': wav,
      });
      return ok ?? false;
    } on PlatformException {
      return false;
    } catch (_) {
      // 端末につながっていない（テストなど）ときは何もしない
      return false;
    }
  }

  /// アプリで「起きた！」「あと5分」を押したので、端末が鳴らしている音を止める（Android）。
  /// iPhoneはアラームの画面で止めるので、何もしない。
  Future<void> stopRinging() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('stopRinging');
    } on PlatformException {
      // 何もしない
    } catch (_) {
      // 端末につながっていない（テストなど）ときは何もしない
    }
  }

  Future<void> cancel() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('cancel');
    } on PlatformException {
      // 何もしない
    } catch (_) {
      // 端末につながっていない（テストなど）ときは何もしない
    }
  }
}
