import 'package:flutter/material.dart';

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

  // ── UI rework tokens (docs/specs/2026-12-03-ui-rework-design.md §3.1) ──

  /// Screen. Flat, nothing painted on it.
  final Color background;

  /// Cards and the tab bar base.
  final Color surface;

  /// Insets inside a card: fields, values, tiles, secondary buttons, tracks.
  final Color surfaceHigh;

  /// Bottom sheets and dialogs built from the kit. Dark matches [sheet];
  /// light is a plain neutral while the legacy light [sheet] stays navy for
  /// the screens that still use it.
  final Color sheetSurface;

  /// Titles, values, body text.
  final Color text;

  /// Labels, metadata, subtitles, inactive tabs.
  final Color textMuted;

  /// Placeholders, disabled, axis labels. Never for information the user
  /// must read.
  final Color textFaint;

  /// Hairlines inside lists. Prefer spacing.
  final Color divider;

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
    required this.background,
    required this.surface,
    required this.surfaceHigh,
    required this.sheetSurface,
    required this.text,
    required this.textMuted,
    required this.textFaint,
    required this.divider,
  });

  // Charcoal greys used by the dark theme.
  static const darkBackground = Color(0xFF1C1C20);
  static const darkSurface = Color(0xFF26262B);
  static const darkSurfaceHigh = Color(0xFF333339);
  static const darkText = Color(0xFFEEEEF1);
  static const darkTextMuted = Color(0xFF9D9EA5);
  static const darkTextFaint = Color(0xFF6F7077);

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
    background: darkBackground,
    surface: darkSurface,
    surfaceHigh: darkSurfaceHigh,
    sheetSurface: Color(0xFF222226),
    text: darkText,
    textMuted: darkTextMuted,
    textFaint: darkTextFaint,
    divider: Color(0x0FFFFFFF), // white at 6%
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
    volumeUnder: Color(0xFFA16207), // dark gold, text-safe on white
    volumeOptimal: Color(0xFF047857),
    volumeOver: Color(0xFFBE123C),
    chartBar: Color(0xFF34D399),
    chartBarPast: Color(0xFF818CF8),
    pillOutlines: true,
    decorativeIcon: null,
    // Plain neutral light set (spec §6). The rest of light is legacy until
    // the light-theme ticket.
    background: Color(0xFFF4F4F6),
    surface: Color(0xFFFFFFFF),
    surfaceHigh: Color(0xFFE9E9EE),
    sheetSurface: Color(0xFFFFFFFF),
    text: Color(0xFF1C1C20),
    textMuted: Color(0xFF66676E),
    textFaint: Color(0xFF9A9BA2),
    divider: Color(0x14000000), // black at 8%
  );

  /// A tinted fill: [color] at about 15% over [surface]. The only way to
  /// tint a badge, tile or row; never a border.
  Color wash(Color color, [double amount = 0.16]) =>
      Color.alphaBlend(color.withValues(alpha: amount), surface);

  /// Fill behind the selected tab-bar item (white at 12% in dark).
  Color get selectedFill => text.withValues(alpha: 0.12);

  /// The one soft shadow allowed in the app: under the floating tab bar.
  Color get tabBarShadow => const Color(0x59000000);

  /// The hero card's corner glow (the other allowed exception).
  Color get heroCornerGlow => accent.withValues(alpha: 0.24);

  /// Accent pushed back toward the track: earlier periods beside the
  /// current one in a small bar chart.
  Color get accentDim => Color.lerp(accent, surfaceHigh, 0.55)!;

  /// Volume as a single-hue ramp: [accent] in three steps over
  /// [surfaceHigh] (low, mid, high). Used by the anatomical body map; an
  /// untrained muscle stays [surfaceHigh].
  List<Color> get volumeRamp => [
        Color.lerp(surfaceHigh, accent, 0.42)!,
        Color.lerp(surfaceHigh, accent, 0.7)!,
        accent,
      ];

  /// Transparent [surface], the outer stop of the hero glow.
  Color get surfaceClear => surface.withValues(alpha: 0);

  /// Transparent [background], the start of the fade under the tab bar.
  Color get backgroundClear => background.withValues(alpha: 0);

  /// Ripple and pressed overlay on kit controls.
  Color get pressedOverlay => text.withValues(alpha: 0.08);

  /// Modal barrier behind sheets and dialogs.
  Color get scrim => const Color(0x99000000);

  /// The YouTube play mark beside a reference-video link: the one brand
  /// colour the app allows (spec §5), the same in both themes.
  Color get youtube => const Color(0xFFFF0000);

  /// The white play triangle on the [youtube] mark.
  Color get onYoutube => const Color(0xFFFFFFFF);

  /// [scrim] faded in by [t] (0–1), for overlays that animate their barrier.
  Color scrimAt(double t) => scrim.withValues(alpha: scrim.a * t.clamp(0, 1));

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

  /// Confetti for the PR celebration: gold and neutrals only, since gold is
  /// the colour of a PR.
  List<Color> get confetti =>
      [gold, gold, Color.lerp(gold, text, 0.5)!, text, textMuted, gold];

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
    Color? background,
    Color? surface,
    Color? surfaceHigh,
    Color? sheetSurface,
    Color? text,
    Color? textMuted,
    Color? textFaint,
    Color? divider,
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
        background: background ?? this.background,
        surface: surface ?? this.surface,
        surfaceHigh: surfaceHigh ?? this.surfaceHigh,
        sheetSurface: sheetSurface ?? this.sheetSurface,
        text: text ?? this.text,
        textMuted: textMuted ?? this.textMuted,
        textFaint: textFaint ?? this.textFaint,
        divider: divider ?? this.divider,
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
      background: mix(background, other.background),
      surface: mix(surface, other.surface),
      surfaceHigh: mix(surfaceHigh, other.surfaceHigh),
      sheetSurface: mix(sheetSurface, other.sheetSurface),
      text: mix(text, other.text),
      textMuted: mix(textMuted, other.textMuted),
      textFaint: mix(textFaint, other.textFaint),
      divider: mix(divider, other.divider),
    );
  }
}

// ─── Type scale ───────────────────────────────────────────────────────────────
//
// Spec §3.2. Inter everywhere, tabular figures on every style so numbers
// line up. No other sizes: build text from these and nothing else.

@immutable
class AppTypography extends ThemeExtension<AppTypography> {
  /// 28 / 800, tracking -0.4. Title of a tab root ("Today").
  final TextStyle display;

  /// 20 / 700. Title of a pushed screen, hero card title.
  final TextStyle title;

  /// 17 / 700. Card title, exercise name, sheet title.
  final TextStyle headline;

  /// 15 / 500. Rows, values in fields.
  final TextStyle body;

  /// 13 / 500, muted. Card labels, metadata, subtitles.
  final TextStyle meta;

  /// 11 / 600, tracking +0.8, muted. Write it in caps (the kit's
  /// [GroupLabel] does). Hero eyebrow and list-group labels only.
  final TextStyle eyebrow;

  /// 28 / 800. The one headline number of a card.
  final TextStyle stat;

  /// 20 / 700. Secondary numbers.
  final TextStyle statSmall;

  /// 15 / 700. Buttons.
  final TextStyle button;

  /// 13 / 600, accent. Text actions and links.
  final TextStyle link;

  /// 12 / 700. Status badge label (colour set by the badge).
  final TextStyle badge;

  /// 11 / 500, faint. Chart axis labels.
  final TextStyle axis;

  const AppTypography({
    required this.display,
    required this.title,
    required this.headline,
    required this.body,
    required this.meta,
    required this.eyebrow,
    required this.stat,
    required this.statSmall,
    required this.button,
    required this.link,
    required this.badge,
    required this.axis,
  });

  /// The app's typeface, declared under `fonts:` in pubspec.yaml.
  static const String fontFamily = 'Inter';

  /// Builds the scale on top of [base] (the font) in the colours of [c].
  factory AppTypography.from(AppColors c, [TextStyle base = const TextStyle()]) {
    final b = base.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
      color: c.text,
      letterSpacing: 0,
      decoration: TextDecoration.none,
    );
    return AppTypography(
      display: b.copyWith(
          fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.4, height: 1.15),
      title: b.copyWith(fontSize: 20, fontWeight: FontWeight.w700, height: 1.2),
      headline: b.copyWith(fontSize: 17, fontWeight: FontWeight.w700, height: 1.25),
      body: b.copyWith(fontSize: 15, fontWeight: FontWeight.w500, height: 1.3),
      meta: b.copyWith(
          fontSize: 13, fontWeight: FontWeight.w500, height: 1.3, color: c.textMuted),
      eyebrow: b.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.8,
          height: 1.3,
          color: c.textMuted),
      stat: b.copyWith(
          fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.3, height: 1.1),
      statSmall: b.copyWith(fontSize: 20, fontWeight: FontWeight.w700, height: 1.2),
      button: b.copyWith(fontSize: 15, fontWeight: FontWeight.w700, height: 1.2),
      link: b.copyWith(
          fontSize: 13, fontWeight: FontWeight.w600, height: 1.3, color: c.accent),
      badge: b.copyWith(fontSize: 12, fontWeight: FontWeight.w700, height: 1.25),
      axis: b.copyWith(
          fontSize: 11, fontWeight: FontWeight.w500, height: 1.2, color: c.textFaint),
    );
  }

  @override
  AppTypography copyWith({
    TextStyle? display,
    TextStyle? title,
    TextStyle? headline,
    TextStyle? body,
    TextStyle? meta,
    TextStyle? eyebrow,
    TextStyle? stat,
    TextStyle? statSmall,
    TextStyle? button,
    TextStyle? link,
    TextStyle? badge,
    TextStyle? axis,
  }) =>
      AppTypography(
        display: display ?? this.display,
        title: title ?? this.title,
        headline: headline ?? this.headline,
        body: body ?? this.body,
        meta: meta ?? this.meta,
        eyebrow: eyebrow ?? this.eyebrow,
        stat: stat ?? this.stat,
        statSmall: statSmall ?? this.statSmall,
        button: button ?? this.button,
        link: link ?? this.link,
        badge: badge ?? this.badge,
        axis: axis ?? this.axis,
      );

  @override
  AppTypography lerp(AppTypography? other, double t) {
    if (other == null) return this;
    TextStyle mix(TextStyle a, TextStyle b) => TextStyle.lerp(a, b, t)!;
    return AppTypography(
      display: mix(display, other.display),
      title: mix(title, other.title),
      headline: mix(headline, other.headline),
      body: mix(body, other.body),
      meta: mix(meta, other.meta),
      eyebrow: mix(eyebrow, other.eyebrow),
      stat: mix(stat, other.stat),
      statSmall: mix(statSmall, other.statSmall),
      button: mix(button, other.button),
      link: mix(link, other.link),
      badge: mix(badge, other.badge),
      axis: mix(axis, other.axis),
    );
  }
}

// ─── Space and shape ──────────────────────────────────────────────────────────
//
// Spec §3.3. Grid of 4; these are the only gaps.

abstract final class AppSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;

  /// Left/right margin of every screen.
  static const double gutter = 16;

  /// Inner padding of a card or sheet.
  static const double card = 16;

  /// Vertical gap between two cards.
  static const double cardGap = 12;

  /// Minimum height of a tappable row.
  static const double rowMin = 48;
}

abstract final class AppRadius {
  /// Cards.
  static const double card = 20;

  /// Fields, segmented tracks, snack bars.
  static const double control = 12;

  /// Primary and secondary buttons.
  static const double button = 14;

  /// Icon tiles, done toggles and choices.
  static const double tile = 10;

  /// Selected segment, small insets.
  static const double small = 8;

  /// Top corners of a bottom sheet.
  static const double sheet = 24;

  /// Full rounding: tab bar and status badges only.
  static const double full = 999;
}

// ─── Context access ───────────────────────────────────────────────────────────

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

  /// The type scale for the current theme (`context.type.headline`). Falls
  /// back to a font-less scale in the current colours outside the app theme.
  AppTypography get type =>
      Theme.of(this).extension<AppTypography>() ??
      AppTypography.from(colors);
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

    final scaffoldBg = colors.background;
    // Opaque, so content never shows under the status bar.
    final appBarBg = colors.background;
    final titleColor =
        isDark ? AppColors.darkText : const Color(0xFF0F172A);
    // Selected tab: white in dark (the accent is kept for data), brand in light.
    final navSelected = isDark ? AppColors.darkText : palette.primary;

    // The one place the app's typeface is chosen.
    // Inter is bundled (assets/fonts, weights 400-800) so every weight renders
    // offline; a runtime-fetched family only carries the one weight it loaded.
    final baseText = ThemeData(brightness: brightness)
        .textTheme
        .apply(fontFamily: AppTypography.fontFamily);
    final type = AppTypography.from(
      colors,
      const TextStyle(fontFamily: AppTypography.fontFamily),
    );

    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.control),
    );
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.button),
    );
    OutlineInputBorder inputBorder([BorderSide side = BorderSide.none]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          borderSide: side,
        );

    return ThemeData(
      colorScheme: colorScheme,
      useMaterial3: true,
      extensions: [colors, type],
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

      // ── Buttons ───────────────────────────────────────────────────────────
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colors.cta,
          foregroundColor: colors.onCta,
          disabledBackgroundColor: colors.surfaceHigh,
          disabledForegroundColor: colors.textFaint,
          textStyle: type.button,
          shape: buttonShape,
          elevation: 0,
          minimumSize: const Size.fromHeight(48),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors.accent,
          disabledForegroundColor: colors.textFaint,
          textStyle: type.button.copyWith(fontWeight: FontWeight.w600),
          shape: controlShape,
          minimumSize: const Size(44, 44),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: colors.text,
          disabledForegroundColor: colors.textFaint,
        ),
      ),

      // ── Selection controls ────────────────────────────────────────────────
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.disabled)) return colors.textFaint;
          return s.contains(WidgetState.selected)
              ? colors.onCta
              : colors.textMuted;
        }),
        trackColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? colors.cta : colors.surfaceHigh),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        thumbIcon: const WidgetStatePropertyAll(null),
      ),

      // ── Fields ────────────────────────────────────────────────────────────
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceHigh,
        hintStyle: type.body.copyWith(color: colors.textFaint),
        labelStyle: type.body.copyWith(color: colors.textMuted),
        floatingLabelStyle: type.meta,
        helperStyle: type.meta,
        errorStyle: type.meta.copyWith(color: colors.danger),
        prefixIconColor: colors.textMuted,
        suffixIconColor: colors.textMuted,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: inputBorder(),
        enabledBorder: inputBorder(),
        disabledBorder: inputBorder(),
        focusedBorder: inputBorder(BorderSide(color: colors.accent, width: 1.5)),
        errorBorder: inputBorder(BorderSide(color: colors.danger, width: 1.5)),
        focusedErrorBorder:
            inputBorder(BorderSide(color: colors.danger, width: 1.5)),
        isDense: true,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: colors.accent,
        selectionHandleColor: colors.accent,
        selectionColor: colors.wash(colors.accent, 0.35),
      ),

      // ── Surfaces ──────────────────────────────────────────────────────────
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: isDark ? colors.sheet : null,
        modalBackgroundColor: isDark ? colors.sheet : null,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        dragHandleColor: colors.textFaint,
        dragHandleSize: const Size(36, 4),
        shape: const RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isDark ? colors.sheetSurface : null,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        titleTextStyle: type.headline,
        contentTextStyle: type.body.copyWith(color: colors.textMuted),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.surfaceHigh,
        contentTextStyle: type.body,
        actionTextColor: colors.accent,
        closeIconColor: colors.textMuted,
        elevation: 0,
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        shape: controlShape,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: isDark ? colors.sheetSurface : null,
        surfaceTintColor: Colors.transparent,
        textStyle: type.body,
        shape: controlShape,
      ),
      dividerTheme: DividerThemeData(
        color: colors.divider,
        thickness: 1,
        space: 1,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: colors.textMuted,
        titleTextStyle: type.body,
        subtitleTextStyle: type.meta,
        leadingAndTrailingTextStyle: type.meta,
        minTileHeight: AppSpace.rowMin,
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
        shape: controlShape,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.accent,
        linearTrackColor: colors.surfaceHigh,
        circularTrackColor: Colors.transparent,
        linearMinHeight: 6,
        borderRadius: BorderRadius.circular(3),
      ),

      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: appBarBg,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: isDark
            ? type.title
            : TextStyle(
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
    );
  }
}
