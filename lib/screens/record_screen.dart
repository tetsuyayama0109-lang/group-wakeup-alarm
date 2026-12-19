import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/recorder.dart';

/// 寝ている人へ目覚ましボイスを送る。新しく録音するか、ライブラリから選ぶ。
class RecordScreen extends StatefulWidget {
  const RecordScreen({super.key, required this.memberId});

  final String memberId;

  @override
  State<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends State<RecordScreen> {
  int _tab = 0;
  RecorderPhase _rec = RecorderPhase.idle;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final target = state.member(widget.memberId);

    void done(String message) {
      showToast(context, message);
      Navigator.of(context).pop();
    }

    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${target.name}さんへ目覚ましボイス', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              SegmentTabs(
                labels: const ['新しく録音', 'ライブラリから'],
                selected: _tab,
                onSelect: (i) => setState(() => _tab = i),
              ),
              const SizedBox(height: 12),
              if (_tab == 0) ...[
                const Text(
                  '録音した声が、相手のスマホでアラーム音として鳴ります。最大30秒。送った声はライブラリにも保存されます。',
                  style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.6),
                ),
                Expanded(
                  child: Center(
                    child: VoiceRecorder(phase: _rec, onToggle: () => setState(() => _rec = nextPhase(_rec))),
                  ),
                ),
                if (_rec == RecorderPhase.done)
                  Row(
                    children: [
                      OutlinedButton(
                        onPressed: () => setState(() => _rec = RecorderPhase.idle),
                        child: const Text('録り直す'),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: () {
                            state.sendNewRecording(target.id);
                            done('${target.name}さんに声を送りました。ライブラリにも保存しました');
                          },
                          child: const Text('送信する'),
                        ),
                      ),
                    ],
                  ),
              ] else
                Expanded(
                  child: ListView.separated(
                    itemCount: state.clips.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final c = state.clips[i];
                      return AppCard(
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(c.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                                  Text(
                                    '${c.lengthLabel} · ${c.by}の録音',
                                    style: const TextStyle(color: AppColors.muted, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                            FilledButton(
                              onPressed: () {
                                state.sendClip(target.id, c.id);
                                done('「${c.title}」を${target.name}さんに送りました');
                              },
                              child: const Text('これを送る'),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
