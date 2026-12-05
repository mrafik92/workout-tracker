import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../models/next_wod_result.dart';
import '../../../providers/next_workout_provider.dart';
import '../../../widgets/glass_route.dart';
import '../../../widgets/session_route.dart';
import '../../../widgets/ui/ui.dart';
import '../../log/active_session_screen.dart';
import '../week_wods_screen.dart';
import '../../../services/workout_progress_store.dart';

/// "Last done 6 days ago", or null when the workout was never done.
String? _lastDoneLabel(DateTime? date) {
  if (date == null) return null;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final d = DateTime(date.year, date.month, date.day);
  final diff = today.difference(d).inDays;
  if (diff <= 0) return 'Last done today';
  if (diff == 1) return 'Last done yesterday';
  return 'Last done $diff days ago';
}

class NextWorkoutCard extends ConsumerWidget {
  const NextWorkoutCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nextWodAsync = ref.watch(nextWodProvider);

    return nextWodAsync.when(
      loading: () => const CardSection(
        label: 'Next workout',
        children: [
          AppCard.hero(
            child: SizedBox(
              height: 128,
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
        ],
      ),
      error: (e, _) => CardSection(
        label: 'Next workout',
        children: [
          AppCard.hero(
            child: Text(
              'Could not load next workout: $e',
              style: context.type.meta,
            ),
          ),
        ],
      ),
      data: (result) {
        if (result == null) return const SizedBox.shrink();
        return _NextWodContent(result: result);
      },
    );
  }
}

class _NextWodContent extends ConsumerStatefulWidget {
  final NextWodResult result;
  const _NextWodContent({required this.result});

  @override
  ConsumerState<_NextWodContent> createState() => _NextWodContentState();
}

class _NextWodContentState extends ConsumerState<_NextWodContent> {
  bool _hasProgress = false;

  int get _wodId => widget.result.wodTemplate.id;

  @override
  void initState() {
    super.initState();
    _checkProgress();
  }

  Future<void> _checkProgress() async {
    final has = await WorkoutProgressStore.has(_wodId);
    if (mounted) setState(() => _hasProgress = has);
  }

  Future<void> _clearProgress() => WorkoutProgressStore.clear(_wodId);

  Future<void> _onStartOrResume({bool resume = false, Rect? origin}) async {
    unawaited(HapticFeedback.mediumImpact());
    await Navigator.of(context).push(
      sessionRoute(
        ActiveSessionScreen(result: widget.result, autoResume: resume),
        origin: origin,
      ),
    );
    await _checkProgress();
  }

  Future<void> _onRestart() async {
    final confirmed = await showAppConfirm(
      context,
      title: 'Restart workout?',
      message: 'Your saved progress will be lost.',
      confirmLabel: 'Restart',
      destructive: true,
    );
    if (confirmed == true && mounted) {
      await _clearProgress();
      await _onStartOrResume();
    }
  }

  Future<void> _onCancel() async {
    final confirmed = await showAppConfirm(
      context,
      title: 'Discard workout?',
      message: 'Your saved progress will be discarded.',
      cancelLabel: 'Keep',
      confirmLabel: 'Discard',
      destructive: true,
    );
    if (confirmed == true && mounted) {
      await _clearProgress();
      setState(() => _hasProgress = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final week = widget.result.weekNumberInProgram;
    final totalWeeks = widget.result.totalProgramWeeks;
    final meta = [
      totalWeeks != null && totalWeeks > 0
          ? 'Week $week of $totalWeeks'
          : 'Week $week',
      ?_lastDoneLabel(widget.result.lastSessionDate),
    ].join(' · ');

    // The section label names the card, as on Hue's home screen.
    return CardSection(
      label: _hasProgress ? 'Workout in progress' : 'Next workout',
      trailing: TextAction(
        label: 'Switch',
        onPressed: () =>
            Navigator.of(context).push(glassRoute(const WeekWodsScreen())),
      ),
      children: [_card(context, t, week, totalWeeks, meta)],
    );
  }

  Widget _card(
    BuildContext context,
    AppTypography t,
    int? week,
    int? totalWeeks,
    String meta,
  ) {
    return AppCard.hero(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.result.wodTemplate.name,
            style: t.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(meta, style: t.meta),
          if (week != null && totalWeeks != null && totalWeeks > 0) ...[
            const SizedBox(height: AppSpace.sm),
            ProgressBar(value: week / totalWeeks),
          ],
          const SizedBox(height: AppSpace.lg),
          if (_hasProgress)
            Row(
              children: [
                Expanded(
                  // Flies into the top bar as "Resume" when scrolled up.
                  child: MorphingAction(
                    label: 'Resume workout',
                    compactLabel: 'Resume',
                    barTitle: widget.result.wodTemplate.name,
                    onPressed: () => _onStartOrResume(resume: true),
                    child: Builder(
                      builder: (button) => PrimaryButton(
                        label: 'Resume workout',
                        onPressed: () => _onStartOrResume(
                          resume: true,
                          origin: globalRectOf(button),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                IconAction(
                  icon: Icons.refresh_rounded,
                  tooltip: 'Restart',
                  onPressed: _onRestart,
                ),
                const SizedBox(width: AppSpace.sm),
                IconAction(
                  icon: Icons.close_rounded,
                  tooltip: 'Discard',
                  onPressed: _onCancel,
                ),
              ],
            )
          else
            // Flies into the top bar as "Start" when scrolled up.
            MorphingAction(
              label: 'Start workout',
              compactLabel: 'Start',
              barTitle: widget.result.wodTemplate.name,
              onPressed: () => _onStartOrResume(),
              child: Builder(
                builder: (button) => PrimaryButton(
                  label: 'Start workout',
                  onPressed: () =>
                      _onStartOrResume(origin: globalRectOf(button)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
