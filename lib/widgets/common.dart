import 'package:material_ui/material_ui.dart';

import '../state/models.dart';
import '../theme.dart';

class Avatar extends StatelessWidget {
  const Avatar(this.label, {super.key, this.size = 44, this.highlight = false});

  final String label;
  final double size;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: highlight ? AppColors.accent : AppColors.avatar, shape: BoxShape.circle),
      child: Text(
        label,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: size * 0.38,
          color: highlight ? AppColors.onAccent : AppColors.text,
        ),
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.status, {super.key});

  final WakeStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, bg, fg) = switch (status) {
      WakeStatus.awake => ('起きた', AppColors.greenBg, AppColors.green),
      WakeStatus.sleeping => ('まだ寝てる', AppColors.amberBg, AppColors.accent),
      WakeStatus.beforeAlarm => ('アラーム前', AppColors.neutralBg, AppColors.neutralFg),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(
        label,
        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// 音声の波形（見た目だけ）。
class Waveform extends StatelessWidget {
  const Waveform({super.key, this.color = AppColors.accent, this.barWidth = 4, this.maxHeight = 36, this.bars = 28});

  final Color color;
  final double barWidth;
  final double maxHeight;
  final int bars;

  static const _pattern = [
    10,
    18,
    26,
    14,
    30,
    36,
    22,
    12,
    28,
    36,
    32,
    20,
    16,
    26,
    34,
    24,
    12,
    18,
    30,
    22,
    14,
    26,
    32,
    18,
    10,
    20,
    14,
    8,
  ];

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: maxHeight,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < bars; i++)
              Container(
                width: barWidth,
                height: maxHeight * _pattern[i % _pattern.length] / 36,
                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
              ),
          ],
        ),
      ),
    );
  }
}

class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.borderColor});

  final Widget child;
  final EdgeInsets padding;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: borderColor == null ? null : Border.all(color: borderColor!, width: 2),
      ),
      child: child,
    );
  }
}

/// 2つ以上の選択肢を切り替えるタブ。
class SegmentTabs extends StatelessWidget {
  const SegmentTabs({super.key, required this.labels, required this.selected, required this.onSelect});

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                selected: i == selected,
                button: true,
                child: TextButton(
                  onPressed: () => onSelect(i),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(44, 40),
                    backgroundColor: i == selected ? AppColors.avatar : Colors.transparent,
                    foregroundColor: i == selected ? AppColors.text : AppColors.muted,
                    textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                  ),
                  child: Text(labels[i]),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

void showToast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
