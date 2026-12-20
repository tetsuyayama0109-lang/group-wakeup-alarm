/// このブラウザで通知（プッシュ）が使えるか。
bool get webPushSupported => false;

/// 通知の許可の状態：'granted'（許可）・'denied'（拒否）・'default'（まだ聞いていない）。
String get webNotifyPermission => 'default';

/// iPhoneのSafariで、ホーム画面に追加せずに開いているか（その場合は通知が使えない）。
bool get iosSafariNotInstalled => false;
