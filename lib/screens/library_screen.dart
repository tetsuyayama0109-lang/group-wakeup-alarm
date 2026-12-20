import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../state/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/recorder.dart';

/// 録音ライブラリ：グループの目覚まし音に設定したり、個人に送ったりする。
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  String? _playing;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('録音ライブラリ', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          backgroundColor: const Color(0xFF0E1D22),
          builder: (_) => AppScope(state: state, child: const NewRecordingSheet()),
        ),
        backgroundColor: AppColors.accent,
        foregroundColor: AppColors.onAccent,
        icon: const Icon(Icons.mic_none),
        label: const Text('新しく録音', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
        children: [
          const Text(
            '録りためた声を、グループの目覚まし音にしたり、特定の人に送ったりできます。個人あての声がない朝は、グループの音が鳴ります。',
            style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.6),
          ),
          const SizedBox(height: 16),
          const Text(
            '標準の音',
            style: TextStyle(color: AppColors.muted, fontSize: 13, fontWeight: FontWeight.w700),
          ),
          for (final c in state.builtinClips) ...[
            const SizedBox(height: 8),
            AppCard(
              borderColor: c.id == state.groupClip.id ? AppColors.accent : null,
              child: Row(
                children: [
                  IconButton.filledTonal(
                    tooltip: '${c.title}を再生',
                    onPressed: () {
                      if (_playing == c.id) {
                        state.voice.stopPlayback();
                        setState(() => _playing = null);
                      } else if (state.playClip(c)) {
                        setState(() => _playing = c.id);
                      }
                    },
                    icon: Icon(_playing == c.id ? Icons.pause : Icons.play_arrow, color: AppColors.accent),
                    style: IconButton.styleFrom(backgroundColor: AppColors.avatar, minimumSize: const Size(44, 44)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(c.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  if (c.id == state.groupClip.id)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(999)),
                      child: const Text(
                        'グループの音',
                        style: TextStyle(color: AppColors.onAccent, fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    )
                  else
                    OutlinedButton(
                      onPressed: () {
                        state.setGroupClip(c.id);
                        showToast(context, '「${c.title}」をグループの目覚まし音にしました');
                      },
                      child: const Text('グループの音に'),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          const Text(
            '録音',
            style: TextStyle(color: AppColors.muted, fontSize: 13, fontWeight: FontWeight.w700),
          ),
          if (state.libraryClips.isEmpty) ...[
            const SizedBox(height: 20),
            const Icon(Icons.library_music_outlined, size: 48, color: AppColors.muted),
            const SizedBox(height: 12),
            const Text(
              'まだ録音がありません。\n右下の「新しく録音」から、最初の声を録ってみましょう。\n声が届いていない朝は、上で選んだ標準の音が鳴ります。',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, fontSize: 14, height: 1.7),
            ),
          ],
          for (final c in state.libraryClips) ...[
            const SizedBox(height: 10),
            AppCard(
              borderColor: c.id == state.groupClipId ? AppColors.accent : null,
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton.filledTonal(
                        tooltip: '${c.title}を再生',
                        onPressed: () {
                          if (_playing == c.id) {
                            state.voice.stopPlayback();
                            setState(() => _playing = null);
                          } else if (state.playClip(c)) {
                            setState(() => _playing = c.id);
                          } else {
                            showToast(context, 'これは見本なので音はありません。新しく録音してみてください');
                          }
                        },
                        icon: Icon(_playing == c.id ? Icons.pause : Icons.play_arrow, color: AppColors.accent),
                        style: IconButton.styleFrom(backgroundColor: AppColors.avatar, minimumSize: const Size(44, 44)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text(
                              '${_playing == c.id ? '再生中… · ' : ''}${c.lengthLabel} · ${c.by}の録音',
                              style: const TextStyle(color: AppColors.muted, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      if (c.id == state.groupClipId)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(999)),
                          child: const Text(
                            'グループの音',
                            style: TextStyle(color: AppColors.onAccent, fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            state.setGroupClip(c.id);
                            showToast(context, '「${c.title}」をグループの目覚まし音にしました');
                          },
                          child: const Text('グループの音に'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          onPressed: () =>
                              Navigator.of(context)
                                  .push(MaterialPageRoute<void>(builder: (_) => PickMemberScreen(clip: c))),
                          child: const Text('個人に送る'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// ライブラリ画面から録音して保存するシート。
class NewRecordingSheet extends StatefulWidget {
  const NewRecordingSheet({super.key});

  @override
  State<NewRecordingSheet> createState() => _NewRecordingSheetState();
}

class _NewRecordingSheetState extends State<NewRecordingSheet> {
  final _title = TextEditingController();
  late final RecorderController _rec = RecorderController(AppScope.of(context).voice);

  @override
  void dispose() {
    _title.dispose();
    _rec.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return ListenableBuilder(listenable: _rec, builder: (context, _) => _build(context, state));
  }

  Widget _build(BuildContext context, AppState state) {
    final done = _rec.phase == RecorderPhase.done;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('ライブラリに録音', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          const Text('保存した声は、あとでグループの音にしたり個人に送ったりできます。', style: TextStyle(color: AppColors.muted, fontSize: 13)),
          const SizedBox(height: 16),
          TextField(
            controller: _title,
            decoration: const InputDecoration(labelText: 'タイトル（例：おはよう！起きて〜）', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 20),
          Center(child: VoiceRecorder(size: 120, controller: _rec)),
          const SizedBox(height: 20),
          Row(
            children: [
              OutlinedButton(onPressed: done ? _rec.reset : null, child: const Text('録り直す')),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: done
                      ? () {
                          final clip = state.saveRecording(
                            title: _title.text,
                            audio: _rec.audio,
                            seconds: _rec.seconds,
                          );
                          Navigator.of(context).pop();
                          showToast(context, '「${clip.title}」をライブラリに保存しました');
                        }
                      : null,
                  child: const Text('保存する'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// ライブラリの声を送る相手を選ぶ。
class PickMemberScreen extends StatelessWidget {
  const PickMemberScreen({super.key, required this.clip});

  final VoiceClip clip;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('だれに送る？', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text('「${clip.title}」をその人のアラーム音として送ります', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
          for (final m in state.others) ...[
            const SizedBox(height: 8),
            Material(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(14),
              child: ListTile(
                minTileHeight: 64,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                leading: Avatar(m.initial, size: 40),
                title: Text(m.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                trailing: StatusPill(m.status),
                onTap: () {
                  state.sendClip(m.id, clip.id);
                  showToast(context, '「${clip.title}」を${m.name}さんに送りました');
                  Navigator.of(context).pop();
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}
