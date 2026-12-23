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
        gradient: highlight
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF7CFFE6), Color(0xFF3FD9BE)],
              )
            : null,
        color: highlight ? null : AppColors.avatar,
        shape: BoxShape.circle,
        border: ringed
            ? Border.all(color: AppColors.danger, width: 2)
            : Border.all(color: highlight ? Colors.transparent : AppColors.cardLine),
        boxShadow: highlight ? const [BoxShadow(color: Color(0x665CF2D6), blurRadius: 18, spreadRadius: -2)] : null,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: size * 0.38,
          letterSpacing: -0.3,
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
    final (label, dot) = switch (status) {
      WakeStatus.awake => ('起きた', AppColors.accent),
      WakeStatus.sleeping => ('寝坊中', AppColors.late),
      WakeStatus.beforeAlarm => ('アラーム前', const Color(0xFF4A5254)),
      WakeStatus.noRecord => ('記録なし', const Color(0xFF4A5254)),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
        const SizedBox(width: 7),
        Text(
          label,
          style: const TextStyle(color: AppColors.muted, fontSize: 12.5, fontWeight: FontWeight.w600, letterSpacing: 0.1),
        ),
      ],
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
    10, 18, 26, 14, 30, 36, 22, 12, 28, 36, 32, 20, 16, 26,
    34, 24, 12, 18, 30, 22, 14, 26, 32, 18, 10, 20, 14, 8,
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
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(AppRadius.pill)),
              ),
          ],
        ),
      ),
    );
  }
}

/// 持ち上がった面（iOSのグループセル風）。少し明るいダークグレーに、細いふち。
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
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
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: borderColor ?? AppColors.cardLine),
      ),
      child: child,
    );
  }
}

/// iOSの設定画面のような「グループ」。角丸の面に、行を細い線で区切って並べる。
class InsetGroup extends StatelessWidget {
  const InsetGroup({super.key, required this.children, this.header, this.footer});

  final List<Widget> children;
  final String? header;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (header != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              header!,
              style: const TextStyle(color: AppColors.muted, fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 0.1),
            ),
          ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: AppColors.cardLine),
          ),
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const Padding(padding: EdgeInsets.only(left: 16), child: Divider(height: 1)),
                children[i],
              ],
            ],
          ),
        ),
        if (footer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              footer!,
              style: const TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w500, height: 1.35),
            ),
          ),
      ],
    );
  }
}

/// 2つ以上の選択肢を切り替えるタブ（iOSのセグメント・コントロール風）。
/// 選んだところに明るい「つまみ」がすっと移動する。
class SegmentTabs extends StatelessWidget {
  const SegmentTabs({super.key, required this.labels, required this.selected, required this.onSelect});

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final n = labels.length;
    final thumbX = n <= 1 ? 0.0 : (2 * ((selected + 0.5) / n) - 1);
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0x14000000),
        borderRadius: BorderRadius.circular(AppRadius.button),
        border: Border.all(color: AppColors.cardLine),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            alignment: Alignment(thumbX, 0),
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            child: FractionallySizedBox(
              widthFactor: n == 0 ? 1 : 1 / n,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0x1FFFFFFF),
                  borderRadius: BorderRadius.circular(AppRadius.button - 4),
                  border: Border.all(color: const Color(0x14FFFFFF)),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (var i = 0; i < n; i++)
                Expanded(
                  child: Semantics(
                    selected: i == selected,
                    button: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelect(i),
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 200),
                          style: TextStyle(
                            fontFamily: 'NotoSansJP',
                            fontWeight: i == selected ? FontWeight.w800 : FontWeight.w600,
                            fontSize: 14,
                            letterSpacing: -0.2,
                            color: i == selected ? AppColors.text : AppColors.muted,
                          ),
                          child: Text(labels[i]),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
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
                    const SizedBox(height: 10),
                    Text(
                      '$awake / $total 起床',
                      style: const TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.5),
                    ),
                    if (late > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          '$late人 寝坊中',
                          style: const TextStyle(color: AppColors.late, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.5),
                        ),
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
    final stroke = size.width * 0.026;
    final rect = Offset.zero & size;
    final arcRect = rect.deflate(stroke * 1.6);
    canvas.drawArc(
      arcRect,
      0,
      6.2832,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = const Color(0x0FFFFFFF),
    );
    if (value <= 0) return;
    final sweep = 6.2832 * value;
    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke * 2.2
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x335CF2D6)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = const SweepGradient(
        startAngle: 0,
        endAngle: 6.2832,
        colors: [Color(0xFF3FD9BE), Color(0xFF7CFFE6), Color(0xFF3FD9BE)],
      ).createShader(arcRect);
    canvas.drawArc(arcRect, -1.5708, sweep, false, glow);
    canvas.drawArc(arcRect, -1.5708, sweep, false, line);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value;
}
