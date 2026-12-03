import 'dart:ui';
import 'package:flutter/material.dart';

/// A frosted-glass card container.
///
/// Uses ClipRRect (not ClipPath) so BackdropFilter sits inside a Positioned.fill
/// inside the Stack — this avoids the !semantics.parentDataDirty assertion that
/// fires when BackdropFilter children use SizedBox.expand() inside ClipPath
/// inside a SliverList.
class LiquidGlassContainer extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final Color tintColor;
  final double blurSigma;
  final bool enableBlur;
  final EdgeInsets padding;

  const LiquidGlassContainer({
    super.key,
    required this.child,
    this.borderRadius = 28.0,
    this.tintColor = const Color(0x26000000),
    this.blurSigma = 18.0,
    this.enableBlur = true,
    this.padding = const EdgeInsets.all(16),
  });

  static bool _isNeutral(Color c) =>
      (c.r - c.g).abs() < 0.02 && (c.g - c.b).abs() < 0.02;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    // Dark cards are flat, opaque grey layers: no blur, no sheen, and the
    // background glow never shows through. A card inside a card steps up one
    // grey level. Coloured tints are laid over that grey.
    final depth = _GlassDepth.of(context);
    final base = depth == 0
        ? theme.colorScheme.surface
        : theme.colorScheme.surfaceContainerHighest;
    final tint = !isDark
        ? tintColor
        : _isNeutral(tintColor)
            ? base
            : Color.alphaBlend(tintColor, base);
    final content = _GlassDepth(
      depth: depth + 1,
      child: Padding(padding: padding, child: child),
    );
    // Shadow drawn outside the clip so it bleeds past the card edges
    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(borderRadius),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1A000000), // pure black 10%
              blurRadius: 12,
              spreadRadius: -2,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(borderRadius),
          child: Stack(
            children: [
              // ── 1. Blur — Positioned.fill avoids SizedBox.expand() sizing
              //    issues inside SliverList that trigger the parentDataDirty assert
              if (enableBlur && !isDark)
                Positioned.fill(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(
                        sigmaX: blurSigma, sigmaY: blurSigma),
                    child: const SizedBox.shrink(),
                  ),
                ),

              // ── 2. Tint overlay
              Positioned.fill(child: ColoredBox(color: tint)),

              // ── 3. Rim-light + content (sizes the Stack)
              if (isDark)
                content
              else
                _RimLight(borderRadius: borderRadius, child: content),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Nesting depth, so a card inside a card can step up a grey level ─────────

class _GlassDepth extends InheritedWidget {
  final int depth;
  const _GlassDepth({required this.depth, required super.child});

  static int of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_GlassDepth>()?.depth ?? 0;

  @override
  bool updateShouldNotify(_GlassDepth old) => old.depth != depth;
}

// ─── Rim-light: gradient border via 0.8px nested padding ──────────────────────

class _RimLight extends StatelessWidget {
  final double borderRadius;
  final Widget child;

  const _RimLight({required this.borderRadius, required this.child});

  @override
  Widget build(BuildContext context) {
    final rimColor =
        Theme.of(context).colorScheme.secondary.withValues(alpha: 0.12);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            rimColor,
            Colors.white.withValues(alpha: 0.03),
          ],
        ),
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(0.8),
        child: child,
      ),
    );
  }
}
