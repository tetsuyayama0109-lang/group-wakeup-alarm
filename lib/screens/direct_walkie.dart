import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../state/models.dart';
import '../theme.dart';
import '../widgets/talk_button.dart';
import 'call_screen.dart';

/// 1人とのトランシーバー。声はその人にだけ流れる。普通の通話にも切り替えられる。
Future<void> showDirectWalkie(BuildContext context, Member member) {
  final state = AppScope.of(context);
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.sheet,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => AppScope(
      state: state,
      child: _DirectWalkie(member: member, parent: context),
    ),
  ).whenComplete(() {
    // 話している途中で閉じたら、そこまでを送る
    if (state.talking && state.talkingTo == member.id) state.endTalk();
  });
}

class _DirectWalkie extends StatelessWidget {
  const _DirectWalkie({required this.member, required this.parent});

  final Member member;
  final BuildContext parent;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final log = state.talksWith(member.id);
    final together = state.talkPartner == member.id;
    final recent = log.length > 6 ? log.sublist(log.length - 6) : log;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${member.name}さんとトランシーバー', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              together
                  ? '2人ともオンです。そのまま普通に会話できます'
                  : 'あなたの声は${member.name}さんにだけ流れます。${member.name}さんもオンにすると、そのまま会話できます',
              style: TextStyle(color: together ? AppColors.accent : AppColors.muted, fontSize: 13),
            ),
            const SizedBox(height: 12),
            if (recent.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'まだやりとりはありません',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              )
            else
              for (final t in recent)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.play_circle_fill, color: AppColors.accent),
                  title: Text(t.from == state.myId ? 'あなた' : '${member.name}さん'),
                  subtitle: Text(
                    '${t.at.hour}:${t.at.minute.toString().padLeft(2, '0')} · ${t.seconds}秒',
                    style: const TextStyle(color: AppColors.muted),
                  ),
                  onTap: () {
                    final a = t.audio;
                    if (a != null) state.voice.play(a);
                  },
                ),
            const SizedBox(height: 12),
            Center(child: TalkButton(to: member.id, size: 96)),
            const SizedBox(height: 10),
            Text(
              talkHint(state, to: member.id),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () {
                final nav = Navigator.of(parent);
                Navigator.of(context).pop();
                switchToCall(nav, state, member.id);
              },
              icon: const Icon(Icons.call_outlined, size: 18),
              label: Text(together ? '電話に切り替える' : '通話にする（相手が出ると、同時に話せます）'),
            ),
          ],
        ),
      ),
    );
  }
}
