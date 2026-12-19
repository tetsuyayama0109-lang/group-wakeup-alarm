import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

/// Firebaseの接続先。AndroidとiOSは google-services.json などから読むので、ここではWeb版だけ。
/// この値はアプリに入れて公開するためのもので、秘密の鍵ではない（守りはセキュリティルールで行う）。
FirebaseOptions? get currentFirebaseOptions => kIsWeb ? webFirebaseOptions : null;

const webFirebaseOptions = FirebaseOptions(
  apiKey: 'AIzaSyDebpoyI28qKLczuP2FH74BrBVZUbKyddA',
  authDomain: 'group-wakeup.firebaseapp.com',
  projectId: 'group-wakeup',
  storageBucket: 'group-wakeup.firebasestorage.app',
  messagingSenderId: '321790594846',
  appId: '1:321790594846:web:a9c9b14fe2f716e34fc30f',
  measurementId: 'G-644240TDD2',
);
