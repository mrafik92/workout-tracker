import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../utils/rir_conversion.dart';
import '../../../widgets/ui/ui.dart';

/// Which context the sheet is being shown in — controls title/subtitle
/// copy only; the picker itself is identical.
enum RirSheetMode { logged, target }

/// Result popped by [RirSheet].
///
/// `null` (the sheet itself, not this class) means the user dismissed the
/// sheet without making a choice — callers should leave any existing value
/// untouched. A non-null [RirPick] with [rir] == null means the user
/// explicitly tapped "None", clearing/opting out of recording effort.
class RirPick {
  final double? rir;
  const RirPick(this.rir);
}

/// Opens [RirSheet] as a kit bottom sheet.
Future<RirPick?> showRirSheet(
  BuildContext context, {
  RirSheetMode mode = RirSheetMode.logged,
  String? exerciseName,
  int? setNumber,
  double? initialRir,
}) {
  return showAppSheet<RirPick>(
    context,
    builder: (_) => RirSheet(
      mode: mode,
      exerciseName: exerciseName,
      setNumber: setNumber,
      initialRir: initialRir,
    ),
  );
}

/// Bottom sheet for picking an RIR (Reps In Reserve) value, shown after
/// every logged set. Twelve large options in a 3 × 4 grid, hardest first;
/// one tap picks and closes. "Skip" (or swiping down) leaves the set
/// without an effort value.
///
/// Replaces the old RPE sheet: RIR = 10 − RPE, and the scale is inverted —
/// lower RIR means harder (0 = failure) rather than higher = harder.
class RirSheet extends StatefulWidget {
  final RirSheetMode mode;
  final String? exerciseName;
  final int? setNumber;
  final double? initialRir;

  const RirSheet({
    super.key,
    this.mode = RirSheetMode.logged,
    this.exerciseName,
    this.setNumber,
    this.initialRir,
  });

  @override
  State<RirSheet> createState() => _RirSheetState();
}

class _RirSheetState extends State<RirSheet> {
  static const _hintPrefKey = 'rir_transition_hint_dismissed';

  double? _selected;

  /// Whether [_selected] is a real choice. "None" is a value too (null), so
  /// nothing is highlighted until the user taps or an initial value exists.
  bool _hasPick = false;
  bool _showHint = false;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialRir;
    _hasPick = widget.initialRir != null;
    _maybeShowTransitionHint();
  }

  Future<void> _maybeShowTransitionHint() async {
    final prefs = await SharedPreferences.getInstance();
    final dismissed = prefs.getBool(_hintPrefKey) ?? false;
    if (!dismissed && mounted) setState(() => _showHint = true);
  }

  Future<void> _dismissHint() async {
    setState(() => _showHint = false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_hintPrefKey, true);
  }

  void _select(double? rir) {
    setState(() {
      _selected = rir;
      _hasPick = true;
    });
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) Navigator.of(context).pop(RirPick(rir));
    });
  }

  @override
  Widget build(BuildContext context) {
    final isTarget = widget.mode == RirSheetMode.target;
    final subtitle = isTarget
        ? 'Most working sets use 1–3 · lower is harder'
        : [
            if (widget.setNumber != null) 'Set ${widget.setNumber}',
            ?widget.exerciseName,
            'lower is harder',
          ].join(' · ');

    return AppSheet(
      title: isTarget ? 'Target RIR' : 'How many reps were left?',
      subtitle: subtitle,
      trailing: isTarget
          ? null
          : TextAction(
              label: 'Skip',
              onPressed: () => Navigator.of(context).pop(),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_showHint) ...[
            _TransitionHint(onDismiss: _dismissHint),
            const SizedBox(height: AppSpace.md),
          ],
          RirGrid(
            selected: _hasPick ? _selected : null,
            hasSelection: _hasPick,
            onSelected: _select,
          ),
        ],
      ),
    );
  }
}

/// The RIR options as a 3-column grid of large tiles, hardest (0) first and
/// "None" last. Each tile shows the value, a small effort dot and its
/// microcopy. The selected tile is a `cta` fill, like a [Choice].
class RirGrid extends StatelessWidget {
  final double? selected;

  /// Whether [selected] (which may be null for "None") is a real choice.
  final bool hasSelection;
  final ValueChanged<double?> onSelected;

  const RirGrid({
    super.key,
    required this.selected,
    required this.hasSelection,
    required this.onSelected,
  });

  /// Hardest → easiest, then "None" (not recorded) in the last slot.
  static final List<double?> _order = [
    ...rirPickerValues.whereType<double>(),
    null,
  ];

  @override
  Widget build(BuildContext context) {
    final rows = <List<double?>>[
      for (var i = 0; i < _order.length; i += 3)
        _order.sublist(i, (i + 3).clamp(0, _order.length)),
    ];
    return Column(
      spacing: AppSpace.sm,
      children: [
        for (final row in rows)
          Row(
            spacing: AppSpace.sm,
            children: [
              for (final value in row)
                Expanded(
                  child: _RirTile(
                    value: value,
                    isSelected: hasSelection && value == selected,
                    onTap: () => onSelected(value),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _RirTile extends StatelessWidget {
  final double? value; // null = "None"
  final bool isSelected;
  final VoidCallback onTap;

  const _RirTile({
    required this.value,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final v = value;
    final label = v == null ? 'None' : fmtRir(v);
    final micro = v == null ? 'not recorded' : (rirMicrocopy[v] ?? '');
    final semanticsLabel = v == null
        ? 'Clear RIR, effort not recorded'
        : rirSemanticsLabel(v);
    final fg = isSelected ? c.onCta : c.text;

    return Semantics(
      button: true,
      selected: isSelected,
      label: semanticsLabel,
      excludeSemantics: true,
      child: Material(
        color: isSelected ? c.cta : c.surfaceHigh,
        borderRadius: BorderRadius.circular(AppRadius.control),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          highlightColor: c.pressedOverlay,
          splashColor: c.pressedOverlay,
          child: SizedBox(
            height: 64,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (v != null) ...[
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: rirColor(v, c),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: AppSpace.sm),
                      ],
                      Text(
                        label,
                        style: (v == null ? t.body : t.statSmall).copyWith(
                          color: fg,
                          fontWeight: v == null ? FontWeight.w600 : null,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    micro,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.meta.copyWith(
                      color: isSelected ? c.onCta : c.textMuted,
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

/// One-time note about the switch from RPE: an inset row with a dismiss.
class _TransitionHint extends StatelessWidget {
  final VoidCallback onDismiss;
  const _TransitionHint({required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.md,
        AppSpace.xs,
        0,
        AppSpace.xs,
      ),
      decoration: BoxDecoration(
        color: c.surfaceHigh,
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Row(
        children: [
          Icon(Icons.swap_vert_rounded, size: 18, color: c.textMuted),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text(
              'Switched from RPE: lower RIR means harder. RIR = 10 − RPE.',
              style: context.type.meta,
            ),
          ),
          IconAction.bare(
            icon: Icons.close_rounded,
            tooltip: 'Dismiss',
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}
