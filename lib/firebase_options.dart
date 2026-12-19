import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;

/// Firebaseの接続先。Androidは google-services.json から読む。WebとiPhoneはここの値を使う。
/// この値はアプリに入れて公開するためのもので、秘密の鍵ではない（守りはセキュリティルールで行う）。
FirebaseOptions? get currentFirebaseOptions {
  if (kIsWeb) return webFirebaseOptions;
  if (defaultTargetPlatform == TargetPlatform.iOS) return iosFirebaseOptions;
  return null;
}

/// iPhoneアプリ用。Firebaseコンソールで iOS アプリ（com.groupwakeup.groupWakeup）を登録して得た値。
// TODO(ios): GoogleService-Info.plist の GOOGLE_APP_ID と API_KEY を入れる
const iosFirebaseOptions = FirebaseOptions(
  apiKey: 'AIzaSyDebpoyI28qKLczuP2FH74BrBVZUbKyddA',
  projectId: 'group-wakeup',
  storageBucket: 'group-wakeup.firebasestorage.app',
  messagingSenderId: '321790594846',
  appId: '1:321790594846:ios:0000000000000000000000',
  iosBundleId: 'com.groupwakeup.groupWakeup',
);

const webFirebaseOptions = FirebaseOptions(
  apiKey: 'AIzaSyDebpoyI28qKLczuP2FH74BrBVZUbKyddA',
  authDomain: 'group-wakeup.firebaseapp.com',
  projectId: 'group-wakeup',
  storageBucket: 'group-wakeup.firebasestorage.app',
  messagingSenderId: '321790594846',
  appId: '1:321790594846:web:a9c9b14fe2f716e34fc30f',
  measurementId: 'G-644240TDD2',
);
