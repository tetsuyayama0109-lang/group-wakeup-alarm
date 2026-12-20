import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../calls/call_layer.dart';
import '../data/group_backend.dart';
import '../state/app_state.dart';
import '../state/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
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
    (Icons.radio_button_checked, 'ホーム'),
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
  ValueNotifier<String?>? _speaking;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = AppScope.of(context);
    if (identical(s, _state)) return;
    _incoming?.cancel();
    _autoSent?.cancel();
    _direct?.cancel();
    _voice?.cancel();
    _speaking?.removeListener(_onSpeaking);
    _state = s;
    _voice = s.incomingVoice.listen((from) {
      if (mounted) showToast(context, '${s.memberName(from)}さんから声が届きました');
    });
    _speaking = s.live?.speaking?..addListener(_onSpeaking);
    _incoming = s.incomingChat.listen(_onIncoming);
    _autoSent = s.talkAutoSent.listen((sent) {
      if (mounted && sent) showToast(context, '${AppState.maxTalkSeconds}秒たったので、ここまでを送りました');
    });
    _direct = s.incomingDirect.listen((t) {
      if (mounted) showToast(context, '${s.memberName(t.from)}さんから、あなただけに声が届きました');
    });
  }

  /// だれかがリアルタイムで話し始めたら知らせる
  void _onSpeaking() {
    final who = _speaking?.value;
    if (who == null || !mounted) return;
    showToast(context, '${_state?.memberName(who) ?? 'メンバー'}さんが話しています');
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
    _speaking?.removeListener(_onSpeaking);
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
            minimum: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xE60D1C20),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppColors.cardLine),
              ),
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
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => select(i),
                          child: Container(
                            height: 50,
                            decoration: BoxDecoration(
                              color: i == _index ? const Color(0x145CF2D6) : Colors.transparent,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Badge(
                                  isLabelVisible: i == chat && state.unreadChat > 0,
                                  label: Text('${state.unreadChat}'),
                                  backgroundColor: AppColors.late,
                                  child: Icon(
                                    tabs[i].$1,
                                    size: 20,
                                    color: i == _index ? AppColors.accent : AppColors.muted,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  tabs[i].$2,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: i == _index ? AppColors.accent : AppColors.muted,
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
