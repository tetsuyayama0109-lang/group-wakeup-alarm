import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../state/models.dart';
import '../theme.dart';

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
    final messages = state.chat;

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
                    onPressed: () => state.sendChatVoice(),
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
                        fillColor: AppColors.card,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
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
    final bg = mine ? AppColors.accent : const Color(0x14FFFFFF);
    final fg = mine ? AppColors.onAccent : AppColors.text;
    final body = message.kind == ChatKind.voice
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.play_arrow, size: 16, color: fg),
              const SizedBox(width: 6),
              Icon(Icons.graphic_eq, size: 20, color: fg),
              const SizedBox(width: 6),
              Text('声 ${message.text}', style: TextStyle(color: fg, fontSize: 12)),
            ],
          )
        : Text(message.text, style: TextStyle(color: fg, fontSize: 14, height: 1.5));
    final time = message.minute == null ? '' : formatMinute(message.minute!);
    return Column(
      crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        if (!mine && showName && message.from != null)
          Text(
            state.members.where((m) => m.id == message.from).firstOrNull?.name ?? '退出したメンバー',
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
          ],
        ),
      ],
    );
  }
}
