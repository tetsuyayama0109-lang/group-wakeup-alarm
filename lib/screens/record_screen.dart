import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';

enum _Rec { idle, recording, done }

/// 寝ている人へ目覚ましボイスを送る。新しく録音するか、ライブラリから選ぶ。
class RecordScreen extends StatefulWidget {
  const RecordScreen({super.key, required this.memberId});

  final String memberId;

  @override
  State<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends State<RecordScreen> {
  int _tab = 0;
  _Rec _rec = _Rec.idle;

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
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Semantics(
                        button: true,
                        label: _rec == _Rec.recording ? '録音を停止' : '録音を開始',
                        child: GestureDetector(
                          onTap: () => setState(() => _rec = _rec == _Rec.recording ? _Rec.done : _Rec.recording),
                          child: Container(
                            width: 148,
                            height: 148,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _rec == _Rec.recording ? AppColors.danger : AppColors.accent,
                              border: Border.all(
                                color: _rec == _Rec.recording ? const Color(0xFF5A2328) : AppColors.amberBg,
                                width: 8,
                              ),
                            ),
                            child: Icon(
                              Icons.mic_none,
                              size: 56,
                              color: _rec == _Rec.recording ? Colors.white : AppColors.onAccent,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(switch (_rec) {
                        _Rec.idle => 'タップして録音',
                        _Rec.recording => '録音中… タップで停止',
                        _Rec.done => '0:08 録音できました',
                      }, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      if (_rec != _Rec.idle) ...[const SizedBox(height: 16), const Waveform(maxHeight: 48)],
                    ],
                  ),
                ),
                if (_rec == _Rec.done)
                  Row(
                    children: [
                      OutlinedButton(onPressed: () => setState(() => _rec = _Rec.idle), child: const Text('録り直す')),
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
