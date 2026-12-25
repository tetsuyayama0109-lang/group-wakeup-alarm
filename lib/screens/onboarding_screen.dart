import 'package:material_ui/material_ui.dart';

import '../state/models.dart';
import '../theme.dart';
import 'terms_screen.dart';
import '../widgets/time_wheel.dart';
import '../widgets/account_delete.dart';
import '../widgets/common.dart';

/// はじめての人：名前と起きる時刻を決めて、グループを作るか招待コードで入る。
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.onCreate,
    required this.onJoin,
    this.onGoogle,
    this.onApple,
    this.startWithJoin = false,
    this.onDeleteAccount,
    this.notice,
  });

  /// アカウントを削除する（グループは抜けたが、データが残っている人）。失敗したら例外を投げる。
  final Future<void> Function()? onDeleteAccount;

  /// 開いたときに上に出すお知らせ（「アカウントを削除しました」など）。
  final String? notice;

  /// 最初から「招待コードで入る」を選んでおく。
  final bool startWithJoin;

  /// Googleでログインする（前に使っていた人）。うまくいかなければ、画面に出す一言を返す。
  final Future<String?> Function()? onGoogle;

  /// Appleでログインする（前に使っていた人）。うまくいかなければ、画面に出す一言を返す。
  final Future<String?> Function()? onApple;

  /// グループを作る。失敗したら例外を投げる。
  final Future<void> Function({required String groupName, required String myName, required int plannedMinute}) onCreate;

  /// 招待コードで入る。コードが見つからなければ false。
  final Future<bool> Function({required String code, required String myName, required int plannedMinute}) onJoin;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _name = TextEditingController();
  final _group = TextEditingController();
  final _code = TextEditingController();
  TimeOfDay _wake = const TimeOfDay(hour: 7, minute: 0);
  int _mode = 0; // 0: 作る 1: 参加
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.startWithJoin) _mode = 1;
    // 招待リンク（?code=XXXXXX）から開いたら、「招待コードで入る」にコードを入れておく
    final code = Uri.base.queryParameters['code']?.trim().toUpperCase();
    if (code != null && code.isNotEmpty) {
      _mode = 1;
      _code.text = code;
    }
  }

  void _clearError(String _) {
    if (_error != null) setState(() => _error = null);
  }

  @override
  void dispose() {
    _name.dispose();
    _group.dispose();
    _code.dispose();
    super.dispose();
  }

  int get _minute => _wake.hour * 60 + _wake.minute;

  Future<void> _submit() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '名前を入れてください');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_mode == 0) {
        final g = _group.text.trim();
        await widget.onCreate(groupName: g.isEmpty ? '$nameのグループ' : g, myName: name, plannedMinute: _minute);
      } else {
        final ok = await widget.onJoin(code: _code.text, myName: name, plannedMinute: _minute);
        if (!ok && mounted) setState(() => _error = '招待コードが見つかりません');
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'うまくいきませんでした。通信を確認してもう一度試してください');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _google() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final msg = await widget.onGoogle!();
    if (mounted) {
      setState(() {
        _busy = false;
        _error = msg;
      });
    }
  }

  Future<void> _apple() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final msg = await widget.onApple!();
    if (mounted) {
      setState(() {
        _busy = false;
        _error = msg;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
          children: [
            const Text('WAKE', style: TextStyle(fontSize: 44, fontWeight: FontWeight.w900, height: 1.1)),
            const SizedBox(height: 6),
            const Text('仲間と起こし合う目覚ましです。', style: TextStyle(color: AppColors.muted)),
            if (widget.notice case final notice?) ...[
              const SizedBox(height: 16),
              AppCard(child: Text(notice)),
            ],
            if (widget.onApple != null || widget.onGoogle != null) ...[
              const SizedBox(height: 16),
              const Text(
                '前に使っていた人は、こちらからログインすると元のグループに戻れます',
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              const SizedBox(height: 10),
              if (widget.onApple != null)
                FilledButton.icon(
                  style: appleButtonStyle,
                  onPressed: _busy ? null : _apple,
                  icon: const Icon(Icons.apple),
                  label: const Text('Appleでログイン'),
                ),
              if (widget.onApple != null && widget.onGoogle != null) const SizedBox(height: 8),
              if (widget.onGoogle != null)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(44, 48)),
                  onPressed: _busy ? null : _google,
                  icon: const Icon(Icons.login),
                  label: const Text('Googleでログイン'),
                ),
            ],
            const SizedBox(height: 28),
            TextField(
              controller: _name,
              onChanged: _clearError,
              decoration: const InputDecoration(labelText: 'あなたの名前'),
            ),
            const SizedBox(height: 16),
            Material(
              color: AppColors.avatar,
              borderRadius: BorderRadius.circular(6),
              child: ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                title: const Text('起きる時刻'),
                trailing: Text(
                  formatMinute(_minute),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.accent),
                ),
                onTap: () async {
                  final t = await showWakeTimePicker(context, _minute);
                  if (t != null) setState(() => _wake = TimeOfDay(hour: t ~/ 60, minute: t % 60));
                },
              ),
            ),
            const SizedBox(height: 24),
            SegmentTabs(
              labels: const ['グループを作る', '招待コードで入る'],
              selected: _mode,
              onSelect: (i) => setState(() {
                _mode = i;
                _error = null;
              }),
            ),
            const SizedBox(height: 16),
            if (_mode == 0)
              TextField(
                controller: _group,
                onChanged: _clearError,
                decoration: const InputDecoration(labelText: 'グループ名（例：朝活チーム）'),
              )
            else
              TextField(
                controller: _code,
                onChanged: _clearError,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(labelText: '招待コード（6文字）'),
              ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(44, 52)),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : Text(_mode == 0 ? 'グループを作ってはじめる' : '参加する'),
            ),
            const SizedBox(height: 12),
            const Text(
              'はじめると、利用規約とプライバシーポリシーに同意したことになります。',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TermsScreen())),
              child: const Text('利用規約とプライバシーポリシーを読む'),
            ),
            if (widget.onDeleteAccount != null) Center(child: AccountDeleteButton(delete: widget.onDeleteAccount!)),
          ],
        ),
      ),
    );
  }
}
