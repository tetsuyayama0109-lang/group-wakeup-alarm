import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../state/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/recorder.dart';
import 'terms_screen.dart';

/// せかいの朝クラブ：このアプリを使う人が、起きる時間帯ごとに集まるオープンチャット。
class WorldScreen extends StatefulWidget {
  const WorldScreen({super.key});

  @override
  State<WorldScreen> createState() => _WorldScreenState();
}

class _WorldScreenState extends State<WorldScreen> {
  final _text = TextEditingController();
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppScope.of(context).chooseDefaultWorldHour();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// はじめて投稿する前に、ルールに同意してもらう。
  Future<bool> _ensureRules(AppState state) async {
    if (state.worldRulesAgreed) return true;
    final ok = await showDialog<bool>(context: context, builder: (_) => const WorldRulesDialog());
    if (ok == true) state.agreeWorldRules();
    return ok == true;
  }

  Future<void> _sendText(AppState state) async {
    if (_text.text.trim().isEmpty || _sending) return;
    if (!await _ensureRules(state)) return;
    setState(() => _sending = true);
    final err = await state.postWorld(text: _text.text);
    if (!mounted) return;
    setState(() => _sending = false);
    if (err == null) {
      _text.clear();
    } else {
      showToast(context, err);
    }
  }

  Future<void> _sendVoice(AppState state) async {
    if (!await _ensureRules(state)) return;
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.sheet,
      builder: (_) => AppScope(state: state, child: const _WorldVoiceSheet()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final posts = state.worldPosts.reversed.toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('せかいの朝クラブ', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(
            tooltip: 'ルール',
            icon: const Icon(Icons.info_outline),
            onPressed: () => showDialog<bool>(context: context, builder: (_) => const WorldRulesDialog(readOnly: true)),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
            child: SegmentTabs(
              labels: [for (final h in AppState.worldHours) '$h時台'],
              selected: AppState.worldHours.indexOf(state.worldHour),
              onSelect: (i) => state.setWorldHour(AppState.worldHours[i]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              '${state.worldHour}時台に起きる人みんなのオープンチャットです。だれでも見られます。',
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ),
          if (state.worldError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Text(state.worldError!, style: const TextStyle(color: AppColors.late, fontSize: 13)),
            ),
          Expanded(
            child: posts.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        'まだ${state.worldHour}時台の投稿はありません。\n「おはよう」から始めてみましょう。',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.muted, fontSize: 14, height: 1.7),
                      ),
                    ),
                  )
                : ListView.separated(
                    reverse: true,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    itemCount: posts.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, i) => _PostTile(post: posts[i]),
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Row(
                children: [
                  IconButton.filledTonal(
                    tooltip: '声を投稿',
                    onPressed: () => _sendVoice(state),
                    icon: const Icon(Icons.mic_none),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('world-input'),
                      controller: _text,
                      maxLength: 300,
                      minLines: 1,
                      maxLines: 3,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendText(state),
                      decoration: const InputDecoration(
                        hintText: 'みんなにひとこと',
                        counterText: '',
                        border: roundInputBorder,
                        enabledBorder: roundInputBorder,
                        focusedBorder: roundInputBorder,
                        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filled(
                    tooltip: '送る',
                    onPressed: _sending ? null : () => _sendText(state),
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _timeLabel(DateTime at, DateTime now) {
  final hm = '${at.hour}:${at.minute.toString().padLeft(2, '0')}';
  final sameDay = at.year == now.year && at.month == now.month && at.day == now.day;
  return sameDay ? hm : '${at.month}/${at.day} $hm';
}

class _PostTile extends StatelessWidget {
  const _PostTile({required this.post});

  final WorldPost post;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final mine = state.isMyWorldPost(post);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      borderColor: mine ? AppColors.accent.withValues(alpha: 0.5) : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Avatar(post.name.isEmpty ? '?' : post.name.characters.first, size: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        mine ? '${post.name}（あなた）' : post.name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(_timeLabel(post.at, state.now), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                  ],
                ),
                const SizedBox(height: 4),
                if (post.isVoice)
                  OutlinedButton.icon(
                    onPressed: () => state.voice.play(post.audio!),
                    icon: const Icon(Icons.play_arrow, size: 18),
                    label: Text('声を聞く（${post.seconds}秒）'),
                  ),
                if (post.text.isNotEmpty) Text(post.text, style: const TextStyle(fontSize: 15, height: 1.5)),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'メニュー',
            icon: const Icon(Icons.more_vert, color: AppColors.muted, size: 20),
            onSelected: (v) async {
              switch (v) {
                case 'delete':
                  await state.deleteWorldPost(post);
                  if (context.mounted) showToast(context, '投稿を消しました');
                case 'report':
                  await state.reportWorld(post);
                  if (context.mounted) showToast(context, '通報しました。この投稿はもう表示されません');
                case 'block':
                  final error = await state.block(post.uid, post.name);
                  if (context.mounted) {
                    showToast(context, error ?? '${post.name}さんをブロックしました。今後この人の投稿は表示されません');
                  }
              }
            },
            itemBuilder: (_) => mine
                ? const [PopupMenuItem(value: 'delete', child: Text('自分の投稿を消す'))]
                : const [
                    PopupMenuItem(value: 'report', child: Text('通報する')),
                    PopupMenuItem(value: 'block', child: Text('この人をブロック')),
                  ],
          ),
        ],
      ),
    );
  }
}

/// 声を録って、いまの部屋に投稿する。
class _WorldVoiceSheet extends StatefulWidget {
  const _WorldVoiceSheet();

  @override
  State<_WorldVoiceSheet> createState() => _WorldVoiceSheetState();
}

class _WorldVoiceSheetState extends State<_WorldVoiceSheet> {
  late final RecorderController _rec = RecorderController(AppScope.of(context).voice);
  bool _sending = false;

  @override
  void dispose() {
    _rec.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return ListenableBuilder(
      listenable: _rec,
      builder: (context, _) {
        final done = _rec.phase == RecorderPhase.done;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${state.worldHour}時台のみんなに声を投稿',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                const Text('30秒まで。だれでも聞けるので、個人情報は話さないでください。', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                const SizedBox(height: 20),
                Center(child: VoiceRecorder(size: 110, controller: _rec)),
                const SizedBox(height: 20),
                Row(
                  children: [
                    OutlinedButton(onPressed: done ? _rec.reset : null, child: const Text('録り直す')),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: done && !_sending
                            ? () async {
                                setState(() => _sending = true);
                                final err = await state.postWorld(audio: _rec.audio, seconds: _rec.seconds);
                                if (!context.mounted) return;
                                Navigator.of(context).pop();
                                showToast(context, err ?? '声を投稿しました');
                              }
                            : null,
                        child: const Text('投稿する'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// せかいの朝クラブのルール。はじめての投稿の前に同意してもらう。
class WorldRulesDialog extends StatelessWidget {
  const WorldRulesDialog({super.key, this.readOnly = false});

  final bool readOnly;

  static const rules = [
    'だれでも見られる場所です。名前・住所・学校・勤め先など、個人がわかることは書かないでください',
    '悪口、いやがらせ、性的な内容、宣伝や勧誘は禁止です',
    'いやな投稿は「通報」「ブロック」できます。通報された投稿は確認のうえ削除し、くり返す人は使えなくすることがあります',
    '自分の投稿は、いつでも消せます',
  ];

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('せかいの朝クラブのルール'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final r in rules)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('・'),
                    Expanded(child: Text(r, style: const TextStyle(fontSize: 14, height: 1.5))),
                  ],
                ),
              ),
            TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TermsScreen())),
              child: const Text('利用規約とプライバシーポリシー'),
            ),
          ],
        ),
      ),
      actions: readOnly
          ? [TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('閉じる'))]
          : [
              TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('やめる')),
              FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('同意して投稿する')),
            ],
    );
  }
}
