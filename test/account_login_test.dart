import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:group_wakeup/auth/apple_auth.dart';
import 'package:group_wakeup/firebase_options.dart';
import 'package:group_wakeup/screens/onboarding_screen.dart';
import 'package:group_wakeup/theme.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;

Future<void> _pump(WidgetTester tester, {Future<String?> Function()? onApple}) async {
  // 小さめのスマホ
  tester.view.physicalSize = const Size(320, 700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(),
      home: OnboardingScreen(
        onCreate: ({required groupName, required myName, required plannedMinute}) async {},
        onJoin: ({required code, required myName, required plannedMinute}) async => true,
        onGoogle: () async => null,
        onApple: onApple,
      ),
    ),
  );
}

void main() {
  test('Appleの設定が終わるまで、お試しURLのほかではボタンを出さない', () {
    expect(AppleAuth.available, AppleAuth.ready);
  });

  test('iPhoneアプリでは、Appleのボタンを出す', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(AppleAuth.available, isTrue);
  });

  // 登録がないと、iPhoneでGoogleログインを押した瞬間にアプリが落ちる
  test('iPhoneの設定に、Googleログインから戻るための登録がある', () {
    final scheme = 'app-${iosFirebaseOptions.appId.replaceAll(':', '-')}';
    expect(File('ios/Runner/Info.plist').readAsStringSync(), contains('<string>$scheme</string>'));
  });

  testWidgets('Appleを渡さなければ、Googleのボタンだけ出る', (tester) async {
    await _pump(tester);
    expect(find.text('Googleでログイン'), findsOneWidget);
    expect(find.text('Appleでログイン'), findsNothing);
  });

  testWidgets('Appleのボタンを押すとログインが動き、だめなら理由が出る', (tester) async {
    var pressed = 0;
    await _pump(
      tester,
      onApple: () async {
        pressed++;
        return 'ログインをやめました';
      },
    );
    await tester.tap(find.text('Appleでログイン'));
    await tester.pumpAndSettle();
    expect(pressed, 1);
    expect(find.text('ログインをやめました'), findsOneWidget);
  });
}
