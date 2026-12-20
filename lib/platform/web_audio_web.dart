import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

web.AudioContext? _ctx;
web.AudioBufferSourceNode? _current;

/// 録音中か。iPhone（iOS 17以降）は「再生だけ」の設定だとマイクが止まるので、録音中は切り替える。
bool _recording = false;

void _setSessionType(String type) {
  try {
    final session = web.window.navigator.getProperty<JSObject?>('audioSession'.toJS);
    session?.setProperty('type'.toJS, type.toJS);
  } catch (_) {}
}

/// 録音を始める前に呼ぶ（マイクを使えるようにする）。
void beginWebRecording() {
  _recording = true;
  _setSessionType('play-and-record');
}

/// 録音が終わったら呼ぶ（マナースイッチに関係なく鳴る設定に戻す）。
void endWebRecording() {
  _recording = false;
  _setSessionType('playback');
}

/// 音を鳴らせるようにする。iPhoneでは、タップの処理の中で呼ばないと効かない。
/// 一度鳴らせる状態にすると、そのあとはタップなしでも鳴らせる（画面がついているあいだ）。
void unlockWebAudio() {
  // iOS 17以降：マナースイッチに関係なく、音楽と同じように鳴らす（録音中はマイクのため切り替えない）
  if (!_recording) _setSessionType('playback');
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
