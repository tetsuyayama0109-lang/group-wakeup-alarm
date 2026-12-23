import 'package:material_ui/material_ui.dart';

import '../state/models.dart';
import '../theme.dart';

class Avatar extends StatelessWidget {
  const Avatar(this.label, {super.key, this.size = 44, this.highlight = false, this.ringed = false});

  final String label;
  final double size;
  final bool highlight;

  /// 寝坊中の赤い輪。
  final bool ringed;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: highlight ? AppColors.accent : AppColors.avatar,
        shape: BoxShape.circle,
        border: ringed ? Border.all(color: AppColors.danger, width: 2) : null,
        boxShadow: highlight ? const [BoxShadow(color: Color(0x995CF2D6), blurRadius: 16)] : null,
      ),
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
      WakeStatus.awake => ('起きた', AppColors.greenBg, AppColors.accent),
      WakeStatus.sleeping => ('寝坊中', AppColors.amberBg, AppColors.late),
      WakeStatus.beforeAlarm => ('アラーム前', AppColors.neutralBg, AppColors.neutralFg),
      WakeStatus.noRecord => ('記録なし', AppColors.neutralBg, AppColors.neutralFg),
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
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.borderColor,
    this.background,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color? borderColor;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: background ?? AppColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor ?? AppColors.cardLine),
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
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardLine),
      ),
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
                    backgroundColor: i == selected ? AppColors.accent : Colors.transparent,
                    foregroundColor: i == selected ? AppColors.onAccent : AppColors.muted,
                    textStyle: const TextStyle(fontFamily: 'NotoSansJP', fontWeight: FontWeight.w700, fontSize: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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
    ..showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 3)));
}

/// 何人起きたかを示す光る輪。中央に時刻。
class WakeRing extends StatelessWidget {
  const WakeRing({
    super.key,
    required this.time,
    required this.awake,
    required this.total,
    this.late = 0,
    this.size = 190,
  });

  final String time;
  final int awake;
  final int total;
  final int late;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ratio = total == 0 ? 0.0 : awake / total;
    return Semantics(
      label: '$time、$total人中$awake人が起きた${late > 0 ? '、$late人が寝坊中' : ''}',
      child: SizedBox(
        width: size,
        height: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: ratio),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (context, value, _) => CustomPaint(
            painter: _RingPainter(value),
            child: Center(
              child: ExcludeSemantics(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      time,
                      style: TextStyle(
                        fontFamily: numberFont,
                        fontFamilyFallback: numberFallback,
                        fontWeight: FontWeight.w300,
                        fontSize: size * 0.27,
                        letterSpacing: -2,
                        height: 1,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '$awake / $total 人が起きた',
                      style: const TextStyle(color: AppColors.muted, fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    if (late > 0)
                      Text(
                        '$late人が寝坊中',
                        style: const TextStyle(color: AppColors.late, fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value);

  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.04;
    final rect = Offset.zero & size;
    final arcRect = rect.deflate(stroke);
    canvas.drawArc(
      arcRect,
      0,
      6.2832,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = const Color(0x14FFFFFF),
    );
    if (value <= 0) return;
    final sweep = 6.2832 * value;
    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke * 2.2
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x665CF2D6)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = AppColors.accent;
    canvas.drawArc(arcRect, -1.5708, sweep, false, glow);
    canvas.drawArc(arcRect, -1.5708, sweep, false, line);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value;
}
