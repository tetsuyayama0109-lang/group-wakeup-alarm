import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/group_backend.dart';
import '../platform/network.dart';
import '../state/models.dart';
import '../theme.dart';
import '../widgets/account_delete.dart';
import '../widgets/common.dart';
import '../widgets/feedback_sheet.dart';

/// アプリを開いて最初に出す、入っているグループの一覧。
/// グループを選ぶと、そのグループのホームに入る。アラームのオン・オフもここで決められる（オンは1つだけ）。
class GroupListScreen extends StatefulWidget {
  const GroupListScreen({
    super.key,
    required this.load,
    required this.onOpen,
    required this.onAlarm,
    required this.onCreate,
    required this.onJoin,
    this.onFeedback,
    this.onBlocked,
    this.onDeleteAccount,
    this.network,
    this.notice,
  });

  /// 開いたときに一度だけ出すお知らせ（「グループを抜けました」など）。
  final String? notice;

  /// 通信がつながった・切れたの知らせ（テスト用。ふだんは端末の状態を使う）。
  final Stream<bool>? network;

  /// 一覧と自分の設定を読み込む。
  final Future<({List<GroupSummary> groups, MySettings settings})> Function() load;

  /// グループに入る（ホームを開く）。
  final Future<void> Function(String groupId) onOpen;

  /// アラームをオンにするグループを決める。null ならすべてオフ。
  final Future<void> Function(String? groupId) onAlarm;

  /// 「グループを作る」「招待コードで入る」を押した。
  final VoidCallback onCreate;
  final VoidCallback onJoin;

  /// 「ご意見・こまったこと」を送る。送れなければ、画面に出す一言を返す。
  final Future<String?> Function(String text)? onFeedback;

  /// 「ブロックした人」を開く。
  final void Function(BuildContext context)? onBlocked;

  /// アカウントを削除する。失敗したら例外を投げる。
  final Future<void> Function()? onDeleteAccount;

  @override
  State<GroupListScreen> createState() => _GroupListScreenState();
}

class _GroupListScreenState extends State<GroupListScreen> {
  List<GroupSummary>? _groups;
  String? _alarmGroupId;
  bool _failed = false;
  String? _opening;
  StreamSubscription<bool>? _network;

  @override
  void initState() {
    super.initState();
    _reload();
    if (widget.notice case final notice?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showToast(context, notice);
      });
    }
    // 通信が戻ったら、自分で「もう一度試す」を押さなくても読み直す
    _network = (widget.network ?? networkChanges).listen((on) {
      if (on) _reload();
    });
  }

  @override
  void dispose() {
    _network?.cancel();
    super.dispose();
  }

  Future<void> _reload() async {
    try {
      final r = await widget.load();
      if (!mounted) return;
      setState(() {
        _groups = r.groups;
        _alarmGroupId = r.settings.alarmGroupId;
        _failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _setAlarm(String id, bool on) async {
    final before = _alarmGroupId;
    setState(() => _alarmGroupId = on ? id : null);
    try {
      await widget.onAlarm(on ? id : null);
      if (!mounted) return;
      final name = _groups?.where((g) => g.id == id).firstOrNull?.name ?? 'グループ';
      showToast(context, on ? '「$name」のアラームをオンにしました（ほかはオフ）' : 'アラームをオフにしました');
    } catch (_) {
      if (!mounted) return;
      setState(() => _alarmGroupId = before);
      showToast(context, '保存できませんでした。通信を確かめて、もう一度お試しください');
    }
  }

  Future<void> _open(String id) async {
    if (_opening != null) return;
    setState(() => _opening = id);
    try {
      await widget.onOpen(id);
    } catch (_) {
      if (mounted) showToast(context, '開けませんでした。通信を確かめて、もう一度お試しください');
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final groups = _groups;
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _reload,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
            children: [
              const Text('WAKE', style: TextStyle(fontFamily: 'NotoSansJP', fontWeight: FontWeight.w900, fontSize: 32)),
              const SizedBox(height: 2),
              const Text('グループを選んでください', style: TextStyle(color: AppColors.muted, fontSize: 13)),
              const SizedBox(height: 16),
              // 前に読み込んだ一覧があれば、通信が切れても消さずに出しておく
              if (_failed && groups == null)
                AppCard(
                  child: Column(
                    children: [
                      const Text('読み込めませんでした'),
                      const SizedBox(height: 8),
                      FilledButton(onPressed: _reload, child: const Text('もう一度試す')),
                    ],
                  ),
                )
              else if (groups == null)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (groups.isEmpty)
                const AppCard(child: Text('まだグループに入っていません。下から作るか、招待コードで入ってください'))
              else
                for (final g in groups) ...[
                  _GroupTile(
                    group: g,
                    alarmOn: _alarmGroupId == g.id,
                    opening: _opening == g.id,
                    onTap: () => _open(g.id),
                    onAlarm: (on) => _setAlarm(g.id, on),
                  ),
                  const SizedBox(height: 10),
                ],
              if (groups != null && groups.length > 1)
                const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Text(
                    'アラームをオンにできるのは1つのグループだけです',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ),
              const SizedBox(height: 6),
              FilledButton.icon(
                onPressed: widget.onCreate,
                icon: const Icon(Icons.group_add_outlined),
                label: const Text('グループを作る'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: widget.onJoin,
                icon: const Icon(Icons.person_add_alt_1),
                label: const Text('招待コードで入る'),
              ),
              if (widget.onFeedback != null) ...[
                const SizedBox(height: 16),
                Center(child: FeedbackButton(send: widget.onFeedback!)),
              ],
              if (widget.onBlocked != null)
                Center(
                  child: TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: AppColors.muted),
                    onPressed: () => widget.onBlocked!(context),
                    icon: const Icon(Icons.block, size: 18),
                    label: const Text('ブロックした人', style: TextStyle(fontFamily: 'NotoSansJP')),
                  ),
                ),
              if (widget.onDeleteAccount != null) Center(child: AccountDeleteButton(delete: widget.onDeleteAccount!)),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupTile extends StatelessWidget {
  const _GroupTile({
    required this.group,
    required this.alarmOn,
    required this.opening,
    required this.onTap,
    required this.onAlarm,
  });

  final GroupSummary group;
  final bool alarmOn;
  final bool opening;
  final VoidCallback onTap;
  final ValueChanged<bool> onAlarm;

  @override
  Widget build(BuildContext context) {
    final g = group;
    final minute = g.myMinute;
    return Semantics(
      button: true,
      label: '「${g.name}」を開く',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              GroupCover(g.name, size: 68),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      g.name,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${g.memberCount}人 · 今朝 ${g.wokeToday}人が起きた',
                      style: const TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                    if (minute != null)
                      Text(
                        'あなたの起きる時刻 ${formatMinute(minute)}',
                        style: const TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                  ],
                ),
              ),
              if (opening)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                )
              else
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Switch(
                      value: alarmOn,
                      onChanged: onAlarm,
                      activeThumbColor: AppColors.text,
                      activeTrackColor: AppColors.accent,
                    ),
                    Text(
                      alarmOn ? 'アラーム オン' : 'アラーム オフ',
                      style: TextStyle(color: alarmOn ? AppColors.accent : AppColors.muted, fontSize: 11),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
