import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../theme.dart';
import 'common.dart';
import 'mic_help.dart';

/// トランシーバーの丸いボタン。1回タップで話し始め、もう一度タップで送る。
/// [to] を渡すとその人にだけ、なければグループ全員に届く。
class TalkButton extends StatelessWidget {
  const TalkButton({super.key, this.to, this.size = 72});

  final String? to;
  final double size;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final mine = state.talking && state.talkingTo == to;
    final busy = state.talking && !mine;

    Future<void> tap() async {
      if (mine) {
        final sent = await state.endTalk();
        if (context.mounted) {
          showToast(
            context,
            !sent
                ? '短すぎたので送りませんでした（1秒以上話してください）'
                : state.lastTalkLive
                ? '話すのを終えました'
                : (to == null ? 'みんなに届けました' : '${state.memberName(to)}さんに届けました'),
          );
        }
      } else if (!busy) {
        if (!await state.startTalk(to: to) && context.mounted) await showMicHelp(context);
      }
    }

    final color = mine ? AppColors.late : AppColors.accent;
    return Semantics(
      button: true,
      label: mine ? '話し終えて送る' : 'タップして話し始める',
      child: GestureDetector(
        onTap: busy ? null : tap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: busy ? AppColors.muted : color,

          ),
          child: Icon(mine ? Icons.send_rounded : Icons.mic_none, size: size * 0.46, color: AppColors.onAccent),
        ),
      ),
    );
  }
}

/// 話している・話していないの説明文。
String talkHint(AppState state, {String? to}) {
  final mine = state.talking && state.talkingTo == to;
  final who = to == null ? 'みんな' : '${state.memberName(to)}さん';
  final live = state.liveListeners;
  if (!mine) return 'タップで話し始めます。$whoのスマホから、そのまま声が流れます';
  final partner = state.talkPartner;
  if (partner != null) return '${state.memberName(partner)}さんと会話しています。もう一度タップで終わります';
  if (live > 0) return '${to == null ? '$live人' : who}に声が流れています。もう一度タップで終わります';
  return '話しています…もう一度タップで$whoに届きます（最大${AppState.maxTalkSeconds}秒）';
}
