import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../widgets/ui/ui.dart';
import '../session_formatters.dart';

// ─── Pure text-buffer logic ─────────────────────────────────────────────────
//
// Kept free of widget/BuildContext state so the digit/decimal/backspace/clear
// rules can be unit tested directly, independent of the sheet UI.

/// Immutable text buffer for the numeric keypad. Each mutating method returns
/// a new instance; [text] is always the raw (unparsed, un-clamped) string the
/// user has typed so far — it may be empty, or end in a trailing ".".
class NumericKeypadBuffer {
  final String text;
  final bool allowDecimal;

  const NumericKeypadBuffer(this.text, {this.allowDecimal = true});

  /// Max raw character length, guards against runaway/pointless input.
  static const _maxLength = 7;

  NumericKeypadBuffer withDigit(String digit) {
    assert(digit.length == 1 && RegExp(r'^[0-9]$').hasMatch(digit));
    if (text.length >= _maxLength) return this;
    // Replace a lone leading "0" instead of accumulating "01", "02"...
    if (text == '0') {
      return NumericKeypadBuffer(digit, allowDecimal: allowDecimal);
    }
    return NumericKeypadBuffer(text + digit, allowDecimal: allowDecimal);
  }

  NumericKeypadBuffer withDecimalPoint() {
    if (!allowDecimal || text.contains('.')) return this;
    return NumericKeypadBuffer(
      text.isEmpty ? '0.' : '$text.',
      allowDecimal: allowDecimal,
    );
  }

  NumericKeypadBuffer backspace() {
    if (text.isEmpty) return this;
    return NumericKeypadBuffer(
      text.substring(0, text.length - 1),
      allowDecimal: allowDecimal,
    );
  }

  NumericKeypadBuffer clear() =>
      NumericKeypadBuffer('', allowDecimal: allowDecimal);

  /// Parses [text] accepting either "." or "," as the decimal separator.
  /// Returns null when the buffer is empty or not yet a valid number (e.g.
  /// a lone trailing ".").
  double? get numericValue {
    final normalized = text.replaceAll(',', '.');
    if (normalized.isEmpty || normalized == '.') return null;
    return double.tryParse(normalized);
  }
}

/// Result popped by the numeric keypad sheet. [moveNext] is true when the
/// user tapped the "Next ›" action (weight → reps/duration) rather than the
/// final "Done".
class NumericKeypadResult {
  final double value;
  final bool moveNext;
  const NumericKeypadResult({required this.value, this.moveNext = false});
}

/// A single quick-adjust delta chip, e.g. -2.5 / +5 for weight or -15 / +15
/// for duration.
String fmtDelta(double delta) {
  final sign = delta >= 0 ? '+' : '−';
  final magnitude = delta.abs();
  final txt = magnitude == magnitude.roundToDouble()
      ? magnitude.toInt().toString()
      : magnitude
            .toStringAsFixed(2)
            .replaceFirst(RegExp(r'0+$'), '')
            .replaceFirst(RegExp(r'\.$'), '');
  return '$sign$txt';
}

/// Clamps [value] to `[min, max]` (max defaults to +infinity) and, when
/// [allowDecimal] is false, rounds to the nearest whole number first.
double clampNumericValue(
  double value, {
  required double min,
  double? max,
  required bool allowDecimal,
}) {
  var v = allowDecimal ? value : value.roundToDouble();
  v = v.clamp(min, max ?? double.infinity);
  return v;
}

/// Shows the in-app numeric keypad as a kit bottom sheet ([AppSheet]).
/// Returns null if the user dismissed it without confirming (existing value
/// should be left untouched by the caller), matching [RirSheet]'s contract.
Future<NumericKeypadResult?> showNumericKeypadSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  required double initialValue,
  required bool allowDecimal,
  required String unit,
  required List<double> quickAdjusts,
  double min = 0,
  double? max,
  bool showNextButton = false,
}) {
  return showAppSheet<NumericKeypadResult>(
    context,
    builder: (_) => NumericKeypadSheet(
      title: title,
      subtitle: subtitle,
      initialValue: initialValue,
      allowDecimal: allowDecimal,
      unit: unit,
      quickAdjusts: quickAdjusts,
      min: min,
      max: max,
      showNextButton: showNextButton,
    ),
  );
}

/// In-app numeric keypad bottom sheet used to enter weight / reps / duration
/// during an active workout, replacing the system keyboard so the value stays
/// on-screen at all times and common plate/rep/time nudges stay one tap away.
class NumericKeypadSheet extends StatefulWidget {
  final String title;
  final String? subtitle;
  final double initialValue;
  final bool allowDecimal;
  final String unit;
  final List<double> quickAdjusts;
  final double min;
  final double? max;
  final bool showNextButton;

  const NumericKeypadSheet({
    super.key,
    required this.title,
    this.subtitle,
    required this.initialValue,
    required this.allowDecimal,
    required this.unit,
    required this.quickAdjusts,
    this.min = 0,
    this.max,
    this.showNextButton = false,
  });

  @override
  State<NumericKeypadSheet> createState() => _NumericKeypadSheetState();
}

class _NumericKeypadSheetState extends State<NumericKeypadSheet> {
  late NumericKeypadBuffer _buffer;
  bool _replaceOnFirstInput = true;

  @override
  void initState() {
    super.initState();
    _buffer = NumericKeypadBuffer(
      _formatSeed(widget.initialValue),
      allowDecimal: widget.allowDecimal,
    );
  }

  String _formatSeed(double v) =>
      widget.allowDecimal ? fmtW(v) : v.round().toString();

  /// The clamped value that would be committed if the user confirmed now —
  /// falls back to the original value when the buffer is empty/invalid,
  /// mirroring the previous inline-TextField "discard invalid input" rule.
  double get _clampedValue {
    final raw = _buffer.numericValue ?? widget.initialValue;
    return clampNumericValue(
      raw,
      min: widget.min,
      max: widget.max,
      allowDecimal: widget.allowDecimal,
    );
  }

  void _digit(String d) {
    HapticFeedback.selectionClick();
    setState(() {
      final base = _replaceOnFirstInput
          ? NumericKeypadBuffer('', allowDecimal: widget.allowDecimal)
          : _buffer;
      _replaceOnFirstInput = false;
      _buffer = base.withDigit(d);
    });
  }

  void _decimal() {
    if (!widget.allowDecimal) return;
    HapticFeedback.selectionClick();
    setState(() {
      final base = _replaceOnFirstInput
          ? NumericKeypadBuffer('', allowDecimal: widget.allowDecimal)
          : _buffer;
      _replaceOnFirstInput = false;
      _buffer = base.withDecimalPoint();
    });
  }

  void _backspace() {
    HapticFeedback.selectionClick();
    setState(() {
      _replaceOnFirstInput = false;
      _buffer = _buffer.backspace();
    });
  }

  void _clear() {
    HapticFeedback.mediumImpact();
    setState(() {
      _replaceOnFirstInput = false;
      _buffer = _buffer.clear();
    });
  }

  void _quickAdjust(double delta) {
    HapticFeedback.selectionClick();
    final next = clampNumericValue(
      _clampedValue + delta,
      min: widget.min,
      max: widget.max,
      allowDecimal: widget.allowDecimal,
    );
    setState(() {
      _replaceOnFirstInput = false;
      _buffer = NumericKeypadBuffer(
        _formatSeed(next),
        allowDecimal: widget.allowDecimal,
      );
    });
  }

  void _confirm({required bool moveNext}) {
    Navigator.of(
      context,
    ).pop(NumericKeypadResult(value: _clampedValue, moveNext: moveNext));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final displayText = _buffer.text;

    return AppSheet(
      title: widget.title,
      trailing: widget.subtitle == null
          ? null
          : Text(widget.subtitle!, style: t.meta),
      primary: PrimaryButton(
        label: widget.showNextButton ? 'Next ›' : 'Done',
        onPressed: () => _confirm(moveNext: widget.showNextButton),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The value being edited: the largest thing on the sheet. While the
          // seeded value is still "selected" (the first key replaces it), it
          // sits on an accent wash, like selected text.
          SizedBox(
            key: const ValueKey('keypad-display'),
            height: 56,
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.xs,
                    ),
                    decoration: BoxDecoration(
                      color: _replaceOnFirstInput && displayText.isNotEmpty
                          ? c.wash(c.accent, 0.3)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(AppRadius.small),
                    ),
                    child: Text(displayText, style: t.stat),
                  ),
                  if (!_replaceOnFirstInput || displayText.isEmpty)
                    Container(
                      width: 2,
                      height: 30,
                      margin: const EdgeInsets.only(left: 2),
                      color: c.accent,
                    ),
                  const SizedBox(width: AppSpace.sm),
                  Text(widget.unit, style: t.body.copyWith(color: c.textMuted)),
                ],
              ),
            ),
          ),
          if (widget.quickAdjusts.isNotEmpty) ...[
            const SizedBox(height: AppSpace.md),
            Row(
              children: [
                for (var i = 0; i < widget.quickAdjusts.length; i++) ...[
                  if (i > 0) const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: _KeypadKey(
                      label: fmtDelta(widget.quickAdjusts[i]),
                      height: 44,
                      small: true,
                      onTap: () => _quickAdjust(widget.quickAdjusts[i]),
                    ),
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(height: AppSpace.md),
          _KeypadGrid(
            allowDecimal: widget.allowDecimal,
            onDigit: _digit,
            onDecimal: _decimal,
            onBackspace: _backspace,
            onClear: _clear,
          ),
        ],
      ),
    );
  }
}

/// 3x4 key grid: 1-9, then "." / 0 / backspace. When [allowDecimal] is
/// false (reps, duration) the decimal key becomes an empty slot so the grid
/// layout stays stable across field types. Long-press backspace clears.
class _KeypadGrid extends StatelessWidget {
  final bool allowDecimal;
  final ValueChanged<String> onDigit;
  final VoidCallback onDecimal;
  final VoidCallback onBackspace;
  final VoidCallback onClear;

  const _KeypadGrid({
    required this.allowDecimal,
    required this.onDigit,
    required this.onDecimal,
    required this.onBackspace,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    Widget digit(String d) => _KeypadKey(label: d, onTap: () => onDigit(d));

    final rows = <List<Widget>>[
      [digit('1'), digit('2'), digit('3')],
      [digit('4'), digit('5'), digit('6')],
      [digit('7'), digit('8'), digit('9')],
      [
        allowDecimal
            ? _KeypadKey(label: '.', onTap: onDecimal)
            : const SizedBox(height: _KeypadKey.keyHeight),
        digit('0'),
        _KeypadKey(
          label: '',
          icon: Icons.backspace_outlined,
          semanticLabel: 'Delete, hold to clear',
          onTap: onBackspace,
          onLongPress: onClear,
        ),
      ],
    ];

    return Column(
      spacing: AppSpace.sm,
      children: [
        for (final row in rows)
          Row(
            spacing: AppSpace.sm,
            children: [for (final key in row) Expanded(child: key)],
          ),
      ],
    );
  }
}

/// One key: a `surfaceHigh` inset, radius 12, the digit in `statSmall`.
/// [small] is a quick-adjust key ("+2.5") with its label in `body`.
class _KeypadKey extends StatelessWidget {
  static const keyHeight = 56.0;

  final String label;
  final IconData? icon;
  final String? semanticLabel;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final double height;
  final bool small;

  const _KeypadKey({
    required this.label,
    this.icon,
    this.semanticLabel,
    required this.onTap,
    this.onLongPress,
    this.height = keyHeight,
    this.small = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    return Semantics(
      button: true,
      label: semanticLabel,
      child: Material(
        color: c.surfaceHigh,
        borderRadius: BorderRadius.circular(AppRadius.control),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          highlightColor: c.pressedOverlay,
          splashColor: c.pressedOverlay,
          child: SizedBox(
            height: height,
            child: Center(
              child: icon != null
                  ? Icon(icon, size: 22, color: c.textMuted)
                  : Text(
                      label,
                      maxLines: 1,
                      style: small
                          ? t.body.copyWith(fontWeight: FontWeight.w600)
                          : t.statSmall,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
