import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:record/record.dart';

import '../platform/web_audio.dart';

/// 声の録音と再生。
///
/// 録音は 16bit・モノラルのPCMをそのまま受け取り、WAVにしてから保存する。
/// WAVならiPhone・Android・ブラウザのどれでも再生でき、目覚まし音にも使える。
abstract class VoiceIO {
  /// 録音を始める。マイクが使えなければ false。
  /// [system] は、iPhoneのトランシーバーが音の準備をしているとき（アプリから音の設定を変えない）。
  Future<bool> start({bool system = false});

  /// 録音を止めて、WAVのデータを返す。何も録れていなければ null。
  Future<Uint8List?> stop();

  /// 録音を捨てる。
  Future<void> cancel();

  /// 鳴らす。[loop] なら [stopPlayback] を呼ぶまでくり返す（アラーム）。
  Future<void> play(Uint8List wav, {bool loop = false});
  Future<void> stopPlayback();

  /// あとでタップなしでも鳴らせるようにする。iPhoneのSafariでは、タップの処理の中で呼ぶ。
  void unlock();

  /// 鳴らせる状態を保つ（おやすみモード中に、ときどき呼ぶ）。
  void keepAlive();
}

/// 1秒あたりの標本数。16000なら声の高い音まで入って、はっきり聞こえる。
/// 30秒で約96万バイトなので、Firestoreの1件（1MB）に収まる。
const voiceSampleRate = 16000;

/// 録音できる長さの上限。
const maxVoiceSeconds = 30;

/// WAVの長さ（秒）。
int wavSeconds(Uint8List wav) {
  if (wav.length <= 44) return 0;
  final rate = ByteData.sublistView(wav, 24, 28).getUint32(0, Endian.little);
  return ((wav.length - 44) / (rate * 2)).ceil();
}

/// WAVの長さ（ミリ秒まで）。読めない形なら0。
Duration wavDuration(Uint8List wav) {
  if (wav.length <= 44) return Duration.zero;
  final h = ByteData.sublistView(wav, 0, 44);
  final rate = h.getUint32(24, Endian.little);
  final blockAlign = h.getUint16(32, Endian.little);
  if (rate == 0 || blockAlign == 0) return Duration.zero;
  return Duration(microseconds: ((wav.length - 44) / blockAlign / rate * 1e6).round());
}

/// 16bit・モノラルのPCMにWAVの見出しを付ける。
Uint8List wavFromPcm16(Uint8List pcm, {int sampleRate = voiceSampleRate}) {
  final header = ByteData(44);
  void ascii(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      header.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  header.setUint32(4, 36 + pcm.length, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  header
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little) // PCM
    ..setUint16(22, 1, Endian.little) // モノラル
    ..setUint32(24, sampleRate, Endian.little)
    ..setUint32(28, sampleRate * 2, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  header.setUint32(40, pcm.length, Endian.little);
  return (BytesBuilder(copy: false)
        ..add(header.buffer.asUint8List())
        ..add(pcm))
      .takeBytes();
}

/// 小さく録れた声を、聞きやすい大きさまで上げる（16bitのPCM）。
/// 音割れしないように一番大きいところを基準にし、雑音まで大きくしすぎないよう4倍までにする。
Uint8List louderVoice(Uint8List pcm) {
  final n = pcm.length ~/ 2;
  if (n == 0) return pcm;
  final d = ByteData.sublistView(pcm);
  var peak = 0;
  for (var i = 0; i < n; i++) {
    final v = d.getInt16(i * 2, Endian.little).abs();
    if (v > peak) peak = v;
  }
  if (peak < 300) return pcm; // ほぼ無音なら、そのまま
  final gain = min(29000 / peak, 4.0);
  if (gain < 1.1) return pcm;
  final out = Uint8List(n * 2);
  final o = ByteData.sublistView(out);
  for (var i = 0; i < n; i++) {
    final v = (d.getInt16(i * 2, Endian.little) * gain).round().clamp(-32768, 32767);
    o.setInt16(i * 2, v, Endian.little);
  }
  return out;
}

/// 本物のマイクとスピーカーを使う。
class DeviceVoiceIO implements VoiceIO {
  AudioRecorder? _recorder;
  AudioPlayer? _player;
  StreamSubscription<Uint8List>? _sub;
  final _pcm = BytesBuilder(copy: false);

  static const _maxBytes = voiceSampleRate * 2 * maxVoiceSeconds;

  @override
  Future<bool> start({bool system = false}) async {
    try {
      beginWebRecording();
      final rec = _recorder ??= AudioRecorder();
      if (!await rec.hasPermission()) {
        endWebRecording();
        return false;
      }
      await rec.ios?.manageAudioSession(!system);
      _pcm.clear();
      final stream = await rec.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: voiceSampleRate,
          numChannels: 1,
          // こだま消し・雑音消し・音量の自動調整
          echoCancel: true,
          noiseSuppress: true,
          autoGain: true,
        ),
      );
      _sub = stream.listen((chunk) {
        if (_pcm.length < _maxBytes) _pcm.add(chunk);
      });
      return true;
    } catch (_) {
      endWebRecording();
      return false;
    }
  }

  @override
  Future<Uint8List?> stop() async {
    try {
      await _recorder?.stop();
    } catch (_) {}
    endWebRecording();
    await _sub?.cancel();
    _sub = null;
    final pcm = _pcm.takeBytes();
    if (pcm.isEmpty) return null;
    return wavFromPcm16(louderVoice(pcm.length > _maxBytes ? Uint8List.sublistView(pcm, 0, _maxBytes) : pcm));
  }

  @override
  Future<void> cancel() async {
    await stop();
  }

  @override
  void unlock() => unlockWebAudio();

  @override
  void keepAlive() => keepWebAudioAlive();

  @override
  Future<void> play(Uint8List wav, {bool loop = false}) async {
    // ブラウザでは Web Audio で鳴らす（タップなしでも鳴る）。使えなければ audioplayers で。
    // タップの中で呼ばれたときは、ここで鳴らせる状態にしておく（iPhoneは止まっていることがある）
    // （声が届いたときなど、タップの外からも呼ばれるので、怪しいときの作り直しはしない）
    unlockWebAudio(inTap: false);
    if (playWebAudio(wav, loop: loop)) return;
    final p = _player ??= AudioPlayer();
    await p.stop();
    await p.setReleaseMode(loop ? ReleaseMode.loop : ReleaseMode.release);
    await p.play(BytesSource(wav, mimeType: 'audio/wav'));
  }

  @override
  Future<void> stopPlayback() async {
    stopWebAudio();
    await _player?.stop();
  }
}

/// テスト用。マイクを使わず、短い無音を録ったことにする。
class FakeVoiceIO implements VoiceIO {
  bool recording = false;
  Uint8List? lastPlayed;

  @override
  Future<bool> start({bool system = false}) async => recording = true;

  @override
  Future<Uint8List?> stop() async {
    recording = false;
    return wavFromPcm16(Uint8List(voiceSampleRate * 2 * 3));
  }

  @override
  Future<void> cancel() async => recording = false;

  /// 最後にくり返しで鳴らしたか。
  bool lastLooped = false;

  /// [stopPlayback] で止めたあとか。
  bool stopped = false;

  @override
  Future<void> play(Uint8List wav, {bool loop = false}) async {
    lastPlayed = wav;
    lastLooped = loop;
    stopped = false;
  }

  bool unlocked = false;
  @override
  void unlock() => unlocked = true;
  @override
  void keepAlive() {}

  @override
  Future<void> stopPlayback() async => stopped = true;
}

/// WAV（16bit・モノラル）のうしろに無音を足す。くり返し鳴らすときの間にする。
/// 形がちがうWAVなら、そのまま返す。
Uint8List withTrailingSilence(Uint8List wav, Duration gap) {
  if (wav.length <= 44) return wav;
  final h = ByteData.sublistView(wav, 0, 44);
  final channels = h.getUint16(22, Endian.little);
  final bits = h.getUint16(34, Endian.little);
  if (channels != 1 || bits != 16) return wav;
  final rate = h.getUint32(24, Endian.little);
  final pcm = Uint8List.sublistView(wav, 44);
  final pad = Uint8List(rate * gap.inMilliseconds ~/ 1000 * 2);
  return wavFromPcm16((BytesBuilder(copy: false)
        ..add(pcm)
        ..add(pad))
      .takeBytes(), sampleRate: rate);
}

/// 電話の着信音（やさしい木琴の音、3秒でひと回り）。
Uint8List ringtoneWav() {
  const rate = voiceSampleRate;
  final out = Float64List(rate * 3);
  // 鳴り始める時刻（秒）と高さ（Hz）
  const notes = [
    (0.0, 783.99), (0.18, 987.77), (0.36, 1174.66), (0.54, 1567.98), //
    (0.90, 783.99), (1.08, 987.77), (1.26, 1174.66), (1.44, 1567.98),
  ];
  for (final (at, hz) in notes) {
    final from = (at * rate).round();
    for (var i = from; i < out.length; i++) {
      final t = (i - from) / rate;
      final fade = exp(-5 * t) * min(t / 0.004, 1.0);
      out[i] += fade * (sin(2 * pi * hz * t) + 0.25 * sin(2 * pi * hz * 4 * t) * exp(-20 * t));
    }
  }
  final samples = Int16List(out.length);
  for (var i = 0; i < out.length; i++) {
    samples[i] = (out[i] * 11000).round().clamp(-32768, 32767);
  }
  return wavFromPcm16(samples.buffer.asUint8List());
}

/// 声がないときに鳴らす電子音（ピピピッ・ピピピッ、約3秒）。
Uint8List alarmBeepWav() {
  const rate = voiceSampleRate;
  final samples = Int16List(rate * 3);
  for (var i = 0; i < samples.length; i++) {
    final t = i / rate;
    final inSecond = t % 1.0;
    // 1秒の中で 0.1秒鳴って0.05秒休むを3回
    final slot = inSecond ~/ 0.15;
    final on = slot < 3 && (inSecond % 0.15) < 0.1;
    samples[i] = on ? (sin(2 * pi * 880 * t) * 12000).round() : 0;
  }
  return wavFromPcm16(samples.buffer.asUint8List());
}
