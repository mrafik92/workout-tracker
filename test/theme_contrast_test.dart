import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/theme/app_theme.dart';

/// WCAG 2.x relative luminance of an opaque colour.
double _luminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

/// WCAG contrast ratio between two opaque colours (1 to 21).
double contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  // Every colour scheme the user can pick, in both brightnesses, on every
  // dark background.
  final themes = {
    for (final scheme in AccentScheme.values) ...{
      '${scheme.name} light': AppColors.of(Brightness.light, scheme),
      for (final bg in BackgroundStyle.values)
        '${scheme.name} dark ${bg.name}': AppColors.of(
          Brightness.dark,
          scheme,
          bg,
        ),
    },
  };

  for (final MapEntry(key: name, value: c) in themes.entries) {
    group('$name palette contrast', () {
      // Text the user must read, and the four hues used as text: WCAG AA
      // (4.5:1) on both a card and the bare screen.
      final readable = {
        'text': c.text,
        'textMuted': c.textMuted,
        'accent': c.accent,
        'success': c.success,
        'danger': c.danger,
        'gold': c.gold,
      };
      final grounds = {
        'surface': c.surface,
        'background': c.background,
        // The right edge of a card on the black background.
        'tinted surface': Color.alphaBlend(c.cardTint, c.surface),
      };

      for (final fg in readable.entries) {
        for (final bg in grounds.entries) {
          test('${fg.key} on ${bg.key} passes 4.5:1', () {
            final ratio = contrast(fg.value, bg.value);
            expect(
              ratio,
              greaterThanOrEqualTo(4.5),
              reason: '${fg.key} on ${bg.key} is ${ratio.toStringAsFixed(2)}',
            );
          });
        }
      }

      test('text and muted text stay readable on insets and sheets', () {
        for (final bg in [c.surfaceHigh, c.sheet]) {
          expect(contrast(c.text, bg), greaterThanOrEqualTo(7));
          expect(contrast(c.textMuted, bg), greaterThanOrEqualTo(4.5));
        }
      });

      test('the primary button label passes 4.5:1 on its fill', () {
        expect(contrast(c.onCta, c.cta), greaterThanOrEqualTo(4.5));
        expect(
          contrast(c.onTabSelected, Color.alphaBlend(c.tabSelected, c.tabBar)),
          greaterThanOrEqualTo(4.5),
        );
      });

      test('placeholders stay visibly fainter than muted text', () {
        expect(
          contrast(c.textFaint, c.surface),
          lessThan(contrast(c.textMuted, c.surface)),
        );
        // Still legible enough to find a placeholder (not information).
        expect(contrast(c.textFaint, c.surface), greaterThanOrEqualTo(2.5));
      });
    });
  }

  group('session palette (Iron and chalk) contrast', () {
    const c = AppColors.session;
    final grounds = {
      'background': c.background,
      'surface': c.surface,
      'surfaceHigh': c.surfaceHigh,
      'sheet': c.sheet,
    };
    // Danger is left out: it is the plate red for fills and icons (below).
    final readable = {
      'text': c.text,
      'textMuted': c.textMuted,
      'accent': c.accent,
      'success': c.success,
      'gold': c.gold,
    };
    for (final fg in readable.entries) {
      for (final bg in grounds.entries) {
        test('${fg.key} on ${bg.key} passes 4.5:1', () {
          final ratio = contrast(fg.value, bg.value);
          expect(
            ratio,
            greaterThanOrEqualTo(4.5),
            reason: '${fg.key} on ${bg.key} is ${ratio.toStringAsFixed(2)}',
          );
        });
      }
    }

    test('danger reads as a fill or an icon (3:1)', () {
      for (final bg in [c.background, c.surface]) {
        expect(contrast(c.danger, bg), greaterThanOrEqualTo(3));
      }
      expect(contrast(c.text, c.danger), greaterThanOrEqualTo(3));
    });

    test('the Done button label and sub-label pass 4.5:1', () {
      expect(contrast(c.onCta, c.cta), greaterThanOrEqualTo(4.5));
      expect(
        contrast(FloodColors.ground.onPrimaryMuted, c.cta),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('placeholders stay fainter than muted text', () {
      expect(
        contrast(c.textFaint, c.surface),
        lessThan(contrast(c.textMuted, c.surface)),
      );
      expect(contrast(c.textFaint, c.surface), greaterThanOrEqualTo(2.5));
    });

    test('the session theme ignores scheme, background and brightness', () {
      final theme = AppThemeData.session();
      expect(theme.brightness, Brightness.dark);
      expect(theme.extension<AppColors>(), same(AppColors.session));
      expect(theme.scaffoldBackgroundColor, const Color(0xFF131210));
    });

    test('Iron shares the session ground', () {
      final iron = AppColors.of(
        Brightness.dark,
        AccentScheme.blue,
        BackgroundStyle.iron,
      );
      expect(iron.background, c.background);
      expect(iron.surface, c.surface);
      expect(iron.surfaceHigh, c.surfaceHigh);
      expect(iron.sheet, c.sheet);
      expect(iron.text, c.text);
      expect(iron.textMuted, c.textMuted);
    });
  });

  group('session floods contrast', () {
    const floods = SessionFloods.standard;
    final all = {
      'ground': floods.ground,
      'rest': floods.rest,
      'best': floods.best,
      'setUp': floods.setUp,
      'hold': floods.hold,
    };
    for (final MapEntry(key: name, value: f) in all.entries) {
      // Every text-on-flood pair a stage view paints.
      final pairs = {
        'text on flood': (f.text, f.flood),
        'muted on flood': (f.muted, f.flood),
        'onPrimary on primary': (f.onPrimary, f.primary),
        'onPrimaryMuted on primary': (f.onPrimaryMuted, f.primary),
      };
      for (final MapEntry(key: pair, value: (fg, bg)) in pairs.entries) {
        test('$name: $pair passes 4.5:1', () {
          final ratio = contrast(fg, bg);
          expect(
            ratio,
            greaterThanOrEqualTo(4.5),
            reason: '$name $pair is ${ratio.toStringAsFixed(2)}',
          );
        });
      }

      test('$name: the primary button stands off the flood (3:1)', () {
        expect(contrast(f.primary, f.flood), greaterThanOrEqualTo(3));
      });

      // Bold control labels on an inset (−15, +15, the RIR row). The spec's
      // white-16% inset on blue and green lands between 3:1 and 4.5:1.
      test('$name: text on the inset passes 3:1', () {
        final inset = Color.alphaBlend(f.inset, f.flood);
        expect(contrast(f.text, inset), greaterThanOrEqualTo(3));
      });
    }

    test('every theme registers the same floods', () {
      for (final theme in [
        AppThemeData.session(),
        AppThemeData.light(),
        for (final bg in BackgroundStyle.values)
          AppThemeData.dark(AccentScheme.amber, bg),
      ]) {
        expect(theme.extension<SessionFloods>(), same(floods));
      }
    });
  });

  test('wash() keeps meaning colours a tint, not a fill', () {
    for (final c in themes.values) {
      for (final hue in [c.accent, c.success, c.danger, c.gold]) {
        // A wash sits close to the card, far from the hue itself.
        expect(contrast(c.wash(hue), c.surface), lessThan(1.6));
        expect(contrast(hue, c.wash(hue)), greaterThan(3));
      }
    }
  });
}
