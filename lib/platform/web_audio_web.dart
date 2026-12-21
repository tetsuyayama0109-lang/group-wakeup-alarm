import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

web.AudioContext? _ctx;
web.AudioBufferSourceNode? _current;

/// いまの AudioContext を作った時刻。
DateTime? _ctxMadeAt;

/// ほかの画面（Googleログインの画面など）から戻ってきた。次のタップで AudioContext を作り直す。
/// iPhoneでは、裏に回ったあと AudioContext が「動いている」と言いながら無音のままになることがある。
/// 電話は audio要素で鳴らすので聞こえるのに、声やトランシーバーだけ聞こえなくなる原因になる。
bool _stale = false;
bool _watching = false;

/// いま鳴らしている音（作り直したときに、アラームを鳴らし直すため）。
Uint8List? _playingWav;
bool _playingLoop = false;

void _watchVisibility() {
  if (_watching) return;
  _watching = true;
  try {
    web.document.addEventListener(
      'visibilitychange',
      ((web.Event _) {
        if (web.document.visibilityState == 'visible') _stale = true;
      }).toJS,
    );
  } catch (_) {}
}

/// 次のタップで音の仕組みを作り直す（Googleログインの画面から戻ったときなど）。
void markWebAudioStale() => _stale = true;

/// 予備の鳴らし方（audio要素）。ホーム画面から開いたiPhoneでは、AudioContext が
/// 止まったまま（interrupted）になって音が出ないことがあるため、そのときはこちらで鳴らす。
/// タップの中で一度鳴らしておくと、そのあとはタップなしでも鳴らせる。
web.HTMLAudioElement? _el;
String? _elUrl;

/// 無音のWAV（0.05秒）。audio要素をタップの中で鳴らせる状態にするのに使う。
Uint8List _silentWav() {
  const rate = 8000, n = 400;
  final b = ByteData(44 + n * 2);
  void s4(int o, String t) {
    for (var i = 0; i < 4; i++) {
      b.setUint8(o + i, t.codeUnitAt(i));
    }
  }

  s4(0, 'RIFF');
  b.setUint32(4, 36 + n * 2, Endian.little);
  s4(8, 'WAVE');
  s4(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 1, Endian.little);
  b.setUint32(24, rate, Endian.little);
  b.setUint32(28, rate * 2, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  s4(36, 'data');
  b.setUint32(40, n * 2, Endian.little);
  return b.buffer.asUint8List();
}

void _setElSource(Uint8List wav) {
  final el = _el;
  if (el == null) return;
  final old = _elUrl;
  final blob = web.Blob([wav.toJS].toJS, web.BlobPropertyBag(type: 'audio/wav'));
  final url = web.URL.createObjectURL(blob);
  _elUrl = url;
  el.src = url;
  if (old != null) web.URL.revokeObjectURL(old);
}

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
///
/// [inTap] は、本当にタップの処理の中から呼ばれたか。タップの外で作り直すと、新しい方は鳴らせない
/// （無音になる）ので、「動いているように見えるが怪しい」ときの作り直しはタップの中だけで行う。
void unlockWebAudio({bool inTap = true}) {
  _watchVisibility();
  // iOS 17以降：マナースイッチに関係なく、音楽と同じように鳴らす（録音中はマイクのため切り替えない）
  if (!_recording) _setSessionType('playback');
  var remade = false;
  try {
    var ctx = _ctx;
    final made = _ctxMadeAt;
    final settled = made != null && DateTime.now().difference(made) > const Duration(milliseconds: 1500);
    // 次のときは作り直す：
    // ・閉じた／止まったまま（ホーム画面から開いたiPhoneで、裏に回ると interrupted のまま戻らない）
    // ・タップの中で：作ってしばらくたつのに動いていない（resume が効かない）
    // ・タップの中で：ほかの画面から戻ってきた（動いているように見えて無音のことがある）
    final suspicious = inTap && ((settled && ctx?.state != 'running') || _stale);
    if (ctx != null && (ctx.state == 'closed' || ctx.state == 'interrupted' || suspicious)) {
      try {
        ctx.close();
      } catch (_) {}
      ctx = null;
    }
    if (inTap) _stale = false;
    if (ctx == null) {
      remade = _ctx != null;
      ctx = web.AudioContext();
      _ctxMadeAt = DateTime.now();
    }
    _ctx = ctx;
    ctx.resume();
    _playSilence(ctx);
  } catch (_) {}
  // 予備の audio要素も、タップの中で一度鳴らしておく
  try {
    final el = _el ??= (web.HTMLAudioElement()..setAttribute('playsinline', ''));
    if (_current == null && el.paused) {
      el.loop = false;
      _setElSource(_silentWav());
      el.play().toDart.catchError((Object _) => null);
    }
  } catch (_) {}
  // 作り直したら、鳴らし続けていた音（アラーム）を新しい仕組みで鳴らし直す
  final wav = _playingWav;
  if (remade && wav != null && _playingLoop) playWebAudio(wav, loop: true);
  _retryBlocked();
}

void _playSilence(web.AudioContext ctx) {
  final buf = ctx.createBuffer(1, 1, 22050);
  final src = ctx.createBufferSource()
    ..buffer = buf
    ..connect(ctx.destination);
  src.start();
}

bool get webAudioReady => (_ctx != null && _ctx!.state == 'running') || _el != null;

/// 鳴らす。[loop] なら止めるまでくり返す（アラーム）。
bool playWebAudio(Uint8List wav, {bool loop = false}) {
  final ctx = _ctx;
  if (ctx == null && _el == null) return false;
  stopWebAudio();
  _playingWav = wav;
  _playingLoop = loop;
  if (ctx != null && ctx.state != 'running') ctx.resume();
  // AudioContext が動いていれば、そちらで鳴らす（マナーモードでも鳴る）。
  // 動いていなければ（ホーム画面から開いたiPhoneで起きる）、audio要素で鳴らす。
  if (ctx != null && ctx.state == 'running') {
    final copy = Uint8List.fromList(wav);
    ctx
        .decodeAudioData(copy.buffer.toJS)
        .toDart
        .then((buffer) {
          // 読み込んでいる間に止められた・別の音に替わった
          if (!identical(_playingWav, wav)) return;
          final src = ctx.createBufferSource()
            ..buffer = buffer
            ..loop = loop
            ..connect(ctx.destination);
          _current = src;
          src.start();
        })
        .catchError((Object _) => _playWithElement(wav, loop));
  } else {
    _playWithElement(wav, loop);
  }
  return true;
}

void _playWithElement(Uint8List wav, bool loop) {
  final el = _el;
  if (el == null) return;
  try {
    _setElSource(Uint8List.fromList(wav));
    el.loop = loop;
    el.currentTime = 0;
    el.play().toDart.catchError((Object _) => null);
  } catch (_) {}
}

void stopWebAudio() {
  _playingWav = null;
  _playingLoop = false;
  try {
    _current?.stop();
  } catch (_) {}
  _current = null;
  try {
    _el?.pause();
  } catch (_) {}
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

  /// [node] をつないだ AudioContext（作り直されたら、新しい方につなぎ直す）。
  web.AudioContext? ctx;
  bool stopped = false;

  /// 実際に聞こえる経路で流れているか。
  bool audible = false;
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
    // AudioContext が作り直されていたら、古い方（もう音が出ない）からはずす
    if (h.node != null && !identical(h.ctx, ctx)) {
      try {
        h.node?.disconnect();
      } catch (_) {}
      h.node = null;
    }
    if (h.node == null) {
      try {
        final src = ctx.createMediaStreamSource(h.stream);
        final gain = ctx.createGain()..gain.value = _remoteGain;
        final comp = ctx.createDynamicsCompressor();
        src.connect(gain);
        gain.connect(comp);
        comp.connect(ctx.destination);
        h.node = src;
        h.ctx = ctx;
      } catch (_) {}
    }
    if (h.node != null) {
      h.element.muted = true;
      h.audible = true;
      return;
    }
  }
  // AudioContext がまだ使えない：audio要素から直接（止められたら次のタップで流し直す）
  h.element.muted = false;
  h.element.play().toDart.then((_) => h.audible = !h.stopped, onError: (Object _) => h.audible = false);
}

/// [playRemoteStream] で流し始めた声が、実際に聞こえる経路で流れているか。
bool remoteAudible(Object? handle) => handle is _RemoteAudio && handle.audible;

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
