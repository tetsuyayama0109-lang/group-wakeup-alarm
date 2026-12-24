import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;

/// アイコンの写真の一辺（ピクセル）と、保存できる大きさ。大きさは firestore.rules と合わせる。
const iconPhotoSide = 256;
const iconPhotoMaxBytes = 60000;

/// 写真のまん中を正方形に切り取り、小さなJPEGにする。撮った場所などの情報は残らない。
Future<Uint8List> squareJpeg(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final src = (await codec.getNextFrame()).image;
  codec.dispose();
  final side = src.width < src.height ? src.width.toDouble() : src.height.toDouble();
  const out = ui.Rect.fromLTWH(0, 0, iconPhotoSide * 1.0, iconPhotoSide * 1.0);
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder)
    ..drawRect(out, ui.Paint()..color = const ui.Color(0xFFFFFFFF)) // 透明なところは白にする
    ..drawImageRect(
      src,
      ui.Rect.fromLTWH((src.width - side) / 2, (src.height - side) / 2, side, side),
      out,
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
  final picture = recorder.endRecording();
  final small = await picture.toImage(iconPhotoSide, iconPhotoSide);
  picture.dispose();
  src.dispose();
  final raw = await small.toByteData(format: ui.ImageByteFormat.rawRgba);
  small.dispose();
  final image = img.Image.fromBytes(
    width: iconPhotoSide,
    height: iconPhotoSide,
    bytes: raw!.buffer,
    numChannels: 4,
  );
  for (final quality in const [82, 65, 45, 25]) {
    final jpeg = img.encodeJpg(image, quality: quality);
    if (jpeg.length <= iconPhotoMaxBytes) return jpeg;
  }
  throw StateError('写真を小さくできませんでした');
}
