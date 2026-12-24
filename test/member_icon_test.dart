import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:group_wakeup/audio/voice_io.dart';
import 'package:group_wakeup/data/icon_photo.dart';
import 'package:group_wakeup/state/app_state.dart';
import 'package:group_wakeup/state/models.dart';
import 'package:group_wakeup/theme.dart';
import 'package:group_wakeup/widgets/common.dart';
import 'package:group_wakeup/widgets/icon_sheet.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

/// 左・まん中・右が、赤・緑・青の横長の写真。
Uint8List widePhoto() {
  final image = img.Image(width: 900, height: 300);
  for (final p in image) {
    p.setRgb(p.x < 300 ? 255 : 0, p.x >= 300 && p.x < 600 ? 255 : 0, p.x >= 600 ? 255 : 0);
  }
  return img.encodePng(image);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('写真はまん中を正方形に切り取って、小さなJPEGになる', (tester) async {
    await tester.runAsync(() async {
      final jpeg = await squareJpeg(widePhoto());
      expect(jpeg.length, lessThanOrEqualTo(iconPhotoMaxBytes));
      final out = img.decodeJpg(jpeg)!;
      expect((out.width, out.height), (iconPhotoSide, iconPhotoSide));
      for (final x in [4, 128, 251]) {
        final p = out.getPixel(x, 128);
        expect(p.g, greaterThan(200), reason: 'まん中の緑だけが残る');
        expect(p.r, lessThan(60));
        expect(p.b, lessThan(60));
      }
    });
  });

  Future<AppState> open(WidgetTester tester, {Future<Uint8List?> Function()? pickPhoto}) async {
    tester.view.physicalSize = const Size(320, 568); // いちばん小さいスマホでも、はみ出さない
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = AppState(voice: FakeVoiceIO());
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: AppScope(
          state: s,
          child: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showIconSheet(context, pickPhoto: pickPhoto ?? () async => null),
                child: const Text('開く'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('開く'));
    await tester.pumpAndSettle();
    return s;
  }

  Future<void> tapOn(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('絵と色を選んで保存できる。文字に戻すこともできる', (tester) async {
    final s = await open(tester);
    await tapOn(tester, find.byKey(const ValueKey('symbol-paw')));
    await tapOn(tester, find.byKey(const ValueKey('color-3')));
    expect(s.me.icon, isNull, reason: '「これにする」を押すまでは変えない');
    await tapOn(tester, find.text('これにする'));
    expect(s.me.icon?.symbol, 'paw');
    expect(s.me.icon?.color, 3);
    expect(find.text('アイコンを変えました'), findsOneWidget);

    await tapOn(tester, find.text('開く'));
    await tapOn(tester, find.text('文字のアイコンに戻す'));
    await tapOn(tester, find.text('これにする'));
    expect(s.me.icon, isNull);
  });

  testWidgets('写真を選ばずにやめたら何も変わらない', (tester) async {
    final s = await open(tester);
    await tapOn(tester, find.text('写真を選ぶ'));
    expect(find.text('写真を選ぶ'), findsOneWidget);
    expect(find.textContaining('使えませんでした'), findsNothing);
    expect(s.me.icon, isNull);
  });

  testWidgets('写真を選ぶ画面から返事がなくても、絵を選んで保存できる', (tester) async {
    final s = await open(tester, pickPhoto: () => Completer<Uint8List?>().future);
    await tapOn(tester, find.text('写真を選ぶ'));
    await tapOn(tester, find.byKey(const ValueKey('symbol-star')));
    await tapOn(tester, find.text('これにする'));
    expect(s.me.icon?.symbol, 'star');
  });

  testWidgets('写真が開けなければ、シートの中に理由を出す', (tester) async {
    await open(tester, pickPhoto: () async => throw StateError('開けない'));
    await tapOn(tester, find.text('写真を選ぶ'));
    expect(find.textContaining('使えませんでした'), findsOneWidget);
  });

  testWidgets('アイコン：絵が出る。知らない絵やこわれた写真なら文字を出す', (tester) async {
    Future<void> show(MemberIcon icon) =>
        tester.pumpWidget(MaterialApp(home: Center(child: Avatar('さ', icon: icon, dim: true, ringed: true))));
    await show(const MemberIcon(symbol: 'coffee', color: 1));
    expect(find.byIcon(Icons.local_cafe), findsOneWidget);
    expect(find.text('さ'), findsNothing);
    await show(const MemberIcon(symbol: 'まだない絵', color: 99));
    expect(find.text('さ'), findsOneWidget);
    await tester.runAsync(() async {
      await show(MemberIcon(photo: Uint8List.fromList([1, 2, 3])));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(find.text('さ'), findsOneWidget);
  });
}
