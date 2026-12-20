import 'dart:math';
import 'dart:typed_data';

import 'voice_io.dart';

/// アプリに入っている標準のアラーム音。声がない朝や、グループの音に選んだときに鳴る。
/// 録音ファイルは使わず、その場で音を作る（著作権の心配がない、オリジナルの音）。
class BuiltinSound {
  const BuiltinSound(this.id, this.title, this.seconds, this._make);

  final String id;
  final String title;
  final int seconds;
  final Int16List Function(int rate) _make;

  Uint8List wav() => _cache[id] ??= wavFromPcm16(_make(_rate).buffer.asUint8List(), sampleRate: _rate);

  static const _rate = 22050;
  static final _cache = <String, Uint8List>{};

  static bool isBuiltin(String id) => id.startsWith('builtin:');
}

const defaultSoundId = 'builtin:beep';

final builtinSounds = <BuiltinSound>[
  BuiltinSound(defaultSoundId, '電子音', 3, _beep),
  BuiltinSound('builtin:chime', 'チャイム', 4, _chime),
  BuiltinSound('builtin:bell', 'ベル', 4, _bell),
  BuiltinSound('builtin:sunrise', 'やさしい朝', 6, _sunrise),
];

BuiltinSound? builtinSound(String id) => builtinSounds.where((s) => s.id == id).firstOrNull;

int _clip(double v) => v.clamp(-32767, 32767).round();

// ピピピッ、を1秒ごとに
Int16List _beep(int rate) {
  final s = Int16List(rate * 3);
  for (var i = 0; i < s.length; i++) {
    final t = i / rate;
    final inSecond = t % 1.0;
    final on = inSecond ~/ 0.15 < 3 && (inSecond % 0.15) < 0.1;
    s[i] = on ? _clip(sin(2 * pi * 880 * t) * 12000) : 0;
  }
  return s;
}

// 4つの音で上がっていくチャイム
Int16List _chime(int rate) {
  const notes = [659.25, 783.99, 987.77, 1318.51];
  final s = Int16List(rate * 4);
  for (var n = 0; n < notes.length; n++) {
    final start = (n * 0.45 * rate).round();
    for (var i = 0; start + i < s.length; i++) {
      final t = i / rate;
      final env = exp(-t * 2.2);
      final v = (sin(2 * pi * notes[n] * t) + 0.3 * sin(2 * pi * notes[n] * 2 * t)) * env * 7000;
      s[start + i] = _clip(s[start + i] + v);
    }
  }
  return s;
}

// 金属のベルを2回ずつ
Int16List _bell(int rate) {
  final s = Int16List(rate * 4);
  const partials = [1.0, 2.76, 5.4, 8.93];
  const strikes = [0.0, 0.25, 2.0, 2.25];
  for (final at in strikes) {
    final start = (at * rate).round();
    for (var i = 0; start + i < s.length; i++) {
      final t = i / rate;
      var v = 0.0;
      for (var k = 0; k < partials.length; k++) {
        v += sin(2 * pi * 523.25 * partials[k] * t) * exp(-t * (2.5 + k * 2)) / (k + 1);
      }
      s[start + i] = _clip(s[start + i] + v * 6000);
    }
  }
  return s;
}

// だんだん大きくなる、やわらかい和音
Int16List _sunrise(int rate) {
  const chord = [261.63, 329.63, 392.0, 523.25];
  final s = Int16List(rate * 6);
  for (var i = 0; i < s.length; i++) {
    final t = i / rate;
    final swell = min(1.0, t / 4) * (0.6 + 0.4 * sin(2 * pi * 0.5 * t).abs());
    var v = 0.0;
    for (final f in chord) {
      v += sin(2 * pi * f * t);
    }
    s[i] = _clip(v / chord.length * swell * 14000);
  }
  return s;
}
