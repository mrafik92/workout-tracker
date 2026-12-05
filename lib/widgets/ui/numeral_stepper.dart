import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_theme.dart';
import 'rolling_numeral.dart';
import 'state_flood.dart';

/// A big session numeral with a minus, a label and a plus under it (the
/// weight and reps on Lift, session spec §4 and §5 "Steppers").
///
/// - Minus and plus are 48 px round targets on the ink's inset.
/// - A vertical drag on the numeral steps too: up is [onIncrement], down is
///   [onDecrement], one step per [dragStep] pixels.
/// - A tap on the numeral calls [onTapValue] (the screen opens the keypad).
/// - The numeral is a [RollingNumeral]: when [value] changes, only the
///   changed digits roll, up for an increase and down for a decrease.
/// - The numeral shrinks to fit its width and never overflows, so it needs a
///   bounded width (put it in an `Expanded` inside a `Row`).
///
/// The caller formats [value] and does the arithmetic; a null callback
/// disables that control (e.g. minus at zero). Colours come from
/// [SessionInk.of], so it works on the ground and inside a [StateFlood].
class NumeralStepper extends StatefulWidget {
  const NumeralStepper({
    super.key,
    required this.value,
    required this.label,
    required this.onDecrement,
    required this.onIncrement,
    this.onTapValue,
    this.valueSemantics,
    this.decrementSemantics,
    this.incrementSemantics,
    this.style,
    this.dragStep = 24,
  });

  /// The formatted numeral ("82.5", "8", "0:45").
  final String value;

  /// The unit between the buttons ("kg", "reps").
  final String label;

  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;

  /// Tap on the numeral, to type another value.
  final VoidCallback? onTapValue;

  /// Read-out for the numeral ("Weight 82.5 kilograms, tap to type");
  /// defaults to "[value] [label]".
  final String? valueSemantics;

  /// Labels for the buttons; default "Less [label]" and "More [label]".
  final String? decrementSemantics;
  final String? incrementSemantics;

  /// The numeral style; defaults to `context.type.sessionValue`.
  final TextStyle? style;

  /// Pixels of vertical drag per step.
  final double dragStep;

  @override
  State<NumeralStepper> createState() => _NumeralStepperState();
}

class _NumeralStepperState extends State<NumeralStepper> {
  double _drag = 0;

  void _onDragUpdate(DragUpdateDetails d) {
    _drag += d.primaryDelta ?? 0;
    while (_drag <= -widget.dragStep) {
      _drag += widget.dragStep;
      _step(widget.onIncrement);
    }
    while (_drag >= widget.dragStep) {
      _drag -= widget.dragStep;
      _step(widget.onDecrement);
    }
  }

  void _step(VoidCallback? callback) {
    if (callback == null) return;
    HapticFeedback.selectionClick();
    callback();
  }

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    final type = context.type;
    final style = (widget.style ?? type.sessionValue).copyWith(color: ink.text);
    final canDrag = widget.onIncrement != null || widget.onDecrement != null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: widget.onTapValue != null,
          label: widget.valueSemantics ?? '${widget.value} ${widget.label}',
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTapValue,
            onVerticalDragStart: canDrag ? (_) => _drag = 0 : null,
            onVerticalDragUpdate: canDrag ? _onDragUpdate : null,
            child: SizedBox(
              width: double.infinity,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: RollingNumeral(widget.value, style: style),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        Row(
          children: [
            _StepButton(
              icon: Icons.remove_rounded,
              semanticsLabel:
                  widget.decrementSemantics ?? 'Less ${widget.label}',
              onPressed: widget.onDecrement == null
                  ? null
                  : () => _step(widget.onDecrement),
            ),
            Expanded(
              child: Text(
                widget.label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: type.body.copyWith(
                  fontWeight: FontWeight.w600,
                  color: ink.muted,
                ),
              ),
            ),
            _StepButton(
              icon: Icons.add_rounded,
              semanticsLabel:
                  widget.incrementSemantics ?? 'More ${widget.label}',
              onPressed: widget.onIncrement == null
                  ? null
                  : () => _step(widget.onIncrement),
            ),
          ],
        ),
      ],
    );
  }
}

/// A 48 px round minus or plus on the ink's inset.
class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.semanticsLabel,
    required this.onPressed,
  });

  static const double size = 48;

  final IconData icon;
  final String semanticsLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticsLabel,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: Material(
          color: ink.inset,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            overlayColor: WidgetStatePropertyAll(ink.pressedOverlay),
            child: Icon(icon, size: 20, color: enabled ? ink.text : ink.muted),
          ),
        ),
      ),
    );
  }
}
