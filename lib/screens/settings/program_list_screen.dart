import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../database/app_database.dart';
import '../../providers/program_providers.dart';
import '../../providers/database_provider.dart';
import '../../providers/next_workout_provider.dart';
import '../../widgets/glass_route.dart';
import '../../widgets/ui/ui.dart';
import 'program_setup_screen.dart';
import 'widgets/program_widgets.dart';

class ProgramListScreen extends ConsumerStatefulWidget {
  final bool autoPromptCreate;
  const ProgramListScreen({super.key, this.autoPromptCreate = false});

  @override
  ConsumerState<ProgramListScreen> createState() => _ProgramListScreenState();
}

class _ProgramListScreenState extends ConsumerState<ProgramListScreen> {
  bool _autoPrompted = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoPromptCreate) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_autoPrompted) {
          _autoPrompted = true;
          _createNew(context);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final programsAsync = ref.watch(allProgramsProvider);

    return Scaffold(
      backgroundColor: c.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ScreenHeader.pushed(title: 'Programs'),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: programsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) =>
                    Center(child: Text('Error: $e', style: context.type.meta)),
                data: (programs) {
                  if (programs.isEmpty) {
                    return const Center(
                      child: EmptyState(
                        icon: Icons.fitness_center_rounded,
                        title: 'No programs yet',
                        message: 'Create one to plan your training weeks',
                      ),
                    );
                  }

                  final active = programs.where((p) => p.status == 0).toList();
                  final library = programs.where((p) => p.status != 0).toList();

                  return ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.gutter,
                      AppSpace.xs,
                      AppSpace.gutter,
                      AppSpace.xl,
                    ),
                    children: [
                      if (active.isNotEmpty) ...[
                        const GroupLabel('Active'),
                        for (final p in active) _ProgramTile(program: p),
                      ],
                      if (library.isNotEmpty) ...[
                        GroupLabel(
                          active.isNotEmpty
                              ? 'Library'
                              : 'Choose a program to activate',
                        ),
                        for (final p in library) _ProgramTile(program: p),
                      ],
                    ],
                  );
                },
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
                  label: 'New program',
                  icon: Icons.add_rounded,
                  onPressed: () => _createNew(context),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _createNew(BuildContext context) async {
    final nameCtrl = TextEditingController();
    var weeks = 12;

    final confirmed = await showAppSheet<bool>(
      context,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final canCreate = nameCtrl.text.trim().isNotEmpty && weeks >= 1;
          return AppSheet(
            title: 'New program',
            primary: PrimaryButton(
              label: 'Create and add workouts',
              onPressed: canCreate ? () => Navigator.pop(ctx, true) : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.md,
              children: [
                LabeledField(
                  label: 'Name',
                  child: TextField(
                    controller: nameCtrl,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    style: ctx.type.body,
                    decoration: const InputDecoration(
                      hintText: 'e.g. 12-week PPL',
                    ),
                    onChanged: (_) => setSheetState(() {}),
                  ),
                ),
                LabeledField(
                  label: 'Duration',
                  child: WeeksField(
                    weeks: weeks,
                    onChanged: (w) => setSheetState(() => weeks = w),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    if (confirmed != true || !mounted) return;

    final name = nameCtrl.text.trim();
    final db = ref.read(databaseProvider);

    final programId = await db.programsDao.insertProgram(
      ProgramsCompanion(name: Value(name), status: const Value(2)),
    );
    await db.programsDao.insertPhase(
      ProgramPhasesCompanion(
        programId: Value(programId),
        phaseNumber: const Value(1),
        name: const Value('Main'),
        durationWeeks: Value(weeks),
      ),
    );

    ref.invalidate(allProgramsProvider);
    ref.invalidate(activeProgramProvider);

    final all = await db.programsDao.getAllPrograms();
    final created = all.where((p) => p.id == programId).firstOrNull;
    if (created != null && context.mounted) {
      await Navigator.of(context).push(
        glassRoute(
          ProgramSetupScreen(existingProgram: created, initialReadOnly: false),
        ),
      );
      ref.invalidate(allProgramsProvider);
      ref.invalidate(activeProgramProvider);
    }
  }
}

// ── Program tile ──────────────────────────────────────────────────────────────

/// One program as a card: name, length and state. The active program
/// carries the green "Active" badge and its week progress; a library
/// program offers "Activate". Both can be deleted.
class _ProgramTile extends ConsumerStatefulWidget {
  final Program program;
  const _ProgramTile({required this.program});

  @override
  ConsumerState<_ProgramTile> createState() => _ProgramTileState();
}

class _ProgramTileState extends ConsumerState<_ProgramTile> {
  int? _totalWeeks;

  @override
  void initState() {
    super.initState();
    _loadPhaseData();
  }

  Future<void> _loadPhaseData() async {
    final phases = await ref
        .read(databaseProvider)
        .programsDao
        .getPhasesForProgram(widget.program.id);
    if (!mounted) return;
    final total = phases.fold<int>(0, (sum, ph) => sum + ph.durationWeeks);
    setState(() => _totalWeeks = total > 0 ? total : null);
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.program.status;
    final isActive = status == 0;
    final subtitle = [
      _totalWeeks != null ? '$_totalWeeks weeks' : '—',
      if (status == 1) 'Completed',
    ].join(' · ');

    final delete = IconAction.bare(
      icon: Icons.delete_outline_rounded,
      tooltip: 'Delete program',
      onPressed: () => _confirmDelete(context),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.cardGap),
      child: AppCard(
        onTap: () => Navigator.of(
          context,
        ).push(glassRoute(ProgramSetupScreen(existingProgram: widget.program))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListRow(
              icon: Icons.fitness_center_rounded,
              iconActive: isActive,
              title: widget.program.name,
              subtitle: subtitle,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isActive)
                    const StatusBadge(label: 'Active', tone: BadgeTone.success)
                  else
                    TextAction(
                      label: 'Activate',
                      onPressed: () => _activateProgram(context),
                    ),
                  const SizedBox(width: AppSpace.xs),
                  delete,
                ],
              ),
            ),
            if (isActive) _WeekProgress(totalWeeks: _totalWeeks),
          ],
        ),
      ),
    );
  }

  Future<void> _activateProgram(BuildContext context) async {
    final db = ref.read(databaseProvider);
    final allPrograms = await db.programsDao.getAllPrograms();
    for (final p in allPrograms) {
      if (p.status == 0) {
        await db.programsDao.updateProgramStatus(p.id, 2);
      }
    }
    await db.programsDao.updateProgramStatus(widget.program.id, 0);
    ref.invalidate(allProgramsProvider);
    ref.invalidate(activeProgramProvider);
    ref.invalidate(nextWodProvider);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('"${widget.program.name}" is now active.')),
      );
    }
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final isActive = widget.program.status == 0;
    final confirmed = await showAppConfirm(
      context,
      title: 'Delete program?',
      message: isActive
          ? '"${widget.program.name}" is your active program. Deleting it '
                'removes the program and all its workouts. Your logged '
                'sessions are kept. This cannot be undone.'
          : 'Delete "${widget.program.name}"? Its workouts will be removed. '
                'Logged sessions will not be deleted. This cannot be undone.',
      confirmLabel: isActive ? 'Delete active program' : 'Delete',
      destructive: true,
    );
    if (confirmed == true && context.mounted) {
      await ref
          .read(databaseProvider)
          .programsDao
          .deleteProgram(widget.program.id);
      ref.invalidate(allProgramsProvider);
      ref.invalidate(activeProgramProvider);
    }
  }
}

// ── Week progress ─────────────────────────────────────────────────────────────

/// "Week 4 of 6", a progress bar and the percentage, under the active
/// program's row.
class _WeekProgress extends ConsumerWidget {
  final int? totalWeeks;
  const _WeekProgress({required this.totalWeeks});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.type;
    final currentWeekAsync = ref.watch(currentProgramWeekProvider);

    return currentWeekAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (currentWeek) {
        final week = currentWeek ?? 1;
        final total = totalWeeks ?? 12;
        final progress = (total > 0 ? (week - 1) / total : 0.0).clamp(0.0, 1.0);
        final pct = (progress * 100).round();

        return Padding(
          padding: const EdgeInsets.only(top: AppSpace.sm),
          child: Row(
            children: [
              Text('Week $week of $total', style: t.meta),
              const SizedBox(width: AppSpace.md),
              Expanded(child: ProgressBar(value: progress)),
              const SizedBox(width: AppSpace.md),
              Text('$pct%', style: t.meta),
            ],
          ),
        );
      },
    );
  }
}
