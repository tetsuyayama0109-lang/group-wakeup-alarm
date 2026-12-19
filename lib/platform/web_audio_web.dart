import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

web.AudioContext? _ctx;
web.AudioBufferSourceNode? _current;

/// 音を鳴らせるようにする。iPhoneでは、タップの処理の中で呼ばないと効かない。
/// 一度鳴らせる状態にすると、そのあとはタップなしでも鳴らせる（画面がついているあいだ）。
void unlockWebAudio() {
  try {
    // iOS 17以降：マナースイッチに関係なく、音楽と同じように鳴らす
    final session = web.window.navigator.getProperty<JSObject?>('audioSession'.toJS);
    session?.setProperty('type'.toJS, 'playback'.toJS);
  } catch (_) {}
  try {
    final ctx = _ctx ??= web.AudioContext();
    ctx.resume();
    _playSilence(ctx);
  } catch (_) {}
}

void _playSilence(web.AudioContext ctx) {
  final buf = ctx.createBuffer(1, 1, 22050);
  final src = ctx.createBufferSource()
    ..buffer = buf
    ..connect(ctx.destination);
  src.start();
}

bool get webAudioReady => _ctx != null && _ctx!.state == 'running';

bool playWebAudio(Uint8List wav) {
  final ctx = _ctx;
  if (ctx == null) return false;
  if (ctx.state != 'running') ctx.resume();
  stopWebAudio();
  final copy = Uint8List.fromList(wav);
  ctx.decodeAudioData(copy.buffer.toJS).toDart.then((buffer) {
    final src = ctx.createBufferSource()
      ..buffer = buffer
      ..connect(ctx.destination);
    _current = src;
    src.start();
  });
  return true;
}

void stopWebAudio() {
  try {
    _current?.stop();
  } catch (_) {}
  _current = null;
}

void keepWebAudioAlive() {
  final ctx = _ctx;
  if (ctx == null) return;
  try {
    if (ctx.state != 'running') ctx.resume();
    _playSilence(ctx);
  } catch (_) {}
}
