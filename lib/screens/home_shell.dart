import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../calls/call_layer.dart';
import '../data/group_backend.dart';
import '../state/app_state.dart';
import '../state/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/mic_help.dart';
import 'call_screen.dart';
import 'chat_screen.dart';
import 'group_screen.dart';
import 'library_screen.dart';
import 'records_screen.dart';
import 'world_screen.dart';

/// 下のタブ：ホーム / チャット / 記録 / 世界 / ライブラリ。
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  /// ホームのボタンなどからタブを切り替える。タブの外では null。
  static HomeShellState? maybeOf(BuildContext context) => context.findAncestorStateOfType<HomeShellState>();

  @override
  State<HomeShell> createState() => HomeShellState();
}

class HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const tabs = [
    (Icons.home_filled, 'ホーム'),
    (Icons.chat_bubble_outline, 'チャット'),
    (Icons.calendar_month_outlined, '記録'),
    (Icons.public, '世界'),
    (Icons.library_music_outlined, 'ライブラリ'),
  ];

  static const chat = 1, records = 2, world = 3, library = 4;

  void select(int i) {
    setState(() => _index = i);
    if (i == chat) _state?.markChatRead();
  }

  AppState? _state;
  StreamSubscription<ChatMessage>? _incoming;
  StreamSubscription<bool>? _autoSent;
  StreamSubscription<Talk>? _direct;
  StreamSubscription<String>? _voice;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = AppScope.of(context);
    if (identical(s, _state)) return;
    _incoming?.cancel();
    _autoSent?.cancel();
    _direct?.cancel();
    _voice?.cancel();
    _state = s;
    _voice = s.incomingVoice.listen((from) {
      if (mounted) showToast(context, '${s.memberName(from)}さんから声が届きました');
    });

    _incoming = s.incomingChat.listen(_onIncoming);
    _autoSent = s.talkAutoSent.listen((sent) {
      if (mounted && sent) showToast(context, '${AppState.maxTalkSeconds}秒たったので、ここまでを送りました');
    });
    _direct = s.incomingDirect.listen((t) {
      if (mounted) showToast(context, '${s.memberName(t.from)}さんから、あなただけに声が届きました');
    });
  }

  /// チャット以外の画面を見ているときに届いたら、上にお知らせを出す
  void _onIncoming(ChatMessage m) {
    if (!mounted) return;
    if (_index == chat) {
      _state?.markChatRead();
      return;
    }
    final who = _state?.memberName(m.from) ?? 'メンバー';
    final text = m.kind == ChatKind.voice ? '声のメッセージ' : m.text;
    showToast(context, '$whoさん：$text');
  }

  @override
  void dispose() {
    _voice?.cancel();
    _incoming?.cancel();
    _autoSent?.cancel();
    _direct?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return CallLayer(
      // どこかをタップするたびに、音を鳴らせる状態にしておく（届いた声をすぐ流すため）
      child: Listener(
        onPointerDown: (_) => state.voice.unlock(),
        behavior: HitTestBehavior.translucent,
        child: Scaffold(
          body: Column(
            children: [
              if (state.live case final live?) _LiveBar(live.speaking),
              if (state.lastError != null)
                SafeArea(
                  bottom: false,
                  child: Material(
                    color: AppColors.late.withValues(alpha: 0.18),
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.wifi_off, color: AppColors.late),
                      title: const Text('保存できなかった操作があります。通信を確かめて、もう一度お試しください'),
                      trailing: IconButton(tooltip: '閉じる', icon: const Icon(Icons.close), onPressed: state.clearError),
                    ),
                  ),
                ),
              Expanded(
                child: IndexedStack(
                  index: _index,
                  children: const [GroupScreen(), ChatScreen(), RecordsScreen(), WorldScreen(), LibraryScreen()],
                ),
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            minimum: const EdgeInsets.only(bottom: 6),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
              child: Row(
                children: [
                  for (var i = 0; i < tabs.length; i++)
                    Expanded(
                      child: Semantics(
                        selected: i == _index,
                        button: true,
                        label: tabs[i].$2,
                        excludeSemantics: true,
                        child: InkWell(
                          key: ValueKey('tab-${tabs[i].$2}'),
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => select(i),
                          child: SizedBox(
                            height: 52,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Badge(
                                  isLabelVisible: i == chat && state.unreadChat > 0,
                                  label: Text('${state.unreadChat}'),
                                  backgroundColor: AppColors.late,
                                  child: Icon(
                                    tabs[i].$1,
                                    size: 25,
                                    color: i == _index ? AppColors.text : AppColors.muted,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  tabs[i].$2,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: i == _index ? AppColors.text : AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// だれかがトランシーバーで話しているあいだ、上に出す帯。「話し返す」で電話のように会話できる。
class _LiveBar extends StatelessWidget {
  const _LiveBar(this.speaking);

  final ValueNotifier<String?> speaking;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: speaking,
      builder: (context, who, _) {
        final state = AppScope.of(context);
        final together = state.talkPartner != null;
        // 相手が先に話し終えても、自分のマイクが入っている間は「やめる」を出しておく
        final talking = state.talking && (who == null || together);
        if (who == null && !talking) return const SizedBox.shrink();
        final name = who != null
            ? '${state.memberName(who)}さん'
            : state.talkingTo == null
            ? 'みんな'
            : '${state.memberName(state.talkingTo)}さん';
        return SafeArea(
          bottom: false,
          child: Material(
            color: AppColors.accent.withValues(alpha: 0.16),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 10, 8),
              child: Row(
                children: [
                  const Icon(Icons.graphic_eq, color: AppColors.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      together
                          ? '$nameと会話しています'
                          : talking
                          ? '$nameに話しています'
                          : '$nameが話しています',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (together)
                    IconButton(
                      tooltip: '電話に切り替える',
                      onPressed: () => switchToCall(Navigator.of(context), state, who!),
                      icon: const Icon(Icons.call, color: AppColors.accent),
                    ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: talking ? AppColors.late : AppColors.accent),
                    onPressed: () async {
                      if (talking) {
                        await state.endTalk();
                      } else if (!await state.startTalk(to: who) && context.mounted) {
                        await showMicHelp(context);
                      }
                    },
                    icon: Icon(talking ? Icons.mic_off : Icons.mic, size: 18),
                    label: Text(talking ? '話すのをやめる' : '話し返す'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
