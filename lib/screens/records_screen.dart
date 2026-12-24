import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../state/models.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// 記録：早起きランキングとカレンダー。
class RecordsScreen extends StatefulWidget {
  const RecordsScreen({super.key});

  @override
  State<RecordsScreen> createState() => _RecordsScreenState();
}

class _RecordsScreenState extends State<RecordsScreen> {
  int _tab = 0;
  DateTime? _selected;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('記録', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          SegmentTabs(labels: const ['ランキング', 'カレンダー'], selected: _tab, onSelect: (i) => setState(() => _tab = i)),
          const SizedBox(height: 14),
          if (_tab == 0) ..._ranking(state) else ..._calendar(state),
        ],
      ),
    );
  }

  List<Widget> _ranking(AppState state) {
    final today = state.wakeOrder(state.now);
    final counts = state.firstPlaceCounts().entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    var rank = 0;
    return [
      const Text('今朝の早起き順', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      for (final r in today) ...[
        const SizedBox(height: 8),
        () {
          final has = r.minute != null;
          if (has) rank++;
          final first = has && rank == 1;
          return AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            borderColor: first ? AppColors.accent : null,
            child: Row(
              children: [
                SizedBox(
                  width: 36,
                  child: Text(
                    has ? '$rank位' : '–',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: first ? AppColors.accent : AppColors.muted,
                    ),
                  ),
                ),
                Avatar(r.name.characters.first, icon: r.icon, size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                Text(
                  has ? formatMinute(r.minute!) : 'まだ',
                  style: TextStyle(fontWeight: FontWeight.w700, color: has ? AppColors.green : AppColors.muted),
                ),
              ],
            ),
          );
        }(),
      ],
      const SizedBox(height: 18),
      const Text('直近7日の一番乗り回数', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      AppCard(
        child: Column(
          children: [
            for (final e in counts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    SizedBox(width: 56, child: Text(e.key)),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: LinearProgressIndicator(
                          value: e.value / 7,
                          minHeight: 10,
                          color: AppColors.accent,
                          backgroundColor: AppColors.neutralBg,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 44,
                      child: Text(
                        '${e.value}回',
                        textAlign: TextAlign.right,
                        style: const TextStyle(color: AppColors.neutralFg, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _calendar(AppState state) {
    final now = state.now;
    final selected = _selected ?? DateTime(now.year, now.month, now.day);
    final first = DateTime(now.year, now.month, 1);
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final leading = first.weekday % 7; // 日曜はじまり
    final detail = state.wakeOrder(selected);
    final isToday = selected.day == now.day;
    var rank = 0;

    return [
      Row(
        children: [
          Text('${now.year}年${now.month}月', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const Spacer(),
          const _Legend(color: AppColors.green, label: '時間どおり'),
          const SizedBox(width: 12),
          const _Legend(color: AppColors.late, label: '寝坊'),
        ],
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          for (final w in const ['日', '月', '火', '水', '木', '金', '土'])
            Expanded(
              child: Text(
                w,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ),
        ],
      ),
      const SizedBox(height: 6),
      GridView.count(
        crossAxisCount: 7,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 2,
        crossAxisSpacing: 2,
        children: [
          for (var i = 0; i < leading; i++) const SizedBox.shrink(),
          for (var d = 1; d <= daysInMonth; d++)
            () {
              final day = DateTime(now.year, now.month, d);
              final late = state.meLateOn(day);
              final sel = d == selected.day;
              return Semantics(
                button: true,
                selected: sel,
                label: '${now.month}月$d日',
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() => _selected = day),
                  child: Container(
                    decoration: BoxDecoration(
                      color: d == now.day ? AppColors.avatar : AppColors.card,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: sel ? AppColors.accent : Colors.transparent, width: 2),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('$d', style: const TextStyle(fontSize: 14)),
                        const SizedBox(height: 3),
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: late == null ? Colors.transparent : (late ? AppColors.late : AppColors.green),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }(),
        ],
      ),
      const SizedBox(height: 12),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              detail.isEmpty
                  ? '${selected.month}月${selected.day}日 · まだ記録はありません'
                  : '${selected.month}月${selected.day}日${isToday ? '（今日）' : ''} の起床順',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            for (final r in detail)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    SizedBox(
                      width: 24,
                      child: () {
                        final has = r.minute != null;
                        if (has) rank++;
                        return Text(
                          has ? '$rank' : '–',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: has && rank == 1 ? AppColors.accent : AppColors.muted,
                          ),
                        );
                      }(),
                    ),
                    Expanded(child: Text(r.name)),
                    Text(
                      r.minute == null ? 'まだ' : '${formatMinute(r.minute!)}${r.late ? ' 寝坊' : ''}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: r.minute == null ? AppColors.muted : (r.late ? AppColors.late : AppColors.green),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ];
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(color: AppColors.neutralFg, fontSize: 12)),
      ],
    );
  }
}
