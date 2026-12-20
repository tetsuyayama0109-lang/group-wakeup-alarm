import 'dart:typed_data';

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
  late final RecorderController _rec = RecorderController(AppScope.of(context).voice);

  @override
  void dispose() {
    _rec.dispose();
    super.dispose();
  }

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
                  child: Center(child: VoiceRecorder(controller: _rec)),
                ),
                ListenableBuilder(
                  listenable: _rec,
                  builder: (context, _) => _rec.phase != RecorderPhase.done
                      ? const SizedBox.shrink()
                      : Row(
                          children: [
                            OutlinedButton(onPressed: _rec.reset, child: const Text('録り直す')),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton(
                                onPressed: () {
                                  final audio = _rec.audio;
                                  // 本番で録音データがないときは、送ったことにしない
                                  if (audio == null && state.backend != null) {
                                    showToast(context, '録音できませんでした。マイクの許可を確かめて、録り直してください');
                                    return;
                                  }
                                  final seconds = _rec.seconds;
                                  state.sendNewRecording(target.id, audio: audio, seconds: seconds);
                                  _askSave(context, state, target.name, audio, seconds);
                                },
                                child: const Text('送信する'),
                              ),
                            ),
                          ],
                        ),
                ),
              ] else if (state.libraryClips.isEmpty)
                const Expanded(
                  child: Center(
                    child: Text(
                      'ライブラリにはまだ録音がありません。\n「新しく録音」で声を録ってください。',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted, fontSize: 14, height: 1.7),
                    ),
                  ),
                )
              else
                Expanded(
                  child: ListView.separated(
                    itemCount: state.libraryClips.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final c = state.libraryClips[i];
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

/// 送ったあとに「ライブラリに保存する？」を聞く。保存しなければ、送った声は24時間で消える。
Future<void> _askSave(BuildContext context, AppState state, String name, Uint8List? audio, int seconds) async {
  final save = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (c) => AlertDialog(
      title: Text('$nameさんに声を送りました'),
      content: const Text('この声をライブラリに保存しますか？\n保存すると、あとでほかの人に送ったり、目覚まし音にしたりできます。保存しない場合、24時間で消えます。'),
      actions: [
        TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('保存しない')),
        FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('保存する')),
      ],
    ),
  );
  if (save == true) state.saveRecording(title: '$nameさんへ送った声', audio: audio, seconds: seconds);
  if (!context.mounted) return;
  showToast(context, save == true ? 'ライブラリに保存しました' : '$nameさんに声を送りました');
  Navigator.of(context).pop();
}
