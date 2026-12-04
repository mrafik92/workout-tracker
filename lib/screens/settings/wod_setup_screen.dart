import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' show Value;
import '../../database/app_database.dart';
import '../../providers/database_provider.dart';
import '../../providers/muscle_volume_provider.dart';
import '../../providers/next_workout_provider.dart';
import '../../widgets/glass_route.dart';
import '../../widgets/ui/ui.dart';
import '../reports/weekly_muscle_report_screen.dart';
import 'widgets/program_widgets.dart';
import 'wod_exercise_setup_screen.dart';

/// The workouts of a new program's phase, reached right after a new program
/// is saved from [ProgramSetupScreen]. Each row opens its exercises.
class WodSetupScreen extends ConsumerStatefulWidget {
  final int phaseId;
  const WodSetupScreen({super.key, required this.phaseId});

  @override
  ConsumerState<WodSetupScreen> createState() => _WodSetupScreenState();
}

class _WodSetupScreenState extends ConsumerState<WodSetupScreen> {
  List<WodTemplate> _wods = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = ref.read(databaseProvider);
    final wods = await db.programsDao.getWodTemplatesForPhase(widget.phaseId);
    setState(() {
      _wods = wods;
      _loading = false;
    });
  }

  Future<void> _addWod() async {
    final nameCtrl = TextEditingController(text: 'WOD ${_wods.length + 1}');
    const int restSeconds = 90;
    final confirmed = await showWorkoutNameDialog(
      context,
      title: 'New workout',
      controller: nameCtrl,
      confirmLabel: 'Add',
      hint: 'e.g. WOD 1 – Push',
    );
    if (confirmed != true) return;

    final db = ref.read(databaseProvider);
    final id = await db.programsDao.insertWodTemplate(
      WodTemplatesCompanion(
        phaseId: Value(widget.phaseId),
        wodNumber: Value(_wods.length + 1),
        name: Value(nameCtrl.text.trim()),
        restSeconds: const Value(restSeconds),
      ),
    );
    await _load();
    ref.invalidate(nextWodProvider);
    // Navigate directly to exercise setup for the new WOD
    if (mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => WodExerciseSetupScreen(wodTemplateId: id),
        ),
      );
    }
  }

  Future<void> _renameWod(WodTemplate wod) async {
    final nameCtrl = TextEditingController(text: wod.name);
    final confirmed = await showWorkoutNameDialog(
      context,
      title: 'Rename workout',
      controller: nameCtrl,
      confirmLabel: 'Save',
    );
    if (confirmed != true) return;
    await ref
        .read(databaseProvider)
        .programsDao
        .updateWodTemplate(
          WodTemplatesCompanion(
            id: Value(wod.id),
            phaseId: Value(wod.phaseId),
            wodNumber: Value(wod.wodNumber),
            name: Value(nameCtrl.text.trim()),
            restSeconds: Value(wod.restSeconds),
          ),
        );
    _load();
  }

  Future<void> _deleteWod(WodTemplate wod) async {
    final confirmed = await showAppConfirm(
      context,
      title: 'Delete workout?',
      message:
          'Delete "${wod.name}"? Its exercise template will be removed. '
          'Logged sessions are unaffected.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (confirmed != true) return;
    await ref.read(databaseProvider).programsDao.deleteWodTemplate(wod.id);
    ref.invalidate(nextWodProvider);
    _load();
  }

  void _openWod(WodTemplate wod) {
    Navigator.of(context)
        .push(glassRoute(WodExerciseSetupScreen(wodTemplateId: wod.id)))
        .then((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScreenHeader.pushed(
            title: 'Workouts',
            trailing: _wods.isEmpty
                ? null
                : TextAction(
                    label: 'Analyze volume',
                    icon: Icons.radar_rounded,
                    onPressed: () {
                      ref.invalidate(phaseMuscleVolumeProvider(widget.phaseId));
                      Navigator.of(context).push(
                        glassRoute(
                          WeeklyMuscleReportScreen(phaseId: widget.phaseId),
                        ),
                      );
                    },
                  ),
          ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _wods.isEmpty
                  ? const Center(
                      child: EmptyState(
                        icon: Icons.fitness_center_rounded,
                        title: 'No workouts yet',
                        message: 'Add the first workout of this program',
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpace.gutter,
                        AppSpace.xs,
                        AppSpace.gutter,
                        AppSpace.xl,
                      ),
                      children: [
                        AppCard.rows(
                          children: [
                            for (final wod in _wods)
                              ListRow(
                                title: wod.name,
                                onTap: () => _openWod(wod),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconAction.bare(
                                      icon: Icons.edit_outlined,
                                      tooltip: 'Rename',
                                      onPressed: () => _renameWod(wod),
                                    ),
                                    IconAction.bare(
                                      icon: Icons.delete_outline_rounded,
                                      tooltip: 'Delete',
                                      onPressed: () => _deleteWod(wod),
                                    ),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      size: 20,
                                      color: c.textFaint,
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
            ),
          ),
          ColoredBox(
            color: c.background,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  AppSpace.sm,
                  AppSpace.gutter,
                  AppSpace.lg,
                ),
                child: PrimaryButton(
                  label: 'Add workout',
                  icon: Icons.add_rounded,
                  onPressed: _addWod,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
