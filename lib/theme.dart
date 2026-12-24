import 'package:material_ui/material_ui.dart';

/// 音楽アプリのような配色：黒い画面に、色つきの四角（グループ）と丸（人）。
/// 光・ぼかし・半透明のカード・カードの枠線は使わない。
abstract final class AppColors {
  static const background = Color(0xFF121212);

  /// 下から出る画面の背景。
  static const sheet = Color(0xFF282828);
  static const card = Color(0xFF1F1F1F);

  /// カードの上に置くボタンや、選んでいないタブ。
  static const avatar = Color(0xFF333333);
  static const border = Color(0xFF7C7C7C);
  static const accent = Color(0xFF35E06F);
  static const onAccent = Color(0xFF000000);
  static const text = Color(0xFFFFFFFF);
  static const muted = Color(0xFFB3B3B3);
  static const green = accent;
  static const greenBg = Color(0xFF1B3A26);
  static const late = Color(0xFFFF7A85);
  static const lateBg = Color(0xFF3A1D21);
  static const amberBg = lateBg;
  static const neutralBg = Color(0xFF333333);
  static const neutralFg = Color(0xFFD0D0D0);
  static const danger = Color(0xFFF15E6C);
  static const answer = accent;
  static const alarmBg = Color(0xFF000000);
  static const alarmCard = card;
  static const alarmMuted = muted;
}

/// グループや人の色。人のアイコンの色は、この並びの番号で保存しているので、順番を変えない。
const coverColors = [
  Color(0xFFC2185B),
  Color(0xFF1E5FD0),
  Color(0xFF7B3FC4),
  Color(0xFFC4441A),
  Color(0xFF14783F),
  Color(0xFF9C2A86),
  Color(0xFF0B7285),
  Color(0xFF9A6200),
];

/// グループや人の色。同じ名前なら、いつも同じ色になる。
Color coverColor(String name) {
  var h = 0;
  for (final c in name.runes) {
    h = (h * 31 + c) % 1000003;
  }
  return coverColors[h % coverColors.length];
}

/// メッセージを書く、丸い入力らん。
const roundInputBorder = OutlineInputBorder(
  borderRadius: BorderRadius.all(Radius.circular(24)),
  borderSide: BorderSide.none,
);

/// 数字用の文字（時刻など）。
const numberFont = 'NotoSansJP';

ThemeData buildTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    fontFamily: 'NotoSansJP',
    scaffoldBackgroundColor: AppColors.background,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.accent,
      onPrimary: AppColors.onAccent,
      secondary: AppColors.accent,
      onSecondary: AppColors.onAccent,
      secondaryContainer: AppColors.avatar,
      onSecondaryContainer: AppColors.text,
      surface: AppColors.card,
      onSurface: AppColors.text,
      error: AppColors.danger,
    ),
  );
  return base.copyWith(
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      foregroundColor: AppColors.text,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'NotoSansJP',
        fontSize: 24,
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
        shape: const StadiumBorder(),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text,
        minimumSize: const Size(44, 48),
        side: const BorderSide(color: AppColors.border),
        textStyle: const TextStyle(fontFamily: 'NotoSansJP', fontWeight: FontWeight.w700, fontSize: 14),
        shape: const StadiumBorder(),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(shape: StadiumBorder(), elevation: 0),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: AppColors.avatar,
      floatingLabelStyle: const TextStyle(color: AppColors.muted),
      // 線だけの枠にすると、小さくなった項目名が箱の中におさまる
      border: UnderlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide.none),
      focusedBorder: UnderlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: AppColors.text, width: 2),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.text,
      contentTextStyle: const TextStyle(
        fontFamily: 'NotoSansJP',
        color: AppColors.onAccent,
        fontWeight: FontWeight.w700,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      behavior: SnackBarBehavior.floating,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.sheet,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: AppColors.sheet),
  );
}

/// Appleのボタン。黒い画面でも見えるように、Appleの決まりにある「白地に黒」を使う。
final appleButtonStyle = FilledButton.styleFrom(
  backgroundColor: Colors.white,
  foregroundColor: Colors.black,
  textStyle: const TextStyle(fontFamily: 'NotoSansJP', fontWeight: FontWeight.w700, fontSize: 14),
);
