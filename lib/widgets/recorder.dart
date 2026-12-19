import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'common.dart';

enum RecorderPhase { idle, recording, done }

/// 録音ボタン。タップで録音開始・停止。いまは見た目だけで、実際の録音はあとでつなぐ。
class VoiceRecorder extends StatelessWidget {
  const VoiceRecorder({super.key, required this.phase, required this.onToggle, this.size = 148});

  final RecorderPhase phase;
  final VoidCallback onToggle;
  final double size;

  @override
  Widget build(BuildContext context) {
    final recording = phase == RecorderPhase.recording;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          label: recording ? '録音を停止' : '録音を開始',
          child: GestureDetector(
            onTap: onToggle,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: recording ? AppColors.danger : AppColors.accent,
                border: Border.all(color: recording ? const Color(0xFF5A2328) : AppColors.amberBg, width: 8),
              ),
              child: Icon(Icons.mic_none, size: size * 0.38, color: recording ? Colors.white : AppColors.onAccent),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(switch (phase) {
          RecorderPhase.idle => 'タップして録音',
          RecorderPhase.recording => '録音中… タップで停止',
          RecorderPhase.done => '0:08 録音できました',
        }, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        if (phase != RecorderPhase.idle) ...[const SizedBox(height: 14), const Waveform(maxHeight: 40)],
      ],
    );
  }
}

RecorderPhase nextPhase(RecorderPhase p) => p == RecorderPhase.recording ? RecorderPhase.done : RecorderPhase.recording;
