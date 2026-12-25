import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../theme.dart';
import 'common.dart';

/// ホームのいちばん下の「グループを抜ける」と、作った人にだけ出る「グループを削除する」。
class GroupExitButtons extends StatefulWidget {
  const GroupExitButtons({super.key});

  @override
  State<GroupExitButtons> createState() => _GroupExitButtonsState();
}

class _GroupExitButtonsState extends State<GroupExitButtons> {
  bool _busy = false;

  Future<void> _run({
    required String title,
    required String body,
    required String action,
    required Future<String?> Function() run,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('やめる')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(c).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final error = await run();
    // うまくいけば、この画面はもう閉じている
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) showToast(context, error);
  }

  void _leave(AppState state) {
    final alone = state.members.length <= 1;
    _run(
      title: '「${state.groupName}」を抜けますか？',
      body: alone
          ? 'メンバーはあなただけなので、抜けるとグループは削除されます。チャットや録音もすべて消えて、元に戻せません。'
          : [
              'チャットや起きた記録、ライブラリに保存した録音は、グループに残ります。',
              if (state.alarmOn) 'このグループのアラームは鳴らなくなります。',
              if (state.canDeleteGroup) 'グループを削除できる人は、次に入った人に変わります。',
              'もう一度入るには、招待コードが必要です。',
            ].join('\n'),
      action: alone ? '抜けて削除する' : '抜ける',
      run: state.leaveGroup,
    );
  }

  void _delete(AppState state) => _run(
    title: '「${state.groupName}」を削除しますか？',
    body: 'メンバー${state.members.length}人全員が使えなくなります。チャット・録音・起きた記録もすべて消えて、元に戻せません。',
    action: '削除する',
    run: state.deleteGroup,
  );

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    const label = TextStyle(fontFamily: 'NotoSansJP');
    return Column(
      children: [
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: AppColors.muted),
          // メンバーを読み込むまでは、1人だけかどうかがわからないので押せない
          onPressed: _busy || !state.hasMe ? null : () => _leave(state),
          icon: const Icon(Icons.logout, size: 18),
          label: const Text('グループを抜ける', style: label),
        ),
        if (state.canDeleteGroup)
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: _busy || !state.hasMe ? null : () => _delete(state),
            icon: const Icon(Icons.delete_outline, size: 18),
            label: const Text('グループを削除する', style: label),
          ),
        const SizedBox(height: 20),
        const Divider(height: 1, color: AppColors.neutralBg),
        const SizedBox(height: 12),
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: AppColors.danger),
          onPressed: _busy ? null : () => _deleteAccount(state),
          icon: const Icon(Icons.person_off_outlined, size: 18),
          label: const Text('アカウントを削除する', style: label),
        ),
      ],
    );
  }

  void _deleteAccount(AppState state) => _run(
    title: 'アカウントを削除しますか？',
    body: 'すべてのグループから抜け、あなたのデータ（名前・アイコン・起きた記録・チャットの録音など）はすべて削除されます。この操作は元に戻せません。',
    action: 'アカウントを削除',
    run: state.deleteAccount,
  );
}
