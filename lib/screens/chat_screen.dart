import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../state/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/recorder.dart';
import '../widgets/safety.dart';

/// グループチャット。
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();

  static const _quick = ['おはよう！', '起きた？', 'えらい！', 'あと5分…'];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final messages = state.chat.where((m) => m.from == null || !state.isBlocked(m.from!)).toList();

    void send() {
      state.sendChatText(_controller.text);
      _controller.clear();
    }

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(state.groupName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            Text(
              '${state.members.length}人 · ${state.awakeCount}/${state.members.length}人 起きた',
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (messages.isEmpty)
              const Expanded(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                      'まだメッセージはありません。\n下のボタンで「おはよう！」を送ってみましょう',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted, height: 1.6),
                    ),
                  ),
                ),
              )
            else
              Expanded(
                child: ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  itemCount: messages.length,
                  itemBuilder: (context, i) {
                    final index = messages.length - 1 - i;
                    final m = messages[index];
                    final prev = index > 0 ? messages[index - 1] : null;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _Bubble(
                        message: m,
                        state: state,
                        showName: prev == null || prev.from != m.from || prev.kind == ChatKind.system,
                      ),
                    );
                  },
                ),
              ),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final q in _quick)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(44, 40), shape: const StadiumBorder()),
                        onPressed: () => state.sendChatText(q),
                        child: Text(q, style: const TextStyle(fontWeight: FontWeight.w400, fontSize: 13)),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  IconButton(
                    tooltip: '声を送る',
                    onPressed: () => showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: AppColors.sheet,
                      builder: (_) => AppScope(state: state, child: const _ChatVoiceSheet()),
                    ),
                    icon: const Icon(Icons.mic_none, color: AppColors.accent),
                    style: IconButton.styleFrom(backgroundColor: AppColors.avatar, minimumSize: const Size(44, 44)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      onSubmitted: (_) => send(),
                      textInputAction: TextInputAction.send,
                      decoration: InputDecoration(
                        hintText: 'メッセージ',
                        filled: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        border: roundInputBorder,
                        enabledBorder: roundInputBorder,
                        focusedBorder: roundInputBorder,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: '送信',
                    onPressed: send,
                    icon: const Icon(Icons.send, color: AppColors.onAccent),
                    style: IconButton.styleFrom(backgroundColor: AppColors.accent, minimumSize: const Size(44, 44)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.state, required this.showName});

  final ChatMessage message;
  final AppState state;
  final bool showName;

  @override
  Widget build(BuildContext context) {
    if (message.kind == ChatKind.system) {
      return Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(color: AppColors.neutralBg, borderRadius: BorderRadius.circular(999)),
          child: Text(message.text, style: const TextStyle(fontSize: 12, color: AppColors.neutralFg)),
        ),
      );
    }
    final mine = message.from == state.myId;
    final bg = mine ? AppColors.accent : AppColors.avatar;
    final fg = mine ? AppColors.onAccent : AppColors.text;
    final audio = message.audio;
    final body = message.kind == ChatKind.voice
        ? Semantics(
            button: audio != null,
            label: audio != null ? '声のメッセージを聞く' : null,
            child: InkWell(
              onTap: audio == null ? null : () => state.voice.play(audio),
              borderRadius: BorderRadius.circular(12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (audio != null) ...[
                    Icon(Icons.play_circle_fill, size: 26, color: fg),
                    const SizedBox(width: 6),
                  ],
                  Icon(Icons.graphic_eq, size: 20, color: fg),
                  const SizedBox(width: 6),
                  Text(
                    audio != null ? '声 ${message.text}' : '声 ${message.text}（録音なし）',
                    style: TextStyle(color: fg, fontSize: 13),
                  ),
                ],
              ),
            ),
          )
        : Text(message.text, style: TextStyle(color: fg, fontSize: 14, height: 1.5));
    final from = state.members.where((m) => m.id == message.from).firstOrNull;
    final time = message.minute == null ? '' : formatMinute(message.minute!);
    final bubble = Column(
      crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        if (!mine && showName && message.from != null)
          Text(
            from?.name ?? '退出したメンバー',
            style: const TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        const SizedBox(height: 3),
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          textDirection: mine ? TextDirection.rtl : TextDirection.ltr,
          children: [
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 250),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
                  child: body,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(time, style: const TextStyle(fontSize: 10, color: AppColors.muted)),
            if (!mine && message.from != null)
              SizedBox(
                width: 36,
                height: 36,
                child: SafetyMenu(
                  userId: message.from!,
                  name: from?.name ?? '退出したメンバー',
                  messageId: message.id,
                  size: 18,
                ),
              ),
          ],
        ),
      ],
    );
    if (mine) return bubble;
    // ほかの人のメッセージは、続けて送った分の最初にだけアイコンを出す
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 32, child: showName ? Avatar(from?.initial ?? '？', icon: from?.icon, size: 32) : null),
        const SizedBox(width: 8),
        Expanded(
          child: GestureDetector(
            onLongPressStart: message.from == null ? null : (details) {
              final pos = details.globalPosition;
              showMenu<String>(
                context: context,
                position: RelativeRect.fromLTRB(pos.dx, pos.dy, pos.dx, pos.dy),
                items: const [
                  PopupMenuItem(value: 'report', child: Text('通報する')),
                  PopupMenuItem(value: 'block', child: Text('ブロックする')),
                ],
              ).then((v) {
                if (v == null) return;
                if (v == 'report') {
                  state.reportChat(message);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('通報しました')),
                  );
                } else if (v == 'block') {
                  showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: Text('${from?.name ?? 'このメンバー'}をブロックしますか？'),
                      content: const Text('ブロックすると、この人からの通知やトランシーバーの声が届かなくなります。'),
                      actions: [
                        TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('やめる')),
                        FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: Colors.white),
                          onPressed: () => Navigator.of(c).pop(true),
                          child: const Text('ブロック'),
                        ),
                      ],
                    ),
                  ).then((ok) {
                    if (ok == true) {
                      state.blockChat(message);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('ブロックしました')),
                      );
                    }
                  });
                }
              });
            },
            child: bubble,
          ),
        ),
      ],
    );
  }
}

/// チャットに声を送る：録音して、聞いてみて、送る。
class _ChatVoiceSheet extends StatefulWidget {
  const _ChatVoiceSheet();

  @override
  State<_ChatVoiceSheet> createState() => _ChatVoiceSheetState();
}

class _ChatVoiceSheetState extends State<_ChatVoiceSheet> {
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
        final audio = _rec.audio;
        final done = _rec.phase == RecorderPhase.done && audio != null;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('チャットに声を送る', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                const Text('30秒まで。グループのみんなが聞けます。', style: TextStyle(color: AppColors.muted, fontSize: 13)),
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
                                final err = await state.sendChatVoice(audio: audio!, seconds: _rec.seconds);
                                if (!context.mounted) return;
                                if (err != null) {
                                  // 送れなかったときは閉じずに、もう一度送れるようにする
                                  setState(() => _sending = false);
                                  showToast(context, err);
                                  return;
                                }
                                Navigator.of(context).pop();
                                showToast(context, '声を送りました');
                              }
                            : null,
                        child: Text(_sending ? '送っています…' : '送る'),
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
