import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// A number that counts up from zero to [value] once, when it is first
/// shown (motion spec §5 "Finish"), over [AppMotion.count] with
/// [AppMotion.weight].
///
/// [format] turns the running number into text, so one widget shows
/// "52:40", "15" or "4.9 t"; it is called with values from 0 to [value]
/// and always ends on exactly `format(value)`. A later change of [value]
/// shows the new value at once: the count runs once. Under reduced motion
/// it shows the end value from the first frame. Screen readers hear the
/// end value only. Holds no `GlobalKey`, so it can sit inside a
/// `StateFlood`; both copies there start on the same frame.
class CountUp extends StatefulWidget {
  const CountUp({
    super.key,
    required this.value,
    required this.format,
    this.style,
    this.textAlign,
    this.semanticsLabel,
  });

  /// The end value.
  final num value;

  /// Formats a value between 0 and [value].
  final String Function(num value) format;

  final TextStyle? style;
  final TextAlign? textAlign;

  /// What screen readers hear; defaults to `format(value)`.
  final String? semanticsLabel;

  @override
  State<CountUp> createState() => _CountUpState();
}

class _CountUpState extends State<CountUp> with SingleTickerProviderStateMixin {
  late final AnimationController _count = AnimationController(vsync: this);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final duration = AppMotion.of(context, AppMotion.count);
    if (duration == Duration.zero) {
      _count.value = 1;
    } else {
      _count
        ..duration = duration
        ..forward();
    }
  }

  @override
  void didUpdateWidget(CountUp old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _count.value = 1;
  }

  @override
  void dispose() {
    _count.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final end = widget.format(widget.value);
    return Semantics(
      label: widget.semanticsLabel ?? end,
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _count,
        builder: (context, _) {
          final done = _count.value >= 1;
          final text = done
              ? end
              : widget.format(
                  widget.value * AppMotion.weight.transform(_count.value),
                );
          return Text(
            text,
            style: widget.style,
            textAlign: widget.textAlign,
            maxLines: 1,
            softWrap: false,
          );
        },
      ),
    );
  }
}
