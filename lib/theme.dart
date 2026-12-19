import 'package:material_ui/material_ui.dart';

/// 試作品と同じ配色。
abstract final class AppColors {
  static const background = Color(0xFF0E1426);
  static const card = Color(0xFF161E36);
  static const avatar = Color(0xFF2B3556);
  static const border = Color(0xFF3A4570);
  static const accent = Color(0xFFF5B544);
  static const onAccent = Color(0xFF1A1306);
  static const text = Color(0xFFEEF1F8);
  static const muted = Color(0xFFA9B1C9);
  static const green = Color(0xFF7BE0A8);
  static const greenBg = Color(0xFF1F3B2E);
  static const amberBg = Color(0xFF3A2A12);
  static const neutralBg = Color(0xFF22283D);
  static const neutralFg = Color(0xFFC3CAE0);
  static const danger = Color(0xFFE5484D);
  static const answer = Color(0xFF30A46C);
  static const alarmBg = Color(0xFF1B1430);
  static const alarmCard = Color(0xFF2A2048);
  static const alarmMuted = Color(0xFFD9C9F5);
}

ThemeData buildTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    fontFamily: 'NotoSansJP',
    scaffoldBackgroundColor: AppColors.background,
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
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.text,
      elevation: 0,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.accent,
        foregroundColor: AppColors.onAccent,
        minimumSize: const Size(44, 48),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text,
        minimumSize: const Size(44, 48),
        side: const BorderSide(color: AppColors.border),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: AppColors.accent,
      contentTextStyle: TextStyle(color: AppColors.onAccent, fontWeight: FontWeight.w700),
      behavior: SnackBarBehavior.floating,
    ),
  );
}
