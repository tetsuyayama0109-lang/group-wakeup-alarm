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
  Future<bool> start();

  /// 録音を止めて、WAVのデータを返す。何も録れていなければ null。
  Future<Uint8List?> stop();

  /// 録音を捨てる。
  Future<void> cancel();

  Future<void> play(Uint8List wav);
  Future<void> stopPlayback();

  /// あとでタップなしでも鳴らせるようにする。iPhoneのSafariでは、タップの処理の中で呼ぶ。
  void unlock();

  /// 鳴らせる状態を保つ（おやすみモード中に、ときどき呼ぶ）。
  void keepAlive();
}

/// 1秒あたりの標本数。30秒で約66万バイトなので、Firestoreの1件（1MB）に収まる。
const voiceSampleRate = 11025;

/// 録音できる長さの上限。
const maxVoiceSeconds = 30;

/// WAVの長さ（秒）。
int wavSeconds(Uint8List wav) {
  if (wav.length <= 44) return 0;
  final rate = ByteData.sublistView(wav, 24, 28).getUint32(0, Endian.little);
  return ((wav.length - 44) / (rate * 2)).ceil();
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

/// 本物のマイクとスピーカーを使う。
class DeviceVoiceIO implements VoiceIO {
  AudioRecorder? _recorder;
  AudioPlayer? _player;
  StreamSubscription<Uint8List>? _sub;
  final _pcm = BytesBuilder(copy: false);

  static const _maxBytes = voiceSampleRate * 2 * maxVoiceSeconds;

  @override
  Future<bool> start() async {
    try {
      beginWebRecording();
      final rec = _recorder ??= AudioRecorder();
      if (!await rec.hasPermission()) {
        endWebRecording();
        return false;
      }
      _pcm.clear();
      final stream = await rec.startStream(
        const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: voiceSampleRate, numChannels: 1),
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
    return wavFromPcm16(pcm.length > _maxBytes ? Uint8List.sublistView(pcm, 0, _maxBytes) : pcm);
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
  Future<void> play(Uint8List wav) async {
    // ブラウザでは Web Audio で鳴らす（タップなしでも鳴る）。使えなければ audioplayers で。
    // タップの中で呼ばれたときは、ここで鳴らせる状態にしておく（iPhoneは止まっていることがある）
    unlockWebAudio();
    if (playWebAudio(wav)) return;
    final p = _player ??= AudioPlayer();
    await p.stop();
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
  Future<bool> start() async => recording = true;

  @override
  Future<Uint8List?> stop() async {
    recording = false;
    return wavFromPcm16(Uint8List(voiceSampleRate * 2 * 3));
  }

  @override
  Future<void> cancel() async => recording = false;

  @override
  Future<void> play(Uint8List wav) async => lastPlayed = wav;

  bool unlocked = false;
  @override
  void unlock() => unlocked = true;
  @override
  void keepAlive() {}

  @override
  Future<void> stopPlayback() async {}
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
