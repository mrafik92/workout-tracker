import 'package:flutter/material.dart';

import '../../../models/exercise_muscle_seed.dart';
import '../../../utils/constants.dart';
import '../../../widgets/ui/ui.dart';

/// Muscle + role assignment picker (design.md §5.3). Lets the athlete pick
/// exactly one primary muscle and any number of secondary muscles from the
/// 21-muscle taxonomy, grouped by body region and searchable.
///
/// Returns the new assignment list (primary first, then secondaries in
/// selection order), or `null` if the sheet was dismissed without saving.
Future<List<ExerciseMuscleSeed>?> showMuscleAssignmentSheet(
  BuildContext context, {
  required List<ExerciseMuscleSeed> initial,
}) {
  return showAppSheet<List<ExerciseMuscleSeed>>(
    context,
    builder: (ctx) => _MuscleAssignmentSheet(initial: initial),
  );
}

/// Which role a tap on an unselected muscle gives it.
enum _Role { primary, secondary }

class _MuscleAssignmentSheet extends StatefulWidget {
  final List<ExerciseMuscleSeed> initial;
  const _MuscleAssignmentSheet({required this.initial});

  @override
  State<_MuscleAssignmentSheet> createState() => _MuscleAssignmentSheetState();
}

class _MuscleAssignmentSheetState extends State<_MuscleAssignmentSheet> {
  String? _primary;
  final List<String> _secondary = [];
  final _searchController = TextEditingController();
  String _query = '';
  late _Role _mode;

  static const _aliases = <String, List<String>>{
    'delt': ['Front Delts', 'Side Delts', 'Rear Delts'],
    'quad': ['Quads'],
    'ham': ['Hamstrings'],
    'lat': ['Lats'],
    'ab': ['Abs'],
    'calf': ['Calves'],
    'trap': ['Traps'],
  };

  @override
  void initState() {
    super.initState();
    for (final seed in widget.initial) {
      if (seed.role == ExerciseMuscleRole.primary && _primary == null) {
        _primary = seed.muscle;
      } else if (seed.role == ExerciseMuscleRole.secondary) {
        _secondary.add(seed.muscle);
      }
    }
    _mode = _primary == null ? _Role.primary : _Role.secondary;
    _searchController.addListener(() {
      setState(() => _query = _searchController.text.trim().toLowerCase());
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matchesQuery(String muscle) {
    if (_query.isEmpty) return true;
    if (muscle.toLowerCase().contains(_query)) return true;
    for (final entry in _aliases.entries) {
      if (entry.key.contains(_query) && entry.value.contains(muscle)) {
        return true;
      }
    }
    return false;
  }

  /// Makes [muscle] the primary; the previous primary becomes a secondary.
  void _setPrimary(String muscle) {
    final previousPrimary = _primary;
    _primary = muscle;
    _secondary.remove(muscle);
    if (previousPrimary != null &&
        previousPrimary != muscle &&
        !_secondary.contains(previousPrimary)) {
      _secondary.add(previousPrimary);
    }
  }

  /// One tap on a muscle:
  /// * the primary → unassigned, and the next tap picks a new primary;
  /// * a secondary → promoted in "Primary" mode, removed in "Secondary";
  /// * an unassigned muscle → gets the current mode's role. Picking the
  ///   primary switches to "Secondary" so the next taps add secondaries.
  void _tap(String muscle) {
    setState(() {
      if (_primary == muscle) {
        _primary = null;
        _mode = _Role.primary;
      } else if (_secondary.contains(muscle)) {
        if (_mode == _Role.primary) {
          _setPrimary(muscle);
          _mode = _Role.secondary;
        } else {
          _secondary.remove(muscle);
        }
      } else if (_mode == _Role.primary) {
        _setPrimary(muscle);
        _mode = _Role.secondary;
      } else {
        _secondary.add(muscle);
      }
    });
  }

  void _clear() {
    setState(() {
      _primary = null;
      _secondary.clear();
      _mode = _Role.primary;
    });
  }

  void _save() {
    final result = <ExerciseMuscleSeed>[
      if (_primary != null) ExerciseMuscleSeed.primary(_primary!),
      for (final m in _secondary) ExerciseMuscleSeed.secondary(m),
    ];
    Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final entries = kMusclesByRegion.entries
        .map((e) => MapEntry(e.key, e.value.where(_matchesQuery).toList()))
        .where((e) => e.value.isNotEmpty)
        .toList();
    final hasAny = _primary != null || _secondary.isNotEmpty;

    return AppSheet(
      title: 'Assign muscles',
      subtitle: 'Primary counts 1 set. Secondary counts 0.5.',
      trailing: hasAny ? TextAction(label: 'Clear', onPressed: _clear) : null,
      primary: PrimaryButton(
        label: 'Done',
        onPressed: _primary == null ? null : _save,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Segmented<_Role>(
            options: const [
              SegmentOption(_Role.primary, 'Primary'),
              SegmentOption(_Role.secondary, 'Secondary'),
            ],
            selected: _mode,
            onChanged: (m) => setState(() => _mode = m),
          ),
          const SizedBox(height: AppSpace.sm),
          _Summary(primary: _primary, secondary: _secondary),
          const SizedBox(height: AppSpace.md),
          TextField(
            controller: _searchController,
            style: t.body,
            decoration: InputDecoration(
              hintText: 'Search muscles',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      tooltip: 'Clear search',
                      onPressed: () => _searchController.clear(),
                    )
                  : null,
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.xl),
              child: Text(
                'No muscle found for "$_query". Try lats, quads, or delts.',
                textAlign: TextAlign.center,
                style: t.body.copyWith(color: c.textMuted),
              ),
            )
          else
            for (final entry in entries) ...[
              GroupLabel.inCard(entry.key),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                children: [
                  for (final muscle in entry.value)
                    Choice(
                      label: muscle,
                      selected:
                          _primary == muscle || _secondary.contains(muscle),
                      soft: _primary != muscle,
                      semanticValue: _primary == muscle
                          ? 'primary'
                          : (_secondary.contains(muscle) ? 'secondary' : null),
                      onSelected: (_) => _tap(muscle),
                    ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),
            ],
        ],
      ),
    );
  }
}

/// The current pick as one line of text: "Chest primary · Triceps, Front
/// Delts secondary", or what is still missing.
class _Summary extends StatelessWidget {
  final String? primary;
  final List<String> secondary;
  const _Summary({required this.primary, required this.secondary});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final muted = t.meta;
    final strong = t.meta.copyWith(color: c.text, fontWeight: FontWeight.w600);
    return Text.rich(
      TextSpan(
        children: [
          if (primary == null)
            TextSpan(text: 'Choose a primary muscle', style: strong)
          else ...[
            TextSpan(text: primary, style: strong),
            const TextSpan(text: ' primary'),
          ],
          const TextSpan(text: ' · '),
          if (secondary.isEmpty)
            const TextSpan(text: 'secondary muscles optional')
          else ...[
            TextSpan(text: secondary.join(', '), style: strong),
            const TextSpan(text: ' secondary'),
          ],
        ],
      ),
      style: muted,
    );
  }
}
