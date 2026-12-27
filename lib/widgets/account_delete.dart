import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'common.dart';

/// 「アカウントを削除する」。確かめてから [delete] を呼ぶ。失敗したら例外を投げてもらう。
class AccountDeleteButton extends StatefulWidget {
  const AccountDeleteButton({super.key, required this.delete});

  final Future<void> Function() delete;

  @override
  State<AccountDeleteButton> createState() => _AccountDeleteButtonState();
}

class _AccountDeleteButtonState extends State<AccountDeleteButton> {
  bool _busy = false;

  Future<void> _confirm() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('アカウントを削除しますか？'),
        content: const SingleChildScrollView(
          child: Text(
            'すべてのグループから抜けて、あなたの名前・アイコン・チャット・声・起きた記録・せかいの朝クラブへの投稿を、サーバーから消します。元に戻せません。\n\n'
            'あなた1人だけのグループは、グループごと消えます。アラームも鳴らなくなります。',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('やめる')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text('削除する'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.delete(); // うまくいけば、この画面はもう閉じている
    } catch (_) {
      if (mounted) showToast(context, '削除できませんでした。通信を確かめて、もう一度お試しください');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
    style: TextButton.styleFrom(foregroundColor: AppColors.danger),
    onPressed: _busy ? null : _confirm,
    icon: const Icon(Icons.person_remove_outlined, size: 18),
    label: Text(_busy ? '削除しています…' : 'アカウントを削除する', style: const TextStyle(fontFamily: 'NotoSansJP')),
  );
}
