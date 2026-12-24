import 'package:material_ui/material_ui.dart';

import '../state/models.dart';
import '../theme.dart';

/// アイコンに選べる絵。名前（左）で保存しているので、あとから変えない。
const iconSymbols = <String, ({IconData icon, String label})>{
  'sun': (icon: Icons.wb_sunny, label: '太陽'),
  'moon': (icon: Icons.bedtime, label: '月'),
  'star': (icon: Icons.star, label: '星'),
  'heart': (icon: Icons.favorite, label: 'ハート'),
  'bolt': (icon: Icons.bolt, label: 'いなずま'),
  'fire': (icon: Icons.local_fire_department, label: '火'),
  'paw': (icon: Icons.pets, label: '肉球'),
  'flower': (icon: Icons.local_florist, label: '花'),
  'tree': (icon: Icons.park, label: '木'),
  'coffee': (icon: Icons.local_cafe, label: 'コーヒー'),
  'ramen': (icon: Icons.ramen_dining, label: 'ラーメン'),
  'icecream': (icon: Icons.icecream, label: 'アイス'),
  'cake': (icon: Icons.cake, label: 'ケーキ'),
  'music': (icon: Icons.music_note, label: '音楽'),
  'headphones': (icon: Icons.headphones, label: 'ヘッドホン'),
  'game': (icon: Icons.sports_esports, label: 'ゲーム'),
  'soccer': (icon: Icons.sports_soccer, label: 'サッカー'),
  'basketball': (icon: Icons.sports_basketball, label: 'バスケットボール'),
  'baseball': (icon: Icons.sports_baseball, label: '野球'),
  'run': (icon: Icons.directions_run, label: '走る人'),
  'bike': (icon: Icons.directions_bike, label: '自転車'),
  'book': (icon: Icons.menu_book, label: '本'),
  'camera': (icon: Icons.camera_alt, label: 'カメラ'),
  'rocket': (icon: Icons.rocket_launch, label: 'ロケット'),
};

/// 人の丸いアイコン。自分で決めた写真や絵。なければ名前の1文字目で、色も名前で決まる。
class Avatar extends StatelessWidget {
  const Avatar(this.label, {super.key, this.icon, this.size = 44, this.dim = false, this.ringed = false});

  final String label;
  final MemberIcon? icon;
  final double size;

  /// まだ起きていない人などは、文字なら灰色に、写真や絵なら暗くする。
  final bool dim;

  /// 寝坊中の赤い輪。
  final bool ringed;

  @override
  Widget build(BuildContext context) {
    final photo = icon?.photo;
    final symbol = iconSymbols[icon?.symbol];
    final letter = _circle(
      dim ? AppColors.avatar : coverColor(label),
      Text(
        label,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: size * 0.38,
          color: dim ? AppColors.muted : AppColors.text,
        ),
      ),
    );
    final Widget face;
    if (photo != null) {
      face = ClipOval(
        child: Image.memory(
          photo,
          width: size,
          height: size,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => letter, // こわれた写真なら文字を出す
        ),
      );
    } else if (symbol != null) {
      face = _circle(
        coverColors[icon!.color.clamp(0, coverColors.length - 1)],
        Icon(symbol.icon, size: size * 0.56, color: AppColors.text),
      );
    } else {
      face = letter;
    }
    return Container(
      width: size,
      height: size,
      foregroundDecoration: ringed
          ? BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.danger, width: 2),
            )
          : null,
      child: dim && (photo != null || symbol != null) ? Opacity(opacity: 0.5, child: face) : face,
    );
  }

  Widget _circle(Color color, Widget child) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    child: child,
  );
}

/// グループの四角い絵。グループの名前で色が決まる。
class GroupCover extends StatelessWidget {
  const GroupCover(this.name, {super.key, this.size = 60, this.child});

  final String name;
  final double size;

  /// 絵の中に出すもの。なければ、グループ名の1文字目。
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: coverColor(name), borderRadius: BorderRadius.circular(4)),
      child:
          child ??
          Text(
            name.isEmpty ? '？' : name.characters.first,
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: size * 0.46, height: 1),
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
        borderRadius: BorderRadius.circular(8),
        border: borderColor == null ? null : Border.all(color: borderColor!),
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
    // 数が多いときは、1段におさまるように詰める
    final many = labels.length > 3;
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        spacing: many ? 6 : 8,
        children: [
          for (var i = 0; i < labels.length; i++)
            Semantics(
              selected: i == selected,
              button: true,
              child: TextButton(
                onPressed: () => onSelect(i),
                style: TextButton.styleFrom(
                  minimumSize: const Size(44, 38),
                  padding: EdgeInsets.symmetric(horizontal: many ? 9 : 18),
                  backgroundColor: i == selected ? AppColors.accent : AppColors.avatar,
                  foregroundColor: i == selected ? AppColors.onAccent : AppColors.text,
                  textStyle: const TextStyle(fontFamily: 'NotoSansJP', fontWeight: FontWeight.w700, fontSize: 14),
                  shape: const StadiumBorder(),
                ),
                child: Text(labels[i]),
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
