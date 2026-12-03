import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// ─── Palette ──────────────────────────────────────────────────────────────────

class AppPalette {
  final String name;
  final Color primary;   // main accent (buttons, active states, glows)
  final Color secondary; // highlight accent (gradient pair, rim lights)

  const AppPalette({
    required this.name,
    required this.primary,
    required this.secondary,
  });
}

// ─── Palette library ──────────────────────────────────────────────────────────

class AppPaletteLibrary {
  static const cobaltCyan = AppPalette(
    name: 'Cobalt Cyan',
    primary: Color(0xFF2563EB),
    secondary: Color(0xFF06B6D4),
  );

  static const all = [cobaltCyan];
  static const defaultPalette = cobaltCyan;

  AppPaletteLibrary._();
}

// ─── Semantic colour tokens ───────────────────────────────────────────────────
//
// Screens read these through `context.colors` instead of hard-coding hex.
//
// Dark is a neutral charcoal with ONE accent (blue, for data and selection)
// and three meaning colours (success / danger / gold). All four are tuned to
// the same perceived lightness so they read as one set. Light keeps the
// values the screens used before the tokens existed.

/// Names a colour token without needing a [BuildContext], for const data.
enum AppHue {
  accent,
  accentStrong,
  accentAlt,
  success,
  danger,
  warning,
  gold,
  neutral,
}

@immutable
class AppColors extends ThemeExtension<AppColors> {
  /// Data and selection: charts, progress, active states.
  final Color accent;

  /// Accent used for interface chrome (borders, pills, selected controls).
  final Color accentStrong;

  /// Second data series, where two things must be told apart. Dark uses a
  /// neutral grey here: the accent is the only hue besides the meaning colours.
  final Color accentAlt;

  /// Done, improved, on track.
  final Color success;

  /// Dropped, destructive, error.
  final Color danger;

  /// Caution: needs attention but not an error. Dark shares gold.
  final Color warning;

  /// Personal records and achievements.
  final Color gold;

  /// Text and icons on top of a solid accent / success / gold fill.
  final Color onSolid;

  /// Primary call-to-action fill and its foreground.
  final Color cta;
  final Color onCta;

  /// The Today hero button: a two-stop gradient and its foreground.
  final Color heroStart;
  final Color heroEnd;
  final Color onHero;

  /// Soft shadow under the hero button. Transparent means no glow.
  final Color heroGlow;

  /// Bottom sheets and full-screen overlays, and their deeper gradient stop.
  final Color sheet;
  final Color sheetDeep;

  /// Inactive data (empty bars, "0 sets") and its dimmer partner.
  final Color neutral;
  final Color neutralDim;

  /// Muscle-volume status (text-safe on the current background).
  final Color volumeUnder;
  final Color volumeOptimal;
  final Color volumeOver;

  /// Mini bar charts: the current period and the earlier ones.
  final Color chartBar;
  final Color chartBarPast;

  /// Whether tinted pills and badges also draw a same-colour outline.
  /// Dark leaves them as plain fills.
  final bool pillOutlines;

  /// Colour for small decorative icons. Null lets each keep its own hue;
  /// dark sets one neutral so the accent stays the only colour.
  final Color? decorativeIcon;

  const AppColors({
    required this.accent,
    required this.accentStrong,
    required this.accentAlt,
    required this.success,
    required this.danger,
    required this.warning,
    required this.gold,
    required this.onSolid,
    required this.cta,
    required this.onCta,
    required this.heroStart,
    required this.heroEnd,
    required this.onHero,
    required this.heroGlow,
    required this.sheet,
    required this.sheetDeep,
    required this.neutral,
    required this.neutralDim,
    required this.volumeUnder,
    required this.volumeOptimal,
    required this.volumeOver,
    required this.chartBar,
    required this.chartBarPast,
    required this.pillOutlines,
    required this.decorativeIcon,
  });

  // Charcoal greys used by the dark theme.
  static const darkBackground = Color(0xFF1C1C20);
  static const darkSurface = Color(0xFF26262B);
  static const darkSurfaceHigh = Color(0xFF333339);
  static const darkText = Color(0xFFEEEEF1);
  static const darkTextMuted = Color(0xFF9D9EA5);


  static const dark = AppColors(
    accent: Color(0xFF7FBCF0),
    accentStrong: Color(0xFF7FBCF0),
    accentAlt: Color(0xFFAEAFB6),
    success: Color(0xFF52CD86),
    danger: Color(0xFFEF6567),
    warning: Color(0xFFEEC651),
    gold: Color(0xFFEEC651),
    onSolid: Color(0xFF17171A),
    cta: darkText,
    onCta: darkBackground,
    heroStart: darkText,
    heroEnd: darkText,
    onHero: darkBackground,
    heroGlow: Colors.transparent,
    sheet: Color(0xFF222226),
    sheetDeep: darkBackground,
    neutral: Color(0xFF7A7A7F),
    neutralDim: Color(0xFF47474C),
    volumeUnder: Color(0xFFEEC651),
    volumeOptimal: Color(0xFF52CD86),
    volumeOver: Color(0xFFEF6567),
    chartBar: Color(0xFF7FBCF0),
    chartBarPast: Color(0xFF7FBCF0),
    pillOutlines: false,
    decorativeIcon: Color(0xFFAEAFB6),
  );

  static const light = AppColors(
    accent: Color(0xFF38BDF8),
    accentStrong: Color(0xFF6366F1),
    accentAlt: Color(0xFF818CF8),
    success: Color(0xFF34D399),
    danger: Color(0xFFFF453A),
    warning: Color(0xFFFF9F0A),
    gold: Color(0xFFFBBF24),
    onSolid: Color(0xFF06131A),
    cta: Color(0xFF2563EB),
    onCta: Colors.white,
    heroStart: Color(0xFF34D399),
    heroEnd: Color(0xFF0EA5E9),
    onHero: Color(0xFF06131A),
    heroGlow: Color(0x4034D399),
    sheet: Color(0xFF141428),
    sheetDeep: Color(0xFF0F172A),
    neutral: Color(0xFF64748B),
    neutralDim: Color(0xFF334155),
    volumeUnder: Color(0xFF6D28D9),
    volumeOptimal: Color(0xFF047857),
    volumeOver: Color(0xFFBE123C),
    chartBar: Color(0xFF34D399),
    chartBarPast: Color(0xFF818CF8),
    pillOutlines: true,
    decorativeIcon: null,
  );

  /// A quiet background wash of [color] for a tinted card or pill.
  Color wash(Color color, [double amount = 0.16]) =>
      Color.alphaBlend(color.withValues(alpha: amount), sheet);

  /// Outline colour for a tinted pill: [color] where outlines are on,
  /// invisible (but still occupying its width) where they are off.
  Color outline(Color color) =>
      pillOutlines ? color : color.withValues(alpha: 0);

  /// The token a named [AppHue] stands for.
  Color hue(AppHue hue) => switch (hue) {
        AppHue.accent => accent,
        AppHue.accentStrong => accentStrong,
        AppHue.accentAlt => accentAlt,
        AppHue.success => success,
        AppHue.danger => danger,
        AppHue.warning => warning,
        AppHue.gold => gold,
        AppHue.neutral => neutral,
      };

  /// Colour for a small decorative icon tagged with [hue]. Neutral in dark.
  Color icon(AppHue hue) => decorativeIcon ?? this.hue(hue);

  /// Colours for telling a list of otherwise equal cards apart (challenges).
  /// Themes that keep decorative hues cycle through five; dark uses the accent.
  List<Color> get cardHues => decorativeIcon == null
      ? [accent, success, accentAlt, warning, danger]
      : [accent];

  /// A flat card fill carrying a hint of [color], for an emphasised card.
  Color tintedSurface(Color color, [double amount = 0.14]) =>
      Color.alphaBlend(color.withValues(alpha: amount), darkSurface);

  /// Confetti for the PR celebration.
  List<Color> get confetti =>
      [gold, accentStrong, danger, accent, success, warning];

  /// Effort ramp from hardest to easiest, in five steps.
  List<Color> get effortRamp =>
      [danger, Color.lerp(danger, gold, 0.5)!, gold, accentAlt, accent];

  @override
  AppColors copyWith({
    Color? accent,
    Color? accentStrong,
    Color? accentAlt,
    Color? success,
    Color? danger,
    Color? warning,
    Color? gold,
    Color? onSolid,
    Color? cta,
    Color? onCta,
    Color? heroStart,
    Color? heroEnd,
    Color? onHero,
    Color? heroGlow,
    Color? sheet,
    Color? sheetDeep,
    Color? neutral,
    Color? neutralDim,
    Color? volumeUnder,
    Color? volumeOptimal,
    Color? volumeOver,
    Color? chartBar,
    Color? chartBarPast,
    bool? pillOutlines,
    Color? decorativeIcon,
  }) =>
      AppColors(
        accent: accent ?? this.accent,
        accentStrong: accentStrong ?? this.accentStrong,
        accentAlt: accentAlt ?? this.accentAlt,
        success: success ?? this.success,
        danger: danger ?? this.danger,
        warning: warning ?? this.warning,
        gold: gold ?? this.gold,
        onSolid: onSolid ?? this.onSolid,
        cta: cta ?? this.cta,
        onCta: onCta ?? this.onCta,
        heroStart: heroStart ?? this.heroStart,
        heroEnd: heroEnd ?? this.heroEnd,
        onHero: onHero ?? this.onHero,
        heroGlow: heroGlow ?? this.heroGlow,
        sheet: sheet ?? this.sheet,
        sheetDeep: sheetDeep ?? this.sheetDeep,
        neutral: neutral ?? this.neutral,
        neutralDim: neutralDim ?? this.neutralDim,
        volumeUnder: volumeUnder ?? this.volumeUnder,
        volumeOptimal: volumeOptimal ?? this.volumeOptimal,
        volumeOver: volumeOver ?? this.volumeOver,
        chartBar: chartBar ?? this.chartBar,
        chartBarPast: chartBarPast ?? this.chartBarPast,
        pillOutlines: pillOutlines ?? this.pillOutlines,
        decorativeIcon: decorativeIcon ?? this.decorativeIcon,
      );

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      accent: mix(accent, other.accent),
      accentStrong: mix(accentStrong, other.accentStrong),
      accentAlt: mix(accentAlt, other.accentAlt),
      success: mix(success, other.success),
      danger: mix(danger, other.danger),
      warning: mix(warning, other.warning),
      gold: mix(gold, other.gold),
      onSolid: mix(onSolid, other.onSolid),
      cta: mix(cta, other.cta),
      onCta: mix(onCta, other.onCta),
      heroStart: mix(heroStart, other.heroStart),
      heroEnd: mix(heroEnd, other.heroEnd),
      onHero: mix(onHero, other.onHero),
      heroGlow: mix(heroGlow, other.heroGlow),
      sheet: mix(sheet, other.sheet),
      sheetDeep: mix(sheetDeep, other.sheetDeep),
      neutral: mix(neutral, other.neutral),
      neutralDim: mix(neutralDim, other.neutralDim),
      volumeUnder: mix(volumeUnder, other.volumeUnder),
      volumeOptimal: mix(volumeOptimal, other.volumeOptimal),
      volumeOver: mix(volumeOver, other.volumeOver),
      chartBar: mix(chartBar, other.chartBar),
      chartBarPast: mix(chartBarPast, other.chartBarPast),
      pillOutlines: t < 0.5 ? pillOutlines : other.pillOutlines,
      decorativeIcon: t < 0.5 ? decorativeIcon : other.decorativeIcon,
    );
  }
}

extension AppColorsContext on BuildContext {
  /// The semantic colour tokens for the current theme. Falls back to the
  /// built-in set when a widget is pumped without the app theme (tests).
  AppColors get colors {
    final theme = Theme.of(this);
    return theme.extension<AppColors>() ??
        (theme.brightness == Brightness.dark
            ? AppColors.dark
            : AppColors.light);
  }
}

// ─── Theme builder ────────────────────────────────────────────────────────────

class AppThemeData {
  AppThemeData._();

  static ThemeData dark(AppPalette palette) => _build(palette, Brightness.dark);
  static ThemeData light(AppPalette palette) => _build(palette, Brightness.light);

  static ColorScheme _lightScheme(AppPalette palette) => ColorScheme.fromSeed(
        seedColor: palette.primary,
        brightness: Brightness.light,
      ).copyWith(
        primary: palette.primary,
        secondary: palette.secondary,
        surface: const Color(0xFFF0F8FF),
      );

  /// Dark ignores the palette's blue/cyan pair: every role is either a
  /// charcoal grey or the single accent, so nothing picks up a seed tint.
  static ColorScheme _darkScheme() {
    const c = AppColors.dark;
    return ColorScheme.fromSeed(
      seedColor: c.accent,
      brightness: Brightness.dark,
    ).copyWith(
      primary: c.accent,
      onPrimary: c.onSolid,
      primaryContainer: const Color(0xFF283F57),
      onPrimaryContainer: AppColors.darkText,
      secondary: c.accent,
      onSecondary: c.onSolid,
      secondaryContainer: AppColors.darkSurfaceHigh,
      onSecondaryContainer: AppColors.darkText,
      tertiary: c.accentAlt,
      onTertiary: c.onSolid,
      tertiaryContainer: AppColors.darkSurfaceHigh,
      onTertiaryContainer: AppColors.darkText,
      error: c.danger,
      onError: c.onSolid,
      surface: AppColors.darkSurface,
      onSurface: AppColors.darkText,
      onSurfaceVariant: AppColors.darkTextMuted,
      surfaceDim: AppColors.darkBackground,
      surfaceBright: AppColors.darkSurfaceHigh,
      surfaceContainerLowest: AppColors.darkBackground,
      surfaceContainerLow: c.sheet,
      surfaceContainer: AppColors.darkSurface,
      surfaceContainerHigh: const Color(0xFF2D2D32),
      surfaceContainerHighest: AppColors.darkSurfaceHigh,
      surfaceTint: Colors.transparent,
      outline: const Color(0xFF6A6A72),
      outlineVariant: const Color(0xFF3A3A40),
      inverseSurface: AppColors.darkText,
      onInverseSurface: AppColors.darkBackground,
      inversePrimary: const Color(0xFF2F6CA8),
    );
  }

  static ThemeData _build(AppPalette palette, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final colors = isDark ? AppColors.dark : AppColors.light;

    final colorScheme = isDark ? _darkScheme() : _lightScheme(palette);

    final scaffoldBg =
        isDark ? AppColors.darkBackground : const Color(0xFFDCEDFF);
    final appBarBg = isDark
        ? AppColors.darkBackground.withValues(alpha: 0.8)
        : const Color(0xCCDCEDFF);
    final titleColor =
        isDark ? AppColors.darkText : const Color(0xFF0F172A);
    // Selected tab: white in dark (the accent is kept for data), brand in light.
    final navSelected = isDark ? AppColors.darkText : palette.primary;

    // The one place the app's typeface is chosen.
    final baseText = GoogleFonts.interTextTheme(
      ThemeData(brightness: brightness).textTheme,
    );

    return ThemeData(
      colorScheme: colorScheme,
      useMaterial3: true,
      extensions: [colors],
      textTheme: isDark
          ? baseText.apply(
              bodyColor: colorScheme.onSurface,
              displayColor: colorScheme.onSurface,
            )
          : baseText,
      scaffoldBackgroundColor: scaffoldBg,
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        color: colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.06),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colors.cta,
          foregroundColor: colors.onCta,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          minimumSize: const Size.fromHeight(48),
        ),
      ),
      bottomSheetTheme: isDark
          ? BottomSheetThemeData(
              backgroundColor: colors.sheet,
              modalBackgroundColor: colors.sheet,
              surfaceTintColor: Colors.transparent,
            )
          : null,
      dialogTheme: isDark
          ? const DialogThemeData(
              backgroundColor: Color(0xFF2D2D32),
              surfaceTintColor: Colors.transparent,
            )
          : null,
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: appBarBg,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: titleColor,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
        iconTheme: IconThemeData(color: titleColor),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scaffoldBg,
        elevation: 0,
        height: 64,
        surfaceTintColor: Colors.transparent,
        indicatorColor: navSelected.withValues(alpha: isDark ? 0.14 : 0.22),
        indicatorShape: const StadiumBorder(),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: navSelected,
            );
          }
          return TextStyle(
            fontSize: 12,
            color: isDark
                ? Colors.white.withValues(alpha: 0.55)
                : Colors.black.withValues(alpha: 0.45),
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: navSelected);
          }
          return IconThemeData(
            color: isDark
                ? Colors.white.withValues(alpha: 0.55)
                : Colors.black.withValues(alpha: 0.45),
          );
        }),
      ),
      dividerTheme: DividerThemeData(
        color: isDark
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.black.withValues(alpha: 0.08),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colorScheme.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.12)
                : Colors.black.withValues(alpha: 0.12),
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.12)
                : Colors.black.withValues(alpha: 0.12),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: isDark ? colors.accent : palette.secondary,
          ),
        ),
        isDense: true,
      ),
    );
  }
}
