import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// WAKE のデザイン：Apple（iOS）風の、静かで奥行きのある夜。
///
/// 深い墨色の背景に、持ち上がったダークグレーの面（iOSの設定画面のようなグループ）、
/// 髪の毛ほどの細い区切り線、そしてアクセントは青緑（#5CF2D6）1色だけ。
/// 色は控えめに、余白とタイポgrafィ（字の大きさの段差）で「かっこよさ」を出す。
abstract final class AppColors {
  /// 画面のいちばん奥。ほぼ黒に、ほんのり寒色。
  static const background = Color(0xFF0A0E11);

  /// 下から出る画面（モーダル）の背景。透けない。
  static const sheet = Color(0xFF15191D);

  /// 持ち上がった面（カード・セル）。iOSのグループセルのような、少し明るいダークグレー。
  static const card = Color(0xFF1B2024);

  /// 面のふち（ヘアライン）。白のごく薄いもの。
  static const cardLine = Color(0x14FFFFFF);

  /// 丸いアイコン（頭文字）の下地。
  static const avatar = Color(0x14FFFFFF);

  /// 入力欄・控えめなボタンのふち。
  static const border = Color(0x1FFFFFFF);

  /// アクセント（青緑）。使うのは最小限に。
  static const accent = Color(0xFF5CF2D6);

  /// アクセントの上に乗せる文字・記号の色（濃い緑）。
  static const onAccent = Color(0xFF042720);

  /// いちばん読ませたい文字。
  static const text = Color(0xFFF2F6F5);

  /// 補助の文字（iOSのsecondary label）。
  static const muted = Color(0xFF8A9A9C);

  static const green = Color(0xFF5CF2D6);
  static const greenBg = Color(0x1F5CF2D6);

  /// 寝坊中・警告のピンク寄りの色。
  static const late = Color(0xFFFF8792);
  static const lateLine = Color(0x4DFF8792);
  static const lateBg = Color(0x1AFF8792);
  static const amberBg = Color(0x1AFF8792);

  static const neutralBg = Color(0x14FFFFFF);
  static const neutralFg = Color(0xFFB7C6C7);

  /// 取り消しなど、気をつけてほしい操作（iOSのsystemRed寄り）。
  static const danger = Color(0xFFFF5A5F);
  static const answer = Color(0xFF5CF2D6);

  /// アラーム画面（鳴っているとき）はさらに暗く。
  static const alarmBg = Color(0xFF05090B);
  static const alarmCard = Color(0x14FFFFFF);
  static const alarmMuted = Color(0xFFA6C2BF);
}

/// よく使う角丸・余白。iOSのグループ（角丸の大きな面）に合わせる。
abstract final class AppRadius {
  static const card = 18.0;
  static const button = 14.0;
  static const field = 14.0;
  static const sheet = 28.0;
  static const pill = 999.0;
}

/// 数字用の文字（時刻など）。
const numberFont = 'SpaceGrotesk';

/// 数字用フォントにない文字（日本語）は、同梱の日本語フォントで出す。
const numberFallback = ['NotoSansJP'];

const _fontFamily = 'NotoSansJP';

/// 画面全体の背景：上にほのかな青緑の明かり、下の隅にかすかな青。Apple風に控えめ。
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
            center: Alignment(-0.5, -1.0),
            radius: 1.3,
            colors: [Color(0x1F2BE0C4), Color(0x00000000)],
          ),
        ),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(1.1, 1.2),
              radius: 1.1,
              colors: [Color(0x142E6CB8), Color(0x00000000)],
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// すりガラスの面（iOSのマテリアル風）。背景をぼかして、うっすら明るくする。
/// タブバーやバーで使う。
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius,
    this.blur = 24,
    this.tint = const Color(0xCC12171A),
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
            border: border ? Border.all(color: AppColors.cardLine) : null,
          ),
          child: child,
        ),
      ),
    );
  }
}

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: AppColors.accent,
    onPrimary: AppColors.onAccent,
    secondary: AppColors.accent,
    surface: AppColors.card,
    onSurface: AppColors.text,
    surfaceContainerHighest: AppColors.card,
    outline: AppColors.border,
    error: AppColors.danger,
  );

  // iOS風の字の段差。本文は少しゆったり、見出しは太く詰める。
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
    brightness: Brightness.dark,
    useMaterial3: true,
    fontFamily: _fontFamily,
    scaffoldBackgroundColor: Colors.transparent,
    colorScheme: scheme,
    textTheme: textTheme,
    // Apple風に、押したときの波紋（リップル）は出さない。
    splashFactory: NoSplash.splashFactory,
    highlightColor: const Color(0x0FFFFFFF),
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
        fontSize: 20,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
        color: AppColors.text,
      ),
    ),
    // 主ボタン：青緑のべた塗り、角丸、太字。
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.accent,
        foregroundColor: AppColors.onAccent,
        disabledBackgroundColor: const Color(0x335CF2D6),
        disabledForegroundColor: const Color(0x66042720),
        minimumSize: const Size(44, 50),
        elevation: 0,
        textStyle: const TextStyle(fontFamily: _fontFamily, fontWeight: FontWeight.w800, fontSize: 16, letterSpacing: -0.2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
      ),
    ),
    // 副ボタン：iOS風に、ふちではなく「うっすら灰色の面」。
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text,
        minimumSize: const Size(44, 50),
        backgroundColor: const Color(0x14FFFFFF),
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
    // 入力欄：ふち線ではなく、うっすら明るい面。フォーカスで青緑の細い線。
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0x0DFFFFFF),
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
        borderSide: const BorderSide(color: AppColors.cardLine),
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
        (s) => s.contains(WidgetState.selected) ? AppColors.accent : const Color(0x33FFFFFF),
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    iconTheme: const IconThemeData(color: AppColors.text),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: const Color(0xF2232A2E),
      contentTextStyle: const TextStyle(
        fontFamily: _fontFamily,
        color: AppColors.text,
        fontWeight: FontWeight.w600,
        fontSize: 14,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      behavior: SnackBarBehavior.floating,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.sheet,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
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
      dragHandleColor: Color(0x33FFFFFF),
    ),
  );
}
