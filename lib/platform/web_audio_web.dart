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
  _retryBlocked();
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

/// 相手のリアルタイムの声を流している1本分。
class _RemoteAudio {
  _RemoteAudio(this.stream, this.element);
  final web.MediaStream stream;
  final web.HTMLAudioElement element;
  web.AudioNode? node;
  bool stopped = false;
}

final _remotes = <_RemoteAudio>[];

/// 相手の声をどれだけ大きくするか。iPhoneのSafariは、相手の声をとても小さく流すため。
const _remoteGain = 4.0;

/// 相手のリアルタイムの声を流す。
///
/// 音を出すのは、タップで鳴らせる状態にした音の仕組み（AudioContext）で、
/// 音量を上げて（つぶれないように圧縮して）スピーカーから流す。
/// audio要素は、声を受け取り続けるためにだけ使い、消音で再生する
/// （消音なら、iPhoneでもタップなしで再生できる）。
/// まだ一度もタップされておらず AudioContext が動かないときだけ、audio要素から直接流してみる。
Object? playRemoteStream(Object stream) {
  final web.MediaStream js;
  try {
    js = (stream as dynamic).jsStream as web.MediaStream;
  } catch (_) {
    return null;
  }
  final el = web.HTMLAudioElement()
    ..autoplay = true
    ..muted = true
    ..setAttribute('playsinline', '');
  el.srcObject = js;
  web.document.body?.append(el);
  final h = _RemoteAudio(js, el);
  _remotes.add(h);
  el.play().toDart.then((_) {}, onError: (Object _) {});
  _route(h);
  return h;
}

/// 鳴らせる状態なら AudioContext で大きく流す。まだなら audio要素から直接流してみる。
void _route(_RemoteAudio h) {
  if (h.stopped) return;
  final ctx = _ctx;
  if (ctx != null && ctx.state == 'running') {
    if (h.node == null) {
      try {
        final src = ctx.createMediaStreamSource(h.stream);
        final gain = ctx.createGain()..gain.value = _remoteGain;
        final comp = ctx.createDynamicsCompressor();
        src.connect(gain);
        gain.connect(comp);
        comp.connect(ctx.destination);
        h.node = src;
      } catch (_) {}
    }
    if (h.node != null) {
      h.element.muted = true;
      return;
    }
  }
  // AudioContext がまだ使えない：audio要素から直接（止められたら次のタップで流し直す）
  h.element.muted = false;
  h.element.play().toDart.then((_) {}, onError: (Object _) {});
}

/// タップのたびに呼ばれる：鳴らせる状態になったので、大きく流す経路に切り替える。
void _retryBlocked() {
  for (final h in List.of(_remotes)) {
    _route(h);
  }
}

void stopRemoteStream(Object? handle) {
  if (handle is! _RemoteAudio) return;
  handle.stopped = true;
  _remotes.remove(handle);
  try {
    handle.node?.disconnect();
  } catch (_) {}
  handle.node = null;
  try {
    handle.element.pause();
    handle.element.srcObject = null;
    handle.element.remove();
  } catch (_) {}
}
