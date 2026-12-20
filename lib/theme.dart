import 'package:material_ui/material_ui.dart';

/// 「ガラスの輪」デザインの配色：深い青緑の夜に、すりガラスと光る青緑。
abstract final class AppColors {
  static const background = Color(0xFF0A1418);

  /// 下から出る画面の背景（透けない色）。
  static const sheet = Color(0xFF0F1E23);
  static const card = Color(0x0FFFFFFF);
  static const cardLine = Color(0x1FFFFFFF);
  static const avatar = Color(0x1AFFFFFF);
  static const border = Color(0x2EFFFFFF);
  static const accent = Color(0xFF5CF2D6);
  static const onAccent = Color(0xFF04211C);
  static const text = Color(0xFFEEF5F4);
  static const muted = Color(0xFF8FB3B0);
  static const green = Color(0xFF5CF2D6);
  static const greenBg = Color(0x245CF2D6);
  static const late = Color(0xFFFF8A9C);
  static const lateLine = Color(0x66FF6B81);
  static const lateBg = Color(0x14FF6B81);
  static const amberBg = Color(0x26FF6B81);
  static const neutralBg = Color(0x14FFFFFF);
  static const neutralFg = Color(0xFFB9D0CD);
  static const danger = Color(0xFFFF6B81);
  static const answer = Color(0xFF5CF2D6);
  static const alarmBg = Color(0xFF061013);
  static const alarmCard = Color(0x14FFFFFF);
  static const alarmMuted = Color(0xFFA9C9C5);
}

/// 数字用の文字（時刻など）。
const numberFont = 'SpaceGrotesk';

/// 数字用フォントにない文字（日本語）は、同梱の日本語フォントで出す。
const numberFallback = ['NotoSansJP'];

/// 画面全体の背景：左上から青緑の光、右下にかすかな青。
class GlowBackground extends StatelessWidget {
  const GlowBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(color: AppColors.background),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(-0.6, -1.1),
            radius: 1.2,
            colors: [Color(0x381FD1B9), Color(0x001FD1B9)],
          ),
        ),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(1.1, 1.1),
              radius: 1.0,
              colors: [Color(0x243C78C8), Color(0x003C78C8)],
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

ThemeData buildTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    fontFamily: 'NotoSansJP',
    scaffoldBackgroundColor: Colors.transparent,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.accent,
      onPrimary: AppColors.onAccent,
      surface: AppColors.card,
      onSurface: AppColors.text,
      error: AppColors.danger,
    ),
  );
  return base.copyWith(
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: AppColors.text,
      elevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: 'NotoSansJP',
        fontSize: 20,
        fontWeight: FontWeight.w900,
        color: AppColors.text,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.accent,
        foregroundColor: AppColors.onAccent,
        minimumSize: const Size(44, 48),
        textStyle: const TextStyle(fontFamily: 'NotoSansJP', fontWeight: FontWeight.w900, fontSize: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text,
        minimumSize: const Size(44, 48),
        backgroundColor: AppColors.avatar,
        side: const BorderSide(color: AppColors.border),
        textStyle: const TextStyle(fontFamily: 'NotoSansJP', fontWeight: FontWeight.w700, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.text,
      contentTextStyle: const TextStyle(
        fontFamily: 'NotoSansJP',
        color: AppColors.onAccent,
        fontWeight: FontWeight.w700,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      behavior: SnackBarBehavior.floating,
    ),
    dialogTheme: const DialogThemeData(backgroundColor: Color(0xFF10222A)),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Color(0xFF0E1D22)),
  );
}
