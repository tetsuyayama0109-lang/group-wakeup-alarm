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
  web.MediaStreamAudioSourceNode? node;
  bool stopped = false;
}

/// iPhoneのSafariが自動再生を止めた声。次のタップでもう一度流し直す。
final _blocked = <_RemoteAudio>[];

/// 相手のリアルタイムの声を流す。
///
/// iPhoneのSafariは、マイクを使っていないページでは、相手の声の自動再生を止める。
/// そのときは、すでにタップで鳴らせる状態にしてある音の仕組み（AudioContext）に
/// つないで流し、次にタップされたときに普通の再生へ戻す。
Object? playRemoteStream(Object stream) {
  final web.MediaStream js;
  try {
    js = (stream as dynamic).jsStream as web.MediaStream;
  } catch (_) {
    return null;
  }
  final el = web.HTMLAudioElement()
    ..autoplay = true
    ..setAttribute('playsinline', '');
  el.srcObject = js;
  web.document.body?.append(el);
  final h = _RemoteAudio(js, el);
  _tryPlay(h);
  return h;
}

void _tryPlay(_RemoteAudio h) {
  h.element.play().toDart.then(
    (_) {
      // 普通に流れた：AudioContext 経由のほうは外す（二重にならないように）
      _detachNode(h);
      _blocked.remove(h);
    },
    onError: (Object _) {
      if (h.stopped) return;
      if (h.node == null) {
        try {
          final ctx = _ctx ??= web.AudioContext();
          if (ctx.state != 'running') ctx.resume();
          h.node = ctx.createMediaStreamSource(h.stream)..connect(ctx.destination);
        } catch (_) {}
      }
      if (!_blocked.contains(h)) _blocked.add(h);
    },
  );
}

void _detachNode(_RemoteAudio h) {
  try {
    h.node?.disconnect();
  } catch (_) {}
  h.node = null;
}

/// タップのたびに呼ばれる：止められていた声を、普通の再生でもう一度流す。
void _retryBlocked() {
  for (final h in List.of(_blocked)) {
    _tryPlay(h);
  }
}

void stopRemoteStream(Object? handle) {
  if (handle is! _RemoteAudio) return;
  handle.stopped = true;
  _blocked.remove(handle);
  _detachNode(handle);
  try {
    handle.element.pause();
    handle.element.srcObject = null;
    handle.element.remove();
  } catch (_) {}
}
