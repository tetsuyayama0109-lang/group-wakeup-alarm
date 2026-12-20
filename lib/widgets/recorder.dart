import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../audio/voice_io.dart';
import '../theme.dart';
import 'common.dart';
import 'mic_help.dart';

enum RecorderPhase { idle, recording, done }

/// 録音の状態。タップで録音開始・停止、30秒で自動的に止まる。
class RecorderController extends ChangeNotifier {
  RecorderController(this.io);

  final VoiceIO io;
  RecorderPhase phase = RecorderPhase.idle;
  int seconds = 0;
  Uint8List? audio;

  /// マイクが使えなかったとき true。
  bool micDenied = false;
  Timer? _timer;
  bool _busy = false;

  Future<void> toggle() async {
    if (_busy) return;
    _busy = true;
    try {
      if (phase == RecorderPhase.recording) {
        await _finish();
      } else {
        await io.stopPlayback();
        micDenied = !await io.start();
        if (micDenied) {
          notifyListeners();
          return;
        }
        phase = RecorderPhase.recording;
        seconds = 0;
        audio = null;
        _timer = Timer.periodic(const Duration(seconds: 1), (_) {
          seconds++;
          notifyListeners();
          if (seconds >= maxVoiceSeconds) _finish();
        });
        notifyListeners();
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> _finish() async {
    if (phase != RecorderPhase.recording) return;
    _timer?.cancel();
    audio = await io.stop();
    phase = audio == null ? RecorderPhase.idle : RecorderPhase.done;
    if (audio != null) seconds = wavSeconds(audio!).clamp(1, maxVoiceSeconds);
    notifyListeners();
  }

  Future<void> play() async {
    if (audio != null) await io.play(audio!);
  }

  void reset() {
    _timer?.cancel();
    if (phase == RecorderPhase.recording) io.cancel();
    phase = RecorderPhase.idle;
    seconds = 0;
    audio = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (phase == RecorderPhase.recording) io.cancel();
    io.stopPlayback();
    super.dispose();
  }
}

String _len(int s) => '0:${s.toString().padLeft(2, '0')}';

/// 録音ボタン。
class VoiceRecorder extends StatelessWidget {
  const VoiceRecorder({super.key, required this.controller, this.size = 148});

  final RecorderController controller;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final phase = controller.phase;
        final recording = phase == RecorderPhase.recording;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              button: true,
              label: recording ? '録音を停止' : '録音を開始',
              child: GestureDetector(
                onTap: controller.toggle,
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: recording ? AppColors.danger : AppColors.accent,
                    border: Border.all(color: recording ? const Color(0xFF5A2328) : AppColors.greenBg, width: 8),
                    boxShadow: [
                      BoxShadow(color: (recording ? AppColors.danger : AppColors.accent).withAlpha(90), blurRadius: 36),
                    ],
                  ),
                  child: Icon(
                    recording ? Icons.stop_rounded : Icons.mic_none,
                    size: size * 0.38,
                    color: recording ? Colors.white : AppColors.onAccent,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(switch (phase) {
              RecorderPhase.idle => controller.micDenied ? 'マイクを使えませんでした' : 'タップして録音',
              RecorderPhase.recording => '録音中 ${_len(controller.seconds)} / ${_len(maxVoiceSeconds)}',
              RecorderPhase.done => '${_len(controller.seconds)} 録音できました',
            }, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            if (controller.micDenied && phase == RecorderPhase.idle)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: TextButton.icon(
                  onPressed: () => showMicHelp(context),
                  icon: const Icon(Icons.help_outline, size: 18),
                  label: const Text('直し方を見る'),
                  style: TextButton.styleFrom(foregroundColor: AppColors.accent),
                ),
              ),
            if (phase == RecorderPhase.recording) ...[const SizedBox(height: 14), const Waveform(maxHeight: 40)],
            if (phase == RecorderPhase.done) ...[
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: controller.play,
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('聞いてみる'),
                style: TextButton.styleFrom(foregroundColor: AppColors.accent, minimumSize: const Size(44, 44)),
              ),
            ],
          ],
        );
      },
    );
  }
}
