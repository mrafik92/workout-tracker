import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Which way a [RollingNumeral]'s changed digits travel.
enum RollDirection {
  /// The value grew: the new digit rises in from below, the old one leaves
  /// at the top.
  up,

  /// The value shrank: the new digit drops in from above.
  down,
}

/// A numeral whose changed digits roll when it changes (motion spec §5 "A
/// value changes").
///
/// Only the characters that differ roll, vertically, over
/// [AppMotion.quick] with [AppMotion.weight]; the others stay still. The
/// strings are lined up on the decimal point (or their right end), so
/// "9" → "10" rolls the units digit and brings in the "1", and "85" →
/// "82.5" keeps its "8". The direction is [direction] when given, else
/// up when [value] (or the number read from [text]) grew and down when it
/// shrank.
///
/// The numeral keeps the size of the new text from the first frame of a
/// roll (tabular figures, so digits do not change width) and is one plain
/// [Text] whenever it is at rest. Under reduced motion it is a cut.
/// It holds no `GlobalKey`, so it can sit inside a `StateFlood`.
class RollingNumeral extends StatefulWidget {
  const RollingNumeral(
    this.text, {
    super.key,
    this.style,
    this.value,
    this.direction,
  });

  /// The formatted numeral ("82.5", "8", "0:45").
  final String text;

  final TextStyle? style;

  /// The number [text] shows, to tell an increase from a decrease. When
  /// null it is read from [text] ("1:05" counts as 65).
  final num? value;

  /// Forces the direction of the next roll.
  final RollDirection? direction;

  /// The number in [text]: "m:ss" as seconds, otherwise the digits and the
  /// decimal point. Null when there is none.
  static double? parse(String text) {
    if (text.contains(':')) {
      var total = 0.0;
      for (final part in text.split(':')) {
        final n = double.tryParse(part.replaceAll(RegExp(r'[^0-9.]'), ''));
        if (n == null) return null;
        total = total * 60 + n;
      }
      return text.trimLeft().startsWith('-') ? -total : total;
    }
    return double.tryParse(text.replaceAll(RegExp(r'[^0-9.\-]'), ''));
  }

  @override
  State<RollingNumeral> createState() => _RollingNumeralState();
}

class _RollingNumeralState extends State<RollingNumeral>
    with SingleTickerProviderStateMixin {
  late final AnimationController _roll = AnimationController(
    vsync: this,
    duration: AppMotion.quick,
  );

  /// The text the running roll started from.
  String _from = '';
  RollDirection _direction = RollDirection.up;

  num? _numberOf(RollingNumeral w) => w.value ?? RollingNumeral.parse(w.text);

  @override
  void didUpdateWidget(RollingNumeral old) {
    super.didUpdateWidget(old);
    if (old.text == widget.text) return;
    final duration = AppMotion.of(context, AppMotion.quick);
    if (duration == Duration.zero) {
      _roll.value = 1;
      return;
    }
    _direction = widget.direction ?? _directionBetween(old, widget);
    // A roll in flight is cut: the next one starts from what it was heading
    // to.
    _from = old.text;
    _roll
      ..duration = duration
      ..forward(from: 0);
  }

  RollDirection _directionBetween(RollingNumeral a, RollingNumeral b) {
    final from = _numberOf(a);
    final to = _numberOf(b);
    if (from != null && to != null && to < from) return RollDirection.down;
    return RollDirection.up;
  }

  @override
  void dispose() {
    _roll.dispose();
    super.dispose();
  }

  TextStyle _style(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(widget.style);
    final features = base.fontFeatures ?? const <FontFeature>[];
    if (features.any((f) => f.feature == 'tnum')) return base;
    return base.copyWith(
      fontFeatures: [...features, const FontFeature.tabularFigures()],
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = _style(context);
    return AnimatedBuilder(
      animation: _roll,
      builder: (context, _) {
        if (!_roll.isAnimating) {
          return Text(widget.text, style: style, maxLines: 1, softWrap: false);
        }
        return _rolling(style);
      },
    );
  }

  /// During a roll: the new text, invisible, sets the size; the digits are
  /// drawn over it, the changed ones sliding.
  Widget _rolling(TextStyle style) {
    final to = widget.text;
    final from = _from;
    final t = AppMotion.weight.transform(_roll.value);
    final sign = _direction == RollDirection.up ? 1.0 : -1.0;
    // Line the strings up on the decimal point (on the right end when there
    // is none), so "85" → "82.5" keeps its "8".
    int whole(String text) {
      final dot = text.indexOf('.');
      return dot < 0 ? text.length : dot;
    }

    final offset = whole(to) - whole(from);

    final slots = <Widget>[];
    for (var i = 0; i < to.length; i++) {
      final j = i - offset;
      final newChar = to[i];
      final oldChar = j >= 0 && j < from.length ? from[j] : '';
      if (oldChar == newChar) {
        slots.add(Text(newChar, style: style, maxLines: 1, softWrap: false));
        continue;
      }
      slots.add(
        ClipRect(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              FractionalTranslation(
                translation: Offset(0, sign * (1 - t)),
                child: Text(newChar, style: style, maxLines: 1),
              ),
              if (oldChar.isNotEmpty)
                Positioned.fill(
                  child: FractionalTranslation(
                    translation: Offset(0, -sign * t),
                    child: OverflowBox(
                      maxWidth: double.infinity,
                      child: Text(oldChar, style: style, maxLines: 1),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Opacity(
          opacity: 0,
          alwaysIncludeSemantics: true,
          child: Text(to, style: style, maxLines: 1, softWrap: false),
        ),
        Positioned.fill(
          child: ExcludeSemantics(
            child: OverflowBox(
              maxWidth: double.infinity,
              child: Row(mainAxisSize: MainAxisSize.min, children: slots),
            ),
          ),
        ),
      ],
    );
  }
}
