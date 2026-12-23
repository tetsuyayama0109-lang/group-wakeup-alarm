import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// WAKE のデザイン：Instagram のような、明るく清潔な白基調。
///
/// 真っ白な背景に、髪の毛ほどの細い区切り線、丸いアバター、そして差し色は
/// IG ブルー（#0095F6）1色だけ。グラデーションや発光は使わず、フラットに。
/// 「起きた＝緑」「寝坊＝赤」の小さな点やリングで状態を伝える。
abstract final class AppColors {
  /// 画面のいちばん奥。真っ白。
  static const background = Color(0xFFFFFFFF);

  /// 下から出る画面（モーダル）の背景。
  static const sheet = Color(0xFFFFFFFF);

  /// 持ち上がった面（カード・セル）。白に細いふちで分ける。
  static const card = Color(0xFFFFFFFF);

  /// 面のふち（ヘアライン）。ごく薄いグレー。
  static const cardLine = Color(0xFFEFEFEF);

  /// 丸いアイコン（頭文字）の下地。薄いグレー。
  static const avatar = Color(0xFFEFEFEF);

  /// 入力欄・カードのふち。
  static const border = Color(0xFFDBDBDB);

  /// アクセント（IGブルー）。使うのは最小限に。
  static const accent = Color(0xFF0095F6);

  /// アクセントの上に乗せる文字・記号の色（白）。
  static const onAccent = Color(0xFFFFFFFF);

  /// いちばん読ませたい文字。ほぼ黒。
  static const text = Color(0xFF131313);

  /// 補助の文字（iOSのsecondary label）。
  static const muted = Color(0xFF8E8E93);

  /// 起きた・成功（緑）。
  static const green = Color(0xFF2ECC71);
  static const greenBg = Color(0xFFE8F8EF);

  /// 寝坊中・警告の赤（IGの赤）。
  static const late = Color(0xFFED4956);
  static const lateLine = Color(0xFFF5B5BA);
  static const lateBg = Color(0xFFFDECEE);
  static const amberBg = Color(0xFFFDECEE);

  static const neutralBg = Color(0xFFEFEFEF);
  static const neutralFg = Color(0xFF55555A);

  /// 取り消しなど、気をつけてほしい操作（赤）。
  static const danger = Color(0xFFED4956);
  static const answer = Color(0xFF0095F6);

  /// アラーム・通話など、明るい画面のまま。
  static const alarmBg = Color(0xFFFFFFFF);
  static const alarmCard = Color(0xFFF5F5F5);
  static const alarmMuted = Color(0xFF8E8E93);
}

/// よく使う角丸。IGは控えめな角丸。
abstract final class AppRadius {
  static const card = 16.0;
  static const button = 12.0;
  static const field = 12.0;
  static const sheet = 20.0;
  static const pill = 999.0;
}

/// 数字用の文字（時刻など）。
const numberFont = 'SpaceGrotesk';

/// 数字用フォントにない文字（日本語）は、同梱の日本語フォントで出す。
const numberFallback = ['NotoSansJP'];

const _fontFamily = 'NotoSansJP';

/// 画面全体の背景：真っ白。フラットに（グラデーション・発光は使わない）。
class GlowBackground extends StatelessWidget {
  const GlowBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.background,
      child: child,
    );
  }
}

/// すりガラスの面（バー用）。白をうっすらぼかす。
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius,
    this.blur = 24,
    this.tint = const Color(0xF2FFFFFF),
    this.border = true,
  });

  final Widget child;
  final BorderRadius? borderRadius;
  final double blur;
  final Color tint;
  final bool border;

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? BorderRadius.circular(AppRadius.card);
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tint,
            borderRadius: radius,
            border: border ? Border.all(color: AppColors.border) : null,
          ),
          child: child,
        ),
      ),
    );
  }
}

ThemeData buildTheme() {
  const scheme = ColorScheme.light(
    primary: AppColors.accent,
    onPrimary: AppColors.onAccent,
    secondary: AppColors.accent,
    surface: AppColors.card,
    onSurface: AppColors.text,
    surfaceContainerHighest: Color(0xFFFAFAFA),
    outline: AppColors.border,
    error: AppColors.danger,
  );

  // 字の段差。本文は少しゆったり、見出しは太く詰める。
  const textTheme = TextTheme(
    displaySmall: TextStyle(fontFamily: _fontFamily, fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -0.5, height: 1.1, color: AppColors.text),
    headlineMedium: TextStyle(fontFamily: _fontFamily, fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.4, height: 1.15, color: AppColors.text),
    titleLarge: TextStyle(fontFamily: _fontFamily, fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.3, height: 1.2, color: AppColors.text),
    titleMedium: TextStyle(fontFamily: _fontFamily, fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: -0.2, color: AppColors.text),
    bodyLarge: TextStyle(fontFamily: _fontFamily, fontSize: 17, fontWeight: FontWeight.w500, height: 1.35, color: AppColors.text),
    bodyMedium: TextStyle(fontFamily: _fontFamily, fontSize: 15, fontWeight: FontWeight.w500, height: 1.35, color: AppColors.text),
    bodySmall: TextStyle(fontFamily: _fontFamily, fontSize: 13, fontWeight: FontWeight.w500, height: 1.3, color: AppColors.muted),
    labelLarge: TextStyle(fontFamily: _fontFamily, fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text),
  );

  final base = ThemeData(
    brightness: Brightness.light,
    useMaterial3: true,
    fontFamily: _fontFamily,
    scaffoldBackgroundColor: Colors.transparent,
    colorScheme: scheme,
    textTheme: textTheme,
    // 押したときの波紋（リップル）は出さない。
    splashFactory: NoSplash.splashFactory,
    highlightColor: const Color(0x0D000000),
  );

  return base.copyWith(
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: AppColors.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: _fontFamily,
        fontSize: 22,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.4,
        color: AppColors.text,
      ),
    ),
    // 主ボタン：IGブルーのべた塗り、白文字、控えめな角丸。
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.accent,
        foregroundColor: AppColors.onAccent,
        disabledBackgroundColor: const Color(0xFFB2E0FB),
        disabledForegroundColor: Colors.white,
        minimumSize: const Size(44, 50),
        elevation: 0,
        textStyle: const TextStyle(fontFamily: _fontFamily, fontWeight: FontWeight.w800, fontSize: 16, letterSpacing: -0.2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
      ),
    ),
    // 副ボタン：IG風の薄いグレーのべた塗り。
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text,
        minimumSize: const Size(44, 50),
        backgroundColor: AppColors.neutralBg,
        side: BorderSide.none,
        textStyle: const TextStyle(fontFamily: _fontFamily, fontWeight: FontWeight.w700, fontSize: 15, letterSpacing: -0.2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.accent,
        minimumSize: const Size(44, 44),
        textStyle: const TextStyle(fontFamily: _fontFamily, fontWeight: FontWeight.w700, fontSize: 15, letterSpacing: -0.2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
      ),
    ),
    // 入力欄：うっすらグレーの面＋細いふち。フォーカスで青い線。
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFFFAFAFA),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      hintStyle: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w500),
      labelStyle: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
      floatingLabelStyle: const TextStyle(color: AppColors.accent, fontWeight: FontWeight.w700),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.field),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.field),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.field),
        borderSide: const BorderSide(color: AppColors.accent, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.field),
        borderSide: const BorderSide(color: AppColors.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.field),
        borderSide: const BorderSide(color: AppColors.danger, width: 1.6),
      ),
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: AppColors.muted,
      textColor: AppColors.text,
      titleTextStyle: TextStyle(fontFamily: _fontFamily, fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.text),
      subtitleTextStyle: TextStyle(fontFamily: _fontFamily, fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.muted),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.cardLine, thickness: 1, space: 1),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? AppColors.accent : const Color(0xFFD1D1D6),
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    iconTheme: const IconThemeData(color: AppColors.text),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: const Color(0xFF262626),
      contentTextStyle: const TextStyle(
        fontFamily: _fontFamily,
        color: Colors.white,
        fontWeight: FontWeight.w600,
        fontSize: 14,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      behavior: SnackBarBehavior.floating,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.sheet,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.sheet)),
      titleTextStyle: const TextStyle(fontFamily: _fontFamily, fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.text),
      contentTextStyle: const TextStyle(fontFamily: _fontFamily, fontSize: 15, fontWeight: FontWeight.w500, height: 1.4, color: AppColors.neutralFg),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.sheet,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
      ),
      showDragHandle: true,
      dragHandleColor: Color(0xFFD1D1D6),
    ),
  );
}
