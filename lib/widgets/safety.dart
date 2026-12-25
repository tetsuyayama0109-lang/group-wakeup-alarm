import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../state/models.dart';
import '../theme.dart';
import 'common.dart';

/// 「…」を押すと出る、通報とブロックのメニュー。[messageId] があれば、そのメッセージを通報する。
class SafetyMenu extends StatelessWidget {
  const SafetyMenu({super.key, required this.userId, required this.name, this.messageId, this.size = 20});

  final String userId;
  final String name;
  final String? messageId;
  final double size;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final blocked = state.isBlocked(userId);
    return PopupMenuButton<String>(
      tooltip: '$nameさんの通報・ブロック',
      icon: Icon(Icons.more_horiz, color: AppColors.muted, size: size),
      onSelected: (v) => switch (v) {
        'report' => _report(context, state),
        'block' => _block(context, state),
        _ => _unblock(context, state),
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: 'report', child: Text(messageId == null ? '通報する' : 'このメッセージを通報する')),
        blocked
            ? const PopupMenuItem(value: 'unblock', child: Text('ブロックを解除する'))
            : const PopupMenuItem(value: 'block', child: Text('この人をブロックする')),
      ],
    );
  }

  Future<void> _report(BuildContext context, AppState state) async {
    // メッセージを消したあとはこのメニューも画面から消えるので、お知らせの出し先を先に取っておく
    final messenger = ScaffoldMessenger.of(context);
    final reason = await showDialog<ReportReason>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text('$nameさんを通報する理由'),
        children: [
          for (final r in ReportReason.values)
            SimpleDialogOption(
              onPressed: () => Navigator.of(c).pop(r),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              child: Text(r.label, style: const TextStyle(fontSize: 15)),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: Text('通報したことは、相手には知らされません', style: TextStyle(color: AppColors.muted, fontSize: 12)),
          ),
        ],
      ),
    );
    if (reason == null) return;
    final error = await state.report(userId, reason, messageId: messageId);
    _toast(messenger, error ?? '通報しました。運営が確認します');
  }

  Future<void> _block(BuildContext context, AppState state) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('$nameさんをブロックしますか？'),
        content: const Text('この人のチャットは見えなくなり、声・トランシーバー・電話・通知も届かなくなります。相手には知らされません。\nあとから解除できます。'),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('やめる')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text('ブロックする'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    _toast(messenger, await state.block(userId, name) ?? '$nameさんをブロックしました');
  }

  Future<void> _unblock(BuildContext context, AppState state) async {
    final messenger = ScaffoldMessenger.of(context);
    _toast(messenger, await state.unblock(userId) ?? '$nameさんのブロックを解除しました');
  }

  static void _toast(ScaffoldMessengerState messenger, String message) {
    if (!messenger.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 3)));
  }
}

/// ブロックした人の一覧。ここから解除できる（グループを抜けた人や、せかいの朝クラブの人も）。
Future<void> showBlockedSheet(
  BuildContext context, {
  required Future<Map<String, String>> Function() load,
  required Future<void> Function(String id) unblock,
}) => showModalBottomSheet<void>(
  context: context,
  backgroundColor: AppColors.sheet,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => _BlockedSheet(load: load, unblock: unblock),
);

class _BlockedSheet extends StatefulWidget {
  const _BlockedSheet({required this.load, required this.unblock});

  final Future<Map<String, String>> Function() load;
  final Future<void> Function(String id) unblock;

  @override
  State<_BlockedSheet> createState() => _BlockedSheetState();
}

class _BlockedSheetState extends State<_BlockedSheet> {
  Map<String, String>? _people;
  String? _error;
  String? _busy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await widget.load();
      if (mounted) setState(() => _people = p);
    } catch (_) {
      if (mounted) setState(() => _error = '読み込めませんでした。通信を確かめて、もう一度お試しください');
    }
  }

  Future<void> _unblock(String id) async {
    setState(() {
      _busy = id;
      _error = null;
    });
    try {
      await widget.unblock(id).timeout(const Duration(seconds: 15));
      if (mounted) setState(() => _people = {..._people!}..remove(id));
    } catch (_) {
      if (mounted) setState(() => _error = '解除できませんでした。通信を確かめて、もう一度お試しください');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final people = _people;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            const Text('ブロックした人', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            if (_error != null) Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 13)),
            if (people == null && _error == null)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (people != null && people.isEmpty)
              const Text('ブロックしている人はいません', style: TextStyle(color: AppColors.muted, fontSize: 13)),
            for (final MapEntry(key: id, value: name) in (people ?? const <String, String>{}).entries)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Avatar(name.isEmpty ? '？' : name.characters.first, size: 36),
                title: Text(name.isEmpty ? '名前のわからない人' : name, overflow: TextOverflow.ellipsis),
                trailing: OutlinedButton(
                  onPressed: _busy == null ? () => _unblock(id) : null,
                  child: const Text('解除する'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
