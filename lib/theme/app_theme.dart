import 'package:flutter/material.dart';

// ─── Colour scheme ────────────────────────────────────────────────────────────

/// The hue that carries actions and data, picked in Hub → Appearance. It
/// only swaps the accent-driven tokens (`accent`, `cta`/`onCta`, the selected
/// tab and the hero glow); surfaces, text and the meaning colours stay put.
enum AccentScheme {
  /// Royal blue button and a soft blue accent (the default).
  blue('Blue', 'Blue button, blue data'),

  /// A deeper, more saturated blue.
  cobalt('Cobalt', 'Deep cobalt blue'),

  /// A soft blue-violet, with dark text on buttons.
  periwinkle('Periwinkle', 'Soft blue-violet, dark button text'),

  /// Black-and-white interface; blue only in data, charts and progress.
  mono('Mono', 'White button, blue only in data'),

  /// A calm blue-green.
  teal('Teal', 'Calm blue-green'),

  /// A muted, earthy grey-green.
  sage('Sage', 'Earthy grey-green'),

  /// A warm, earthy clay.
  terracotta('Terracotta', 'Earthy clay orange'),

  /// A warm amber tuned to sit with green and red.
  amber('Amber', 'Warm amber, dark button text'),

  /// A soft pink.
  rose('Rose', 'Soft pink');

  const AccentScheme(this.label, this.description);

  final String label;
  final String description;

  /// The stored name back to a scheme; unknown or missing is [blue].
  static AccentScheme fromName(String? name) =>
      values.firstWhere((s) => s.name == name, orElse: () => blue);
}

/// The dark theme's ground, picked in Hub → Appearance → Background. Light
/// mode always uses its own pale grey.
enum BackgroundStyle {
  /// Cool slate with neutral cards lifted by a soft shadow.
  slate('Slate', 'Cool slate with lifted cards'),

  /// True black with grey cards and a glowing progress chart behind Today.
  black('Black', 'True black with a glowing chart'),

  /// Warm earthy brown with lifted cards and warm grey text.
  earth('Earth', 'Warm earthy brown'),

  /// The session screen's ground (cast iron and chalk) for the whole app.
  iron('Iron', 'Warm cast-iron black');

  const BackgroundStyle(this.label, this.description);

  final String label;
  final String description;

  /// The stored name back to a style; unknown or missing is [slate].
  static BackgroundStyle fromName(String? name) =>
      values.firstWhere((s) => s.name == name, orElse: () => slate);
}

// ─── Colour tokens ────────────────────────────────────────────────────────────
//
// Spec §3.1 (dark) and §6 (light). Screens read these through
// `context.colors` and never hold a hex value of their own.
//
// Dark is a neutral charcoal with one accent (blue, for data and links) and
// three meaning colours (success / danger / gold). Light is its neutral
// counterpart: the same structure on a pale grey, with a near-black primary
// button and the four hues darkened until they pass WCAG AA (4.5:1) as text
// on both `surface` and `background` (test/theme_contrast_test.dart).

@immutable
class AppColors extends ThemeExtension<AppColors> {
  /// Data and links: charts, rings, progress, suggestions, text actions.
  final Color accent;

  /// Done, improved, on track.
  final Color success;

  /// Dropped, destructive, error.
  final Color danger;

  /// Personal records; also caution (a goal off pace, a BMI out of range).
  final Color gold;

  /// Text and icons on top of a solid accent / success / gold fill.
  final Color onSolid;

  /// Primary button, selected segment and choice, and their foreground.
  final Color cta;
  final Color onCta;

  /// Screen. Flat, nothing painted on it.
  final Color background;

  /// Cards.
  final Color surface;

  /// Insets inside a card: fields, values, tiles, secondary buttons, tracks.
  final Color surfaceHigh;

  /// Bottom sheets and dialogs: a raised surface over the [scrim].
  final Color sheet;

  /// Titles, values, body text.
  final Color text;

  /// Labels, metadata, subtitles, inactive tabs.
  final Color textMuted;

  /// Placeholders, disabled, axis labels. Never for information the user
  /// must read.
  final Color textFaint;

  /// Hairlines inside lists. Prefer spacing.
  final Color divider;

  /// The floating tab bar's pill, its selected item and that item's label.
  final Color tabBar;
  final Color tabSelected;
  final Color onTabSelected;

  /// The one soft shadow allowed in the app: under the floating tab bar.
  final Color tabBarShadow;

  /// The soft shadow under every card, lifting it off the background.
  final Color cardShadow;

  /// A tint that cards fade into towards their right edge (the accent at
  /// about 7% on the black background, after Revolut); transparent
  /// otherwise. Text on a card stays readable over it.
  final Color cardTint;

  /// The hero card's corner glow (the other allowed exception).
  final Color heroGlow;

  /// Modal barrier behind sheets and dialogs.
  final Color scrim;

  const AppColors({
    required this.accent,
    required this.success,
    required this.danger,
    required this.gold,
    required this.onSolid,
    required this.cta,
    required this.onCta,
    required this.background,
    required this.surface,
    required this.surfaceHigh,
    required this.sheet,
    required this.text,
    required this.textMuted,
    required this.textFaint,
    required this.divider,
    required this.tabBar,
    required this.tabSelected,
    required this.onTabSelected,
    required this.tabBarShadow,
    required this.cardShadow,
    this.cardTint = const Color(0x00000000),
    required this.heroGlow,
    required this.scrim,
  });

  static const dark = AppColors(
    accent: Color(0xFF6FAAEA),
    success: Color(0xFF52CD86),
    danger: Color(0xFFF47C76),
    gold: Color(0xFFEEC651),
    onSolid: Color(0xFF17171A),
    cta: Color(0xFF3464CC),
    onCta: Color(0xFFFFFFFF),
    background: Color(0xFF181C21),
    surface: Color(0xFF2F3237),
    surfaceHigh: Color(0xFF3D4045),
    sheet: Color(0xFF25292F),
    text: Color(0xFFEEEEF1),
    textMuted: Color(0xFFB2B3BA),
    textFaint: Color(0xFF6F7077),
    divider: Color(0x0FFFFFFF), // white at 6%
    tabBar: Color(0xFF3D4045),
    tabSelected: Color(0x2E6FAAEA), // accent at 18%
    onTabSelected: Color(0xFFB5D3F5), // lighter accent: 5:1 on its wash
    tabBarShadow: Color(0x59000000), // black at 35%
    cardShadow: Color(0x4D000000), // black at 30%
    heroGlow: Color(0x3D6FAAEA), // accent at 24%
    scrim: Color(0x99000000), // black at 60%
  );

  static const light = AppColors(
    accent: Color(0xFF3065C0),
    success: Color(0xFF177A45),
    danger: Color(0xFFC8373B),
    gold: Color(0xFF8A6700),
    onSolid: Color(0xFFFFFFFF),
    cta: Color(0xFF3464CC),
    onCta: Color(0xFFFFFFFF),
    background: Color(0xFFF4F4F6),
    surface: Color(0xFFFFFFFF),
    surfaceHigh: Color(0xFFE9E9EE),
    sheet: Color(0xFFFFFFFF),
    text: Color(0xFF1C1C20),
    textMuted: Color(0xFF66676E),
    textFaint: Color(0xFF8E8F96),
    divider: Color(0x14000000), // black at 8%
    tabBar: Color(0xFFFFFFFF),
    tabSelected: Color(0x243065C0), // accent at 14%
    onTabSelected: Color(0xFF3065C0),
    tabBarShadow: Color(0x1F000000), // black at 12%
    cardShadow: Color(0x0F000000), // black at 6%
    heroGlow: Color(0x243065C0), // accent at 14%
    scrim: Color(0x66000000), // black at 40%
  );

  /// [dark] on true black: grey cards with no shadow (it would not show),
  /// for [BackgroundStyle.black].
  static final darkBlack = dark.copyWith(
    background: const Color(0xFF0C0C0D),
    surface: const Color(0xFF1E1F21),
    surfaceHigh: const Color(0xFF2C2E31),
    sheet: const Color(0xFF18191B),
    tabBar: const Color(0xFF2A2C2F),
    cardShadow: const Color(0x00000000),
  );

  /// [dark] on a warm earthy brown, with warm greys for secondary text, for
  /// [BackgroundStyle.earth].
  static final darkEarth = dark.copyWith(
    background: const Color(0xFF1C1A17),
    surface: const Color(0xFF2B2824),
    surfaceHigh: const Color(0xFF393530),
    sheet: const Color(0xFF23201C),
    tabBar: const Color(0xFF393530),
    textMuted: const Color(0xFFB9B3A8),
    textFaint: const Color(0xFF78736B),
  );

  /// [dark] on the session's cast-iron ground with chalk text, for
  /// [BackgroundStyle.iron]. The ground, cards, sheet and text are the
  /// [session] values; the accent and meaning colours stay the app's.
  static final darkIron = dark.copyWith(
    background: _Iron.background,
    surface: _Iron.surface,
    surfaceHigh: _Iron.surfaceHigh,
    sheet: _Iron.sheet,
    tabBar: _Iron.surfaceHigh,
    text: _Iron.chalk,
    textMuted: _Iron.textMuted,
    textFaint: _Iron.textFaint,
  );

  /// Iron and chalk (session spec §6.1): the active session's fixed palette.
  /// It ignores the accent scheme, the background style and the brightness;
  /// [AppThemeData.session] builds the session theme from it.
  ///
  /// [danger] is the 25 kg plate red. It is a fill (Stop, delete) and an
  /// icon colour: as small text it is under 4.5:1 on this ground.
  static const session = AppColors(
    accent: Color(0xFF7DA7F5),
    success: Color(0xFF57C987),
    danger: Color(0xFFD64538),
    gold: Color(0xFFEFC12E),
    onSolid: _Iron.background,
    cta: _Iron.chalk,
    onCta: _Iron.background,
    background: _Iron.background,
    surface: _Iron.surface,
    surfaceHigh: _Iron.surfaceHigh,
    sheet: _Iron.sheet,
    text: _Iron.chalk,
    textMuted: _Iron.textMuted,
    textFaint: _Iron.textFaint,
    divider: Color(0x0FFFFFFF), // white at 6%
    tabBar: _Iron.surfaceHigh,
    tabSelected: Color(0x2E7DA7F5), // accent at 18%
    onTabSelected: Color(0xFFBCD0F9),
    tabBarShadow: Color(0x59000000), // black at 35%
    cardShadow: Color(0x00000000),
    heroGlow: Color(0x3D7DA7F5), // accent at 24%
    scrim: Color(0x99000000), // black at 60%
  );

  /// The palette for [brightness] in [scheme]: [dark] or [light] with the
  /// scheme's accent tokens. Every result passes the same contrast checks
  /// (test/theme_contrast_test.dart).
  static AppColors of(
    Brightness brightness,
    AccentScheme scheme, [
    BackgroundStyle background = BackgroundStyle.slate,
  ]) {
    final isDark = brightness == Brightness.dark;
    final base = !isDark
        ? light
        : switch (background) {
            BackgroundStyle.slate => dark,
            BackgroundStyle.black => darkBlack,
            BackgroundStyle.earth => darkEarth,
            BackgroundStyle.iron => darkIron,
          };
    final colors = _withScheme(base, isDark, scheme);
    return isDark && background == BackgroundStyle.black
        ? colors.copyWith(cardTint: colors.accent.withValues(alpha: 0.07))
        : colors;
  }

  static AppColors _withScheme(
    AppColors base,
    bool isDark,
    AccentScheme scheme,
  ) {
    switch (scheme) {
      case AccentScheme.blue:
        return base;
      case AccentScheme.mono:
        return isDark
            ? base.copyWith(
                cta: const Color(0xFFEEEEF1),
                onCta: const Color(0xFF1C1C20),
                tabSelected: const Color(0x1FEEEEF1), // text at 12%
                onTabSelected: const Color(0xFFEEEEF1),
              )
            : base.copyWith(
                cta: const Color(0xFF1C1C20),
                onCta: const Color(0xFFFFFFFF),
                tabSelected: const Color(0xFF1C1C20),
                onTabSelected: const Color(0xFFFFFFFF),
              );
      case AccentScheme.periwinkle:
        return isDark
            ? base.copyWith(
                accent: const Color(0xFF8E9BFA),
                cta: const Color(0xFF8E9BFA),
                onCta: const Color(0xFF161A3D),
                tabSelected: const Color(0x2E8E9BFA), // accent at 18%
                onTabSelected: const Color(0xFFC3CAFD),
                heroGlow: const Color(0x3D8E9BFA), // accent at 24%
              )
            : base.copyWith(
                accent: const Color(0xFF4F5BD5),
                cta: const Color(0xFF8E9BFA),
                onCta: const Color(0xFF161A3D),
                tabSelected: const Color(0x244F5BD5), // accent at 14%
                onTabSelected: const Color(0xFF4F5BD5),
                heroGlow: const Color(0x244F5BD5),
              );
      case AccentScheme.cobalt:
        return _accented(
          base,
          isDark,
          darkAccent: const Color(0xFF7A9BFF),
          darkOnTab: const Color(0xFFAFC3FF),
          lightAccent: const Color(0xFF2F4FD8),
          cta: const Color(0xFF3358F0),
          onCta: const Color(0xFFFFFFFF),
        );
      case AccentScheme.teal:
        return _accented(
          base,
          isDark,
          darkAccent: const Color(0xFF4CC7C2),
          darkOnTab: const Color(0xFF85D9D6),
          lightAccent: const Color(0xFF0A6B67),
          cta: const Color(0xFF4CC7C2),
          onCta: const Color(0xFF0E1F1E),
        );
      case AccentScheme.sage:
        return _accented(
          base,
          isDark,
          darkAccent: const Color(0xFFA3C4A0),
          darkOnTab: const Color(0xFFBDD5BB),
          lightAccent: const Color(0xFF4A6E4B),
          cta: const Color(0xFFA3C4A0),
          onCta: const Color(0xFF16201A),
        );
      case AccentScheme.terracotta:
        return _accented(
          base,
          isDark,
          darkAccent: const Color(0xFFE8946E),
          darkOnTab: const Color(0xFFF0BBA2),
          lightAccent: const Color(0xFFA3502C),
          cta: const Color(0xFFE08660),
          onCta: const Color(0xFF1C1C20),
        );
      case AccentScheme.rose:
        return _accented(
          base,
          isDark,
          darkAccent: const Color(0xFFF497B6),
          darkOnTab: const Color(0xFFF8BACF),
          lightAccent: const Color(0xFFAE3A66),
          cta: const Color(0xFFF497B6),
          onCta: const Color(0xFF2A1520),
        );
      case AccentScheme.amber:
        return isDark
            ? base.copyWith(
                accent: const Color(0xFFF5A83C),
                cta: const Color(0xFFF5A83C),
                onCta: const Color(0xFF1C1C20),
                tabSelected: const Color(0x2EF5A83C), // accent at 18%
                onTabSelected: const Color(0xFFF8C27E),
                heroGlow: const Color(0x3DF5A83C), // accent at 24%
              )
            : base.copyWith(
                accent: const Color(0xFF8F5200),
                cta: const Color(0xFFF5A83C),
                onCta: const Color(0xFF1C1C20),
                tabSelected: const Color(0x248F5200), // accent at 14%
                onTabSelected: const Color(0xFF8F5200),
                heroGlow: const Color(0x248F5200),
              );
    }
  }

  /// A scheme whose accent tints the selected tab and the hero glow (18% /
  /// 24% in dark, 14% in light); the button is [cta] with [onCta] in both
  /// brightnesses, and light mode uses the darker [lightAccent] for text.
  static AppColors _accented(
    AppColors base,
    bool isDark, {
    required Color darkAccent,
    required Color darkOnTab,
    required Color lightAccent,
    required Color cta,
    required Color onCta,
  }) {
    final accent = isDark ? darkAccent : lightAccent;
    return base.copyWith(
      accent: accent,
      cta: cta,
      onCta: onCta,
      tabSelected: accent.withValues(alpha: isDark ? 0.18 : 0.14),
      onTabSelected: isDark ? darkOnTab : lightAccent,
      heroGlow: accent.withValues(alpha: isDark ? 0.24 : 0.14),
    );
  }

  /// A tinted fill: [color] at about 15% over [surface]. The only way to
  /// tint a badge, tile or row; never a border.
  Color wash(Color color, [double amount = 0.16]) =>
      Color.alphaBlend(color.withValues(alpha: amount), surface);

  /// Accent pushed back toward the track: earlier periods beside the
  /// current one in a small bar chart.
  Color get accentDim => Color.lerp(accent, surfaceHigh, 0.55)!;

  /// Exercise figure (MotionFigure), drawn on a [surfaceHigh] inset: the
  /// near-side limbs are [text], the far side recedes toward the inset, and
  /// equipment sits quietly between the two. Target limbs use [accent]
  /// (near) and [accentDim] (far).
  Color get figureFar => Color.lerp(text, surfaceHigh, 0.55)!;
  Color get figureProp => Color.lerp(textFaint, surfaceHigh, 0.15)!;
  Color get figurePropFill => Color.lerp(surfaceHigh, textFaint, 0.32)!;

  /// The room around a figure: the wall is the [surfaceHigh] inset itself,
  /// the floor a step darker, with faint seams, a skirting strip, and a
  /// flat contact shadow under the body. Flat tones only.
  bool get _darkInset => surfaceHigh.computeLuminance() < 0.3;
  Color get figureFloor => _darkInset
      ? Color.lerp(surfaceHigh, background, 0.55)!
      : Color.lerp(surfaceHigh, textFaint, 0.16)!;
  Color get figureSkirting => Color.lerp(surfaceHigh, figureFloor, 0.6)!;
  Color get figureSeam => Color.lerp(figureFloor, textFaint, 0.14)!;
  Color get figureShadow => _darkInset
      ? Color.lerp(figureFloor, const Color(0xFF000000), 0.3)!
      : Color.lerp(figureFloor, textFaint, 0.3)!;
  Color get figureWallSeam => Color.lerp(surfaceHigh, textFaint, 0.1)!;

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

  bool get _lightGround => background.computeLuminance() > 0.5;

  /// Frosted glass under the collapsed large-title header: the background
  /// at 50% over a blur ([AppBlur.chrome]), so the cards scrolling under it
  /// show through as soft shapes (Philips Hue, spec addendum 2026-12-05).
  Color get headerGlass => background.withValues(alpha: 0.5);

  /// The tab bar's glass, down to the bottom edge of the screen: a shade
  /// darker than the background in dark (as in Hue), the card white in
  /// light, over a blur, so content still shows through under the system
  /// navigation buttons (as in Instagram).
  Color get tabBarGlass => _lightGround
      ? surface.withValues(alpha: 0.6)
      : Color.lerp(background, const Color(0xFF000000), 0.4)!
          .withValues(alpha: 0.4);

  /// The hairline on top of the light tab bar; none in dark.
  Color get tabBarEdge => _lightGround ? divider : const Color(0x00000000);

  /// The YouTube play mark beside a reference-video link: the one brand
  /// colour the app allows (spec §5), the same in both themes.
  Color get youtube => const Color(0xFFFF0000);

  /// The white play triangle on the [youtube] mark.
  Color get onYoutube => const Color(0xFFFFFFFF);

  /// [scrim] faded in by [t] (0–1), for overlays that animate their barrier.
  Color scrimAt(double t) => scrim.withValues(alpha: scrim.a * t.clamp(0, 1));

  /// Confetti for the PR celebration: gold and neutrals only, since gold is
  /// the colour of a PR.
  List<Color> get confetti =>
      [gold, gold, Color.lerp(gold, text, 0.5)!, text, textMuted, gold];

  /// Effort from hardest to easiest, in five steps, from tokens only:
  /// red (failure), gold, then the accent fading back toward muted.
  List<Color> get effortRamp => [danger, gold, accent, accentDim, textMuted];

  @override
  AppColors copyWith({
    Color? accent,
    Color? success,
    Color? danger,
    Color? gold,
    Color? onSolid,
    Color? cta,
    Color? onCta,
    Color? background,
    Color? surface,
    Color? surfaceHigh,
    Color? sheet,
    Color? text,
    Color? textMuted,
    Color? textFaint,
    Color? divider,
    Color? tabBar,
    Color? tabSelected,
    Color? onTabSelected,
    Color? tabBarShadow,
    Color? cardShadow,
    Color? cardTint,
    Color? heroGlow,
    Color? scrim,
  }) =>
      AppColors(
        accent: accent ?? this.accent,
        success: success ?? this.success,
        danger: danger ?? this.danger,
        gold: gold ?? this.gold,
        onSolid: onSolid ?? this.onSolid,
        cta: cta ?? this.cta,
        onCta: onCta ?? this.onCta,
        background: background ?? this.background,
        surface: surface ?? this.surface,
        surfaceHigh: surfaceHigh ?? this.surfaceHigh,
        sheet: sheet ?? this.sheet,
        text: text ?? this.text,
        textMuted: textMuted ?? this.textMuted,
        textFaint: textFaint ?? this.textFaint,
        divider: divider ?? this.divider,
        tabBar: tabBar ?? this.tabBar,
        tabSelected: tabSelected ?? this.tabSelected,
        onTabSelected: onTabSelected ?? this.onTabSelected,
        tabBarShadow: tabBarShadow ?? this.tabBarShadow,
        cardShadow: cardShadow ?? this.cardShadow,
        cardTint: cardTint ?? this.cardTint,
        heroGlow: heroGlow ?? this.heroGlow,
        scrim: scrim ?? this.scrim,
      );

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      accent: mix(accent, other.accent),
      success: mix(success, other.success),
      danger: mix(danger, other.danger),
      gold: mix(gold, other.gold),
      onSolid: mix(onSolid, other.onSolid),
      cta: mix(cta, other.cta),
      onCta: mix(onCta, other.onCta),
      background: mix(background, other.background),
      surface: mix(surface, other.surface),
      surfaceHigh: mix(surfaceHigh, other.surfaceHigh),
      sheet: mix(sheet, other.sheet),
      text: mix(text, other.text),
      textMuted: mix(textMuted, other.textMuted),
      textFaint: mix(textFaint, other.textFaint),
      divider: mix(divider, other.divider),
      tabBar: mix(tabBar, other.tabBar),
      tabSelected: mix(tabSelected, other.tabSelected),
      onTabSelected: mix(onTabSelected, other.onTabSelected),
      tabBarShadow: mix(tabBarShadow, other.tabBarShadow),
      cardShadow: mix(cardShadow, other.cardShadow),
      cardTint: mix(cardTint, other.cardTint),
      heroGlow: mix(heroGlow, other.heroGlow),
      scrim: mix(scrim, other.scrim),
    );
  }
}

/// The cast-iron and chalk values shared by [AppColors.session],
/// [AppColors.darkIron] and the session floods.
abstract final class _Iron {
  static const background = Color(0xFF131210);
  static const surface = Color(0xFF1F1D1A);
  static const surfaceHigh = Color(0xFF2C2925);
  static const sheet = Color(0xFF1B1917);
  static const chalk = Color(0xFFF2EEE6);
  static const textMuted = Color(0xFFA9A398);
  static const textFaint = Color(0xFF77716A);

  /// The Done button's sub-label on chalk.
  static const onChalkMuted = Color(0xFF4B463D);
}

// ─── Session floods ───────────────────────────────────────────────────────────
//
// Session spec §6.1. A flood is the colour that rises or drains behind a
// session stage (the level is the timer). Each set carries the ink that
// reads on it; `StateFlood` (widgets/ui/state_flood.dart) hands the right
// set to each copy of the stage through `SessionInk`.

/// One flood and the ink that sits on it: text, muted text, the inset fill
/// for secondary buttons and chips, and the primary button.
@immutable
class FloodColors {
  /// The fill behind the stage.
  final Color flood;

  /// Titles, numerals, body text on [flood].
  final Color text;

  /// Labels and metadata on [flood].
  final Color muted;

  /// Secondary buttons, chips and tracks on [flood] (a translucent white or
  /// iron, so it reads as a step of the flood itself).
  final Color inset;

  /// The primary button's fill and label. Chalk with iron on the dark
  /// floods; iron with chalk on yellow and white.
  final Color primary;
  final Color onPrimary;

  /// A secondary line inside the primary button (the Done button's "Log
  /// 82.5 kg × 8").
  final Color onPrimaryMuted;

  const FloodColors({
    required this.flood,
    required this.text,
    required this.muted,
    required this.inset,
    required this.primary,
    required this.onPrimary,
    required this.onPrimaryMuted,
  });

  /// The iron ground itself (Lift, Finish, and the part of a stage above the
  /// level): chalk text, the [AppColors.session] surface as inset.
  static const ground = FloodColors(
    flood: _Iron.background,
    text: _Iron.chalk,
    muted: _Iron.textMuted,
    inset: _Iron.surface,
    primary: _Iron.chalk,
    onPrimary: _Iron.background,
    onPrimaryMuted: _Iron.onChalkMuted,
  );

  /// Rest: the 20 kg plate blue.
  static const rest = FloodColors(
    flood: Color(0xFF2450B8),
    text: _Iron.chalk,
    muted: Color(0xFFD6DFF6),
    inset: Color(0x29FFFFFF), // white at 16%
    primary: _Iron.chalk,
    onPrimary: _Iron.background,
    onPrimaryMuted: _Iron.onChalkMuted,
  );

  /// Rest after a new best: the 15 kg plate yellow, iron text.
  static const best = FloodColors(
    flood: Color(0xFFEFC12E),
    text: _Iron.background,
    muted: Color(0xFF57450A),
    inset: Color(0x1F131210), // iron at 12%
    primary: _Iron.background,
    onPrimary: _Iron.chalk,
    onPrimaryMuted: _Iron.textMuted,
  );

  /// Set up for the next exercise: the 5 kg plate white, iron text.
  static const setUp = FloodColors(
    flood: Color(0xFFE9E4DA),
    text: _Iron.background,
    muted: Color(0xFF57524A),
    inset: Color(0x1A131210), // iron at 10%
    primary: _Iron.background,
    onPrimary: _Iron.chalk,
    onPrimaryMuted: _Iron.textMuted,
  );

  /// A timed hold: the 10 kg plate green, rising.
  static const hold = FloodColors(
    flood: Color(0xFF1F7A49),
    text: _Iron.chalk,
    muted: Color(0xFFE6F3EA),
    inset: Color(0x29FFFFFF), // white at 16%
    primary: _Iron.chalk,
    onPrimary: _Iron.background,
    onPrimaryMuted: _Iron.onChalkMuted,
  );

  static FloodColors lerp(FloodColors a, FloodColors b, double t) {
    Color mix(Color x, Color y) => Color.lerp(x, y, t)!;
    return FloodColors(
      flood: mix(a.flood, b.flood),
      text: mix(a.text, b.text),
      muted: mix(a.muted, b.muted),
      inset: mix(a.inset, b.inset),
      primary: mix(a.primary, b.primary),
      onPrimary: mix(a.onPrimary, b.onPrimary),
      onPrimaryMuted: mix(a.onPrimaryMuted, b.onPrimaryMuted),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is FloodColors &&
      other.flood == flood &&
      other.text == text &&
      other.muted == muted &&
      other.inset == inset &&
      other.primary == primary &&
      other.onPrimary == onPrimary &&
      other.onPrimaryMuted == onPrimaryMuted;

  @override
  int get hashCode => Object.hash(
        flood,
        text,
        muted,
        inset,
        primary,
        onPrimary,
        onPrimaryMuted,
      );
}

/// The session floods as a theme extension, registered with the same values
/// in every theme (`context.floods.rest`), so a session view reads them the
/// same way whatever theme it is pumped in.
@immutable
class SessionFloods extends ThemeExtension<SessionFloods> {
  final FloodColors ground;
  final FloodColors rest;
  final FloodColors best;
  final FloodColors setUp;
  final FloodColors hold;

  const SessionFloods({
    required this.ground,
    required this.rest,
    required this.best,
    required this.setUp,
    required this.hold,
  });

  static const standard = SessionFloods(
    ground: FloodColors.ground,
    rest: FloodColors.rest,
    best: FloodColors.best,
    setUp: FloodColors.setUp,
    hold: FloodColors.hold,
  );

  @override
  SessionFloods copyWith({
    FloodColors? ground,
    FloodColors? rest,
    FloodColors? best,
    FloodColors? setUp,
    FloodColors? hold,
  }) =>
      SessionFloods(
        ground: ground ?? this.ground,
        rest: rest ?? this.rest,
        best: best ?? this.best,
        setUp: setUp ?? this.setUp,
        hold: hold ?? this.hold,
      );

  @override
  SessionFloods lerp(SessionFloods? other, double t) {
    if (other == null) return this;
    return SessionFloods(
      ground: FloodColors.lerp(ground, other.ground, t),
      rest: FloodColors.lerp(rest, other.rest, t),
      best: FloodColors.lerp(best, other.best, t),
      setUp: FloodColors.lerp(setUp, other.setUp, t),
      hold: FloodColors.lerp(hold, other.hold, t),
    );
  }
}

// ─── Type scale ───────────────────────────────────────────────────────────────
//
// Spec §3.2. Inter everywhere, tabular figures on every style so numbers
// line up. No other sizes: build text from these and nothing else.

@immutable
class AppTypography extends ThemeExtension<AppTypography> {
  /// 34 / 800, tracking -0.8. The large, collapsing title of a tab root
  /// ([LargeTitleScrollView]).
  final TextStyle largeTitle;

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

  // Session numerals (session spec §6.2): Barlow Condensed 700, tabular
  // figures, in the text colour. Session views recolour them from
  // `SessionInk`.

  /// 190, line height 0.9. The rest countdown.
  final TextStyle sessionTimer;

  /// 170, line height 0.9. The set-up countdown.
  final TextStyle sessionSetUp;

  /// 116, line height 0.9. Weight and reps on Lift; the hold timer.
  final TextStyle sessionValue;

  /// 56, line height 1.0. Time, sets and volume on Finish.
  final TextStyle sessionStat;

  /// 44, line height 1.0. The next set ("82.5 kg × 8").
  final TextStyle sessionNext;

  const AppTypography({
    required this.largeTitle,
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
    required this.sessionTimer,
    required this.sessionSetUp,
    required this.sessionValue,
    required this.sessionStat,
    required this.sessionNext,
  });

  /// The session numerals' typeface, declared under `fonts:` in pubspec.yaml.
  static const String numeralFamily = 'BarlowCondensed';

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
    TextStyle numeral(double size, double height) => b.copyWith(
          fontFamily: numeralFamily,
          fontSize: size,
          fontWeight: FontWeight.w700,
          height: height,
        );
    return AppTypography(
      largeTitle: b.copyWith(
          fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -0.8, height: 1.1),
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
      sessionTimer: numeral(190, 0.9),
      sessionSetUp: numeral(170, 0.9),
      sessionValue: numeral(116, 0.9),
      sessionStat: numeral(56, 1),
      sessionNext: numeral(44, 1),
    );
  }

  @override
  AppTypography copyWith({
    TextStyle? largeTitle,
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
    TextStyle? sessionTimer,
    TextStyle? sessionSetUp,
    TextStyle? sessionValue,
    TextStyle? sessionStat,
    TextStyle? sessionNext,
  }) =>
      AppTypography(
        largeTitle: largeTitle ?? this.largeTitle,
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
        sessionTimer: sessionTimer ?? this.sessionTimer,
        sessionSetUp: sessionSetUp ?? this.sessionSetUp,
        sessionValue: sessionValue ?? this.sessionValue,
        sessionStat: sessionStat ?? this.sessionStat,
        sessionNext: sessionNext ?? this.sessionNext,
      );

  @override
  AppTypography lerp(AppTypography? other, double t) {
    if (other == null) return this;
    TextStyle mix(TextStyle a, TextStyle b) => TextStyle.lerp(a, b, t)!;
    return AppTypography(
      largeTitle: mix(largeTitle, other.largeTitle),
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
      sessionTimer: mix(sessionTimer, other.sessionTimer),
      sessionSetUp: mix(sessionSetUp, other.sessionSetUp),
      sessionValue: mix(sessionValue, other.sessionValue),
      sessionStat: mix(sessionStat, other.sessionStat),
      sessionNext: mix(sessionNext, other.sessionNext),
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

  /// Vertical gap between two sections of cards on a dashboard (Today),
  /// above each section's caps label.
  static const double section = 32;

  /// Minimum height of a tappable row.
  static const double rowMin = 48;
}

/// Durations and curves of the session's motion (docs/specs/
/// 2026-12-05-session-ready-and-motion.md §4). Every animation takes its
/// timing from here, and is a cut when the system asks for reduced motion:
/// pass durations through [AppMotion.of]. Timers keep `Curves.linear`.
abstract final class AppMotion {
  /// Digit roll, stage view fade, chip check.
  static const Duration quick = Duration(milliseconds: 120);

  /// A flood rising.
  static const Duration rise = Duration(milliseconds: 260);

  /// The reveal after Start, the new-best swell.
  static const Duration settle = Duration(milliseconds: 360);

  /// Entering the session.
  static const Duration enter = Duration(milliseconds: 420);

  /// Leaving it.
  static const Duration exit = Duration(milliseconds: 320);

  /// The Finish count-up.
  static const Duration count = Duration(milliseconds: 700);

  /// Between Ready rows.
  static const Duration stagger = Duration(milliseconds: 60);

  /// Everything that arrives: fast at the start, heavy at the end.
  static const Curve weight = Cubic(0.2, 0, 0, 1);

  /// Everything that leaves.
  static const Curve drain = Curves.easeInCubic;

  /// True when [context] asks for reduced motion
  /// (`MediaQuery.disableAnimationsOf`); false outside a `MediaQuery`.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// [duration], or [Duration.zero] when [context] asks for reduced motion.
  static Duration of(BuildContext context, Duration duration) =>
      reduced(context) ? Duration.zero : duration;
}

/// Blur radii for the two glass surfaces (spec addendum 2026-12-05).
abstract final class AppBlur {
  /// The collapsed large-title header and the tab bar.
  static const double chrome = 24;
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

  /// The session floods (`context.floods.rest`). The same values in every
  /// theme; falls back to [SessionFloods.standard] outside the app theme.
  SessionFloods get floods =>
      Theme.of(this).extension<SessionFloods>() ?? SessionFloods.standard;
}

// ─── Theme builder ────────────────────────────────────────────────────────────

class AppThemeData {
  AppThemeData._();

  static ThemeData dark([
    AccentScheme scheme = AccentScheme.blue,
    BackgroundStyle background = BackgroundStyle.slate,
  ]) => _build(
    AppColors.of(Brightness.dark, scheme, background),
    Brightness.dark,
  );
  static ThemeData light([AccentScheme scheme = AccentScheme.blue]) =>
      _build(AppColors.of(Brightness.light, scheme), Brightness.light);

  /// The active session's theme: always dark, always [AppColors.session],
  /// whatever the app's brightness, colour scheme or background.
  static ThemeData session() => _build(AppColors.session, Brightness.dark);

  /// Every Material role is a token or a step between two, so no widget
  /// picks up a seed tint. Only the few roles the kit never shows directly
  /// (containers, outlines) are mixed here.
  static ColorScheme _scheme(AppColors c, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    return ColorScheme.fromSeed(
      seedColor: c.accent,
      brightness: brightness,
    ).copyWith(
      primary: c.accent,
      onPrimary: c.onSolid,
      primaryContainer: c.wash(c.accent, isDark ? 0.3 : 0.16),
      onPrimaryContainer: c.text,
      secondary: c.accent,
      onSecondary: c.onSolid,
      secondaryContainer: c.surfaceHigh,
      onSecondaryContainer: c.text,
      tertiary: c.textMuted,
      onTertiary: c.onSolid,
      tertiaryContainer: c.surfaceHigh,
      onTertiaryContainer: c.text,
      error: c.danger,
      onError: c.onSolid,
      surface: c.surface,
      onSurface: c.text,
      onSurfaceVariant: c.textMuted,
      surfaceDim: c.background,
      surfaceBright: c.surfaceHigh,
      surfaceContainerLowest: c.background,
      surfaceContainerLow: c.sheet,
      surfaceContainer: c.surface,
      surfaceContainerHigh: Color.lerp(c.surface, c.surfaceHigh, 0.5),
      surfaceContainerHighest: c.surfaceHigh,
      surfaceTint: Colors.transparent,
      outline: c.textFaint,
      outlineVariant: c.surfaceHigh,
      inverseSurface: c.text,
      onInverseSurface: c.background,
      inversePrimary: Color.lerp(c.accent, c.background, 0.5),
    );
  }

  static ThemeData _build(AppColors colors, Brightness brightness) {
    final colorScheme = _scheme(colors, brightness);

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
      extensions: [colors, type, SessionFloods.standard],
      textTheme: baseText.apply(
        bodyColor: colors.text,
        displayColor: colors.text,
      ),
      scaffoldBackgroundColor: colors.background,
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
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
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md,
          vertical: AppSpace.md,
        ),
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
        backgroundColor: colors.sheet,
        modalBackgroundColor: colors.sheet,
        modalBarrierColor: colors.scrim,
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
        backgroundColor: colors.sheet,
        barrierColor: colors.scrim,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        titleTextStyle: type.headline,
        contentTextStyle: type.body.copyWith(color: colors.textMuted),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: colors.sheet,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        headerForegroundColor: colors.text,
        dividerColor: colors.divider,
        dayForegroundColor: WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.disabled)) return colors.textFaint;
          return s.contains(WidgetState.selected) ? colors.onCta : colors.text;
        }),
        dayBackgroundColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? colors.cta : null),
        todayForegroundColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? colors.onCta : colors.accent),
        todayBackgroundColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? colors.cta : null),
        todayBorder: BorderSide.none,
        yearForegroundColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? colors.onCta : colors.text),
        yearBackgroundColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? colors.cta : null),
        cancelButtonStyle: TextButton.styleFrom(
          foregroundColor: colors.textMuted,
        ),
        confirmButtonStyle: TextButton.styleFrom(
          foregroundColor: colors.accent,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.surfaceHigh,
        contentTextStyle: type.body,
        actionTextColor: colors.accent,
        closeIconColor: colors.textMuted,
        elevation: 0,
        insetPadding: const EdgeInsets.fromLTRB(
          AppSpace.gutter,
          0,
          AppSpace.gutter,
          AppSpace.lg,
        ),
        shape: controlShape,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: colors.sheet,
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
        backgroundColor: colors.background,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: type.title,
        iconTheme: IconThemeData(color: colors.text),
      ),
    );
  }
}
