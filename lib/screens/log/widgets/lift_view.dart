import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/ui/numeral_stepper.dart';
import '../../../widgets/ui/state_flood.dart';
import 'session_top_bar.dart';

/// What the Lift view asks for, by the exercise's tracking mode.
enum LiftMode {
  /// Weight and reps, side by side.
  weighted,

  /// Reps alone, one big numeral.
  bodyweight,

  /// The target time alone; the Done button starts the hold.
  timed,
}

/// The value a stepper or keypad callback refers to.
enum LiftField { weight, reps, time }

/// The state of one set, as its chip shows it.
enum LiftSetState {
  /// Logged: shows its values and a tick; tapping it edits it.
  done,

  /// The set the Done button logs: "Now".
  current,

  /// Still to come: its target in muted text.
  toDo,

  /// Skipped in the plan.
  skipped,
}

/// One chip under the values: "Set 1 / 82.5 × 8".
@immutable
class LiftSetChip {
  const LiftSetChip({
    required this.label,
    required this.state,
    this.value,
    this.semanticsLabel,
  });

  /// "Set 1", "Round 2".
  final String label;

  final LiftSetState state;

  /// The values ("82.5 × 8", "0:45"). Ignored for [LiftSetState.current]
  /// ("Now") and [LiftSetState.skipped] ("Skipped").
  final String? value;

  /// Read-out ("Edit set 1, 82.5 kilograms for 8 reps"); defaults to the
  /// visible text.
  final String? semanticsLabel;
}

/// The Lift stage (session spec §4 "Lift" and "Circuit"): the figure, the
/// exercise, the values as numerals with steppers, one line of history, one
/// line of advice, a chip per set and the Done button.
///
/// - [LiftMode.weighted] shows [weight] and [reps]; [LiftMode.bodyweight]
///   shows [reps]; [LiftMode.timed] shows [time] (the target).
/// - The host formats every string and does the arithmetic: [onStep] gets
///   the field and +1 or -1; [onTapValue] opens the keypad for a field.
/// - [onChipTap] fires for [LiftSetState.done] chips only (edit a logged
///   set), with the chip's index.
/// - Pass a [CircuitStrip] as [circuitStrip] in a circuit round.
///
/// It applies no outer padding and paints no background; the host places
/// it under the [SessionTopBar] inside the stage margins and gives it a
/// bounded height. On a short screen it tightens its gaps, shrinks the
/// figure, the numerals and the Done button, and as a last resort scrolls
/// everything above the Done button, which stays pinned at the bottom.
/// Colours come from [SessionInk.of]; it holds no `GlobalKey`.
class LiftView extends StatelessWidget {
  const LiftView({
    super.key,
    this.figure,
    required this.title,
    required this.subtitle,
    required this.mode,
    this.weight,
    this.reps,
    this.time,
    this.weightUnit = 'kg',
    this.timeLabel = 'target',
    this.minimumFields = const {},
    this.historyLine,
    this.adviceLine,
    this.sets = const [],
    this.circuitStrip,
    this.doneLabel = 'Done',
    required this.doneSubLabel,
    required this.onStep,
    required this.onTapValue,
    required this.onChipTap,
    required this.onDone,
  }) : assert(mode != LiftMode.weighted || (weight != null && reps != null)),
       assert(mode != LiftMode.bodyweight || reps != null),
       assert(mode != LiftMode.timed || time != null);

  /// The motion figure, drawn inside a rounded tile; none when null.
  final Widget? figure;

  /// Exercise name.
  final String title;

  /// "Set 3 of 3 · target RIR 2".
  final String subtitle;

  final LiftMode mode;

  /// Formatted values ("82.5", "8", "0:45").
  final String? weight;
  final String? reps;
  final String? time;

  /// The label under the weight ("kg").
  final String weightUnit;

  /// The label under the time.
  final String timeLabel;

  /// Fields already at their minimum: their minus is disabled.
  final Set<LiftField> minimumFields;

  /// "Last time 80 kg × 8 · RIR 2", muted.
  final String? historyLine;

  /// The suggestion's message, in the accent colour.
  final String? adviceLine;

  /// One chip per set, in order; no row when empty.
  final List<LiftSetChip> sets;

  /// The circuit chain, above the figure.
  final Widget? circuitStrip;

  /// "Done", or "Start" for a timed set.
  final String doneLabel;

  /// The exact values under the word ("Log 82.5 kg × 8").
  final String doneSubLabel;

  /// A step on a field's minus (-1) or plus (+1), or a drag on its numeral.
  final void Function(LiftField field, int delta)? onStep;

  /// A tap on a numeral: open the keypad for it.
  final ValueChanged<LiftField>? onTapValue;

  /// A tap on a logged set's chip, with its index in [sets].
  final ValueChanged<int>? onChipTap;

  final VoidCallback? onDone;

  /// The figure tile at full size and on a short screen.
  static const double figureSize = 96;
  static const double compactFigureSize = 64;

  /// The Done button's height at full size and on a short screen.
  static const double doneHeight = 116;
  static const double compactDoneHeight = 88;

  /// The Done button's corner radius.
  static const double doneRadius = 28;

  /// A set chip's height.
  static const double chipHeight = 56;

  /// Below this height the view uses its compact sizes.
  static const double compactBelow = 600;

  /// The numerals' size on a short screen, against `sessionValue`.
  static const double compactNumeralScale = 0.6;

  // Text sizes the app scale does not carry (design: lift.html).
  static const double _titleSize = 24;

  /// The Done word's size (the Ready view's Start and Resume share it).
  static const double doneLabelSize = 30;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < compactBelow;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(child: _body(context, compact)),
            ),
            SizedBox(height: compact ? AppSpace.md : AppSpace.lg),
            _DoneButton(
              label: doneLabel,
              subLabel: doneSubLabel,
              height: compact ? compactDoneHeight : doneHeight,
              labelSize: doneLabelSize,
              onPressed: onDone,
            ),
          ],
        );
      },
    );
  }

  Widget _body(BuildContext context, bool compact) {
    final ink = SessionInk.of(context);
    final type = context.type;
    final strip = circuitStrip;
    final figure = this.figure;
    final figureSide = compact ? compactFigureSize : figureSize;

    final header = Row(
      children: [
        if (figure != null) ...[
          Container(
            width: figureSide,
            height: figureSide,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: ink.raised(context),
              borderRadius: BorderRadius.circular(AppRadius.card),
            ),
            child: figure,
          ),
          const SizedBox(width: AppSpace.lg),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: type.display.copyWith(
                    fontSize: _titleSize,
                    color: ink.text,
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.xs),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: type.body.copyWith(color: ink.muted),
              ),
            ],
          ),
        ),
      ],
    );

    final lines = [
      if (historyLine != null)
        Text(historyLine!, style: type.body.copyWith(color: ink.muted)),
      if (adviceLine != null)
        Text(
          adviceLine!,
          style: type.body.copyWith(
            fontWeight: FontWeight.w600,
            color: ink.accent(context),
          ),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (strip != null) ...[strip, const SizedBox(height: AppSpace.lg)],
        header,
        SizedBox(height: compact ? AppSpace.lg : AppSpace.xl + AppSpace.xs),
        _values(context, compact),
        if (lines.isNotEmpty) ...[
          SizedBox(height: compact ? AppSpace.lg : AppSpace.xl),
          for (var i = 0; i < lines.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpace.xs),
            lines[i],
          ],
        ],
        if (sets.isNotEmpty) ...[
          SizedBox(height: compact ? AppSpace.md : AppSpace.lg + AppSpace.xs),
          _SetChips(sets: sets, onChipTap: onChipTap),
        ],
      ],
    );
  }

  Widget _values(BuildContext context, bool compact) {
    final type = context.type;
    TextStyle scaled(TextStyle style, double factor) =>
        style.copyWith(fontSize: style.fontSize! * factor);

    NumeralStepper stepper(
      LiftField field, {
      required String value,
      required String label,
      required String valueSemantics,
      required String less,
      required String more,
      TextStyle? style,
    }) {
      final step = onStep;
      final tap = onTapValue;
      return NumeralStepper(
        value: value,
        label: label,
        style: style,
        valueSemantics: valueSemantics,
        decrementSemantics: less,
        incrementSemantics: more,
        onDecrement: step == null || minimumFields.contains(field)
            ? null
            : () => step(field, -1),
        onIncrement: step == null ? null : () => step(field, 1),
        onTapValue: tap == null ? null : () => tap(field),
      );
    }

    // One numeral gets the rest countdown's size where there is room (one
    // row of chips at most); a short screen shrinks every numeral.
    final pair = compact
        ? scaled(type.sessionValue, compactNumeralScale)
        : null;
    final single = compact
        ? scaled(type.sessionValue, compactNumeralScale)
        : sets.length > _SetChips.perRow
        ? type.sessionValue
        : type.sessionTimer;

    return switch (mode) {
      LiftMode.weighted => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: stepper(
              LiftField.weight,
              value: weight!,
              label: weightUnit,
              valueSemantics: 'Weight $weight $weightUnit, tap to type',
              less: 'Less weight',
              more: 'More weight',
              style: pair,
            ),
          ),
          const SizedBox(width: AppSpace.md),
          Expanded(
            flex: 2,
            child: stepper(
              LiftField.reps,
              value: reps!,
              label: 'reps',
              valueSemantics: '$reps reps, tap to type',
              less: 'Fewer reps',
              more: 'More reps',
              style: pair,
            ),
          ),
        ],
      ),
      LiftMode.bodyweight => stepper(
        LiftField.reps,
        value: reps!,
        label: 'reps',
        valueSemantics: '$reps reps, tap to type',
        less: 'Fewer reps',
        more: 'More reps',
        style: single,
      ),
      LiftMode.timed => stepper(
        LiftField.time,
        value: time!,
        label: timeLabel,
        valueSemantics: 'Target time $time, tap to type',
        less: 'Less time',
        more: 'More time',
        style: single,
      ),
    };
  }
}

/// The set chips, three to a row.
class _SetChips extends StatelessWidget {
  const _SetChips({required this.sets, required this.onChipTap});

  final List<LiftSetChip> sets;
  final ValueChanged<int>? onChipTap;

  static const int perRow = 3;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var start = 0; start < sets.length; start += perRow) {
      if (start > 0) rows.add(const SizedBox(height: AppSpace.sm));
      rows.add(
        Row(
          children: [
            for (var i = start; i < start + perRow; i++) ...[
              if (i > start) const SizedBox(width: AppSpace.sm),
              Expanded(
                child: i < sets.length
                    ? _SetChip(
                        chip: sets[i],
                        onTap:
                            sets[i].state == LiftSetState.done &&
                                onChipTap != null
                            ? () => onChipTap!(i)
                            : null,
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

class _SetChip extends StatelessWidget {
  const _SetChip({required this.chip, required this.onTap});

  final LiftSetChip chip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    final type = context.type;
    final state = chip.state;
    final current = state == LiftSetState.current;
    final done = state == LiftSetState.done;

    final value = switch (state) {
      LiftSetState.current => 'Now',
      LiftSetState.skipped => 'Skipped',
      _ => chip.value ?? '',
    };
    final strong = current || done;

    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  chip.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type.eyebrow.copyWith(
                    letterSpacing: 0,
                    color: ink.muted,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type.body.copyWith(
                    fontWeight: current ? FontWeight.w700 : FontWeight.w600,
                    color: strong ? ink.text : ink.muted,
                  ),
                ),
              ],
            ),
          ),
          if (done)
            Icon(Icons.check_rounded, size: 18, color: ink.success(context)),
        ],
      ),
    );

    return Semantics(
      button: onTap != null,
      label: chip.semanticsLabel ?? '${chip.label}, $value',
      excludeSemantics: true,
      child: SizedBox(
        height: LiftView.chipHeight,
        child: Material(
          color: current ? ink.raised(context) : ink.inset,
          borderRadius: BorderRadius.circular(AppRadius.control),
          clipBehavior: Clip.antiAlias,
          child: onTap == null
              ? content
              : InkWell(
                  onTap: onTap,
                  overlayColor: WidgetStatePropertyAll(ink.pressedOverlay),
                  child: content,
                ),
        ),
      ),
    );
  }
}

/// The 116 px Done button: the word, and the exact values under it.
class _DoneButton extends StatelessWidget {
  const _DoneButton({
    required this.label,
    required this.subLabel,
    required this.height,
    required this.labelSize,
    required this.onPressed,
  });

  final String label;
  final String subLabel;
  final double height;
  final double labelSize;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final ink = SessionInk.of(context);
    final type = context.type;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: '$label, $subLabel',
      excludeSemantics: true,
      child: SizedBox(
        height: height,
        child: Material(
          color: ink.primary,
          borderRadius: BorderRadius.circular(LiftView.doneRadius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    style: type.display.copyWith(
                      fontSize: labelSize,
                      color: ink.onPrimary,
                    ),
                  ),
                  Text(
                    subLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: type.body.copyWith(
                      fontWeight: FontWeight.w600,
                      color: ink.onPrimaryMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
