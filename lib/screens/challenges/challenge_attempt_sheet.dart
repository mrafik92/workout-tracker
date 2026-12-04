import 'dart:async';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../database/app_database.dart';
import '../../models/exercise_tracking_mode.dart';
import '../../providers/challenges_providers.dart';
import '../../providers/database_provider.dart';
import '../../widgets/celebration_overlay.dart';
import '../../widgets/ui/ui.dart';
import '../log/audio/session_sound_player.dart';

/// Logs one attempt at a challenge. Used mid-effort (hanging from a bar,
/// holding a plank), so the timer or the counter is the biggest thing on
/// the sheet and its one button is pinned at the bottom, full width.
Future<void> showChallengeAttemptSheet(
  BuildContext context,
  WidgetRef ref,
  ChallengeViewData data,
) {
  return showAppSheet<void>(
    context,
    builder: (_) => _ChallengeAttemptSheet(data: data),
  );
}

class _ChallengeAttemptSheet extends ConsumerStatefulWidget {
  final ChallengeViewData data;
  const _ChallengeAttemptSheet({required this.data});

  @override
  ConsumerState<_ChallengeAttemptSheet> createState() =>
      _ChallengeAttemptSheetState();
}

enum _TimerPhase { ready, countdown, running, review }

class _ChallengeAttemptSheetState
    extends ConsumerState<_ChallengeAttemptSheet> {
  // Timed stopwatch state
  _TimerPhase _phase = _TimerPhase.ready;
  int _prepSecondsLeft = 5;
  int _elapsedSeconds = 0;
  Timer? _timer;
  bool _crossedBest = false;
  bool _crossedGoal = false;
  final SessionSoundPlayer _sound = SessionSoundPlayer();

  // Bodyweight / Weighted inputs
  late int _repsInput;
  late double _weightInput;
  late final TextEditingController _weightCtrl;
  late final TextEditingController _repsCtrl;

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _sound.load();
    final prev = widget.data.previousAttempt;
    final best = widget.data.bestAttempt;
    _repsInput = (best?.reps ?? prev?.reps ?? 1).clamp(1, 500);
    _weightInput = best?.weightKg ?? prev?.weightKg ?? 20.0;
    _weightCtrl = TextEditingController(
      text: _weightInput > 0 ? fmtChallengeKg(_weightInput) : '',
    );
    _repsCtrl = TextEditingController(text: '$_repsInput');
  }

  @override
  void dispose() {
    _timer?.cancel();
    _sound.dispose();
    _weightCtrl.dispose();
    _repsCtrl.dispose();
    super.dispose();
  }

  int get _bestSec => widget.data.bestAttempt?.durationSeconds ?? 0;
  int get _goalSec => widget.data.challenge.targetDurationSeconds ?? 60;

  void _startPrepCountdown() {
    _timer?.cancel();
    setState(() {
      _phase = _TimerPhase.countdown;
      _prepSecondsLeft = 5;
      _elapsedSeconds = 0;
      _crossedBest = false;
      _crossedGoal = false;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_prepSecondsLeft > 1) {
        setState(() => _prepSecondsLeft--);
        if (_prepSecondsLeft <= 3) {
          _sound.playTick();
        }
      } else {
        t.cancel();
        _sound.playGoSound();
        _startStopwatch();
      }
    });
  }

  void _startStopwatch() {
    _timer?.cancel();
    setState(() => _phase = _TimerPhase.running);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      final next = _elapsedSeconds + 1;
      setState(() => _elapsedSeconds = next);

      if (_bestSec > 0 && !_crossedBest && next >= _bestSec) {
        _crossedBest = true;
        _sound.playMilestoneChime();
      }
      if (_goalSec > 0 && !_crossedGoal && next >= _goalSec) {
        _crossedGoal = true;
        _sound.playMilestoneChime();
      }
    });
  }

  void _stopForReview() {
    _timer?.cancel();
    setState(() => _phase = _TimerPhase.review);
  }

  /// Sets the time by hand on a minutes : seconds wheel (up to 120:00).
  Future<void> _editManualSeconds() async {
    final start = _elapsedSeconds.clamp(0, 7200);
    var m = start ~/ 60;
    var s = start % 60;
    final res = await showAppSheet<int>(
      context,
      builder: (ctx) => AppSheet(
        title: 'Enter time',
        subtitle: 'Minutes : seconds',
        primary: PrimaryButton(
          label: 'Apply',
          onPressed: () => Navigator.pop(ctx, m * 60 + s),
        ),
        child: WheelPicker(
          separators: const [':'],
          columns: [
            WheelColumn(
              itemCount: 121,
              label: (i) => '$i',
              initialIndex: m,
              onChanged: (i) => m = i,
            ),
            WheelColumn(
              itemCount: 60,
              looping: true,
              label: (i) => i.toString().padLeft(2, '0'),
              initialIndex: s,
              onChanged: (i) => s = i,
            ),
          ],
        ),
      ),
    );
    if (res != null && res > 0 && mounted) {
      setState(() {
        _elapsedSeconds = res.clamp(1, 7200);
        _phase = _TimerPhase.review;
      });
    }
  }

  Future<void> _saveAttempt() async {
    if (_saving) return;
    final data = widget.data;
    final mode = data.mode;

    double w = 0.0;
    int r = 0;
    int? dur;

    switch (mode) {
      case ExerciseTrackingMode.timed:
        if (_elapsedSeconds <= 0) return;
        dur = _elapsedSeconds;
      case ExerciseTrackingMode.bodyweightReps:
        r = int.tryParse(_repsCtrl.text.trim()) ?? _repsInput;
        if (r <= 0) return;
      case ExerciseTrackingMode.weightedReps:
        w =
            double.tryParse(_weightCtrl.text.replaceAll(',', '.')) ??
            _weightInput;
        r = int.tryParse(_repsCtrl.text.trim()) ?? _repsInput;
        if (w <= 0 || r <= 0) return;
    }

    setState(() => _saving = true);
    final db = ref.read(databaseProvider);

    final now = DateTime.now();
    final newAttempt = ChallengeAttempt(
      id: -1,
      challengeId: data.challenge.id,
      weightKg: w,
      reps: r,
      durationSeconds: dur,
      date: now,
      syncId: '',
      updatedAt: now.toUtc(),
    );

    final wasNewBest = data.isNewBest(newAttempt);
    final hitTarget = data.isTargetMetBy(newAttempt);

    await db.challengesDao.insertAttempt(
      ChallengeAttemptsCompanion.insert(
        challengeId: data.challenge.id,
        weightKg: Value(w),
        reps: Value(r),
        durationSeconds: Value(dur),
      ),
    );

    if (hitTarget) {
      await db.challengesDao.insertMilestone(
        ChallengeMilestonesCompanion.insert(
          challengeId: data.challenge.id,
          targetWeightKg: Value(data.challenge.targetWeightKg),
          targetReps: Value(data.challenge.targetReps),
          targetDurationSeconds: Value(data.challenge.targetDurationSeconds),
        ),
      );
    }

    ref.invalidate(activeChallengesProvider);
    ref.invalidate(completedChallengesProvider);

    if (!mounted) return;
    final nav = Navigator.of(context);
    final rootContext = nav.context;
    nav.pop();
    if (!rootContext.mounted) return;

    if (hitTarget) {
      HapticFeedback.heavyImpact();
      await _showTargetConqueredDialog(rootContext, ref, data);
    } else if (wasNewBest) {
      HapticFeedback.heavyImpact();
      await showPrOverlay(
        rootContext,
        exerciseName: '${data.exercise.name} Challenge',
        newWeightKg: w,
        reps: r,
        oldWeightKg: data.bestAttempt?.weightKg,
        isBodyweight: mode == ExerciseTrackingMode.bodyweightReps,
        oldReps: data.bestAttempt?.reps,
        newDurationSeconds: dur,
        oldDurationSeconds: data.bestAttempt?.durationSeconds,
      );
    }
  }

  Future<void> _showTargetConqueredDialog(
    BuildContext context,
    WidgetRef ref,
    ChallengeViewData data,
  ) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final choice = await showDialog<String>(
      context: context,
      barrierColor: context.colors.scrim,
      builder: (ctx) => AppDialog(
        title: 'Target conquered',
        message:
            'You hit your ${data.targetLabel} goal on ${data.exercise.name}. '
            'Mark this challenge complete, or extend it to a higher target?',
        cancelLabel: 'Complete challenge',
        confirmLabel: 'Extend target',
        onCancel: () => Navigator.pop(ctx, 'complete'),
        onConfirm: () => Navigator.pop(ctx, 'extend'),
      ),
    );

    final db = container.read(databaseProvider);
    if (choice == 'complete') {
      await db.challengesDao.completeChallenge(data.challenge.id);
      container.invalidate(activeChallengesProvider);
      container.invalidate(completedChallengesProvider);
    } else if (choice == 'extend' && context.mounted) {
      await showExtendChallengeDialog(context, ref, data);
    }
  }

  /// "Best 0:37 · goal 1:30 · last 0:37": what the attempt is up against.
  /// Before the first attempt: "No attempts yet · goal 1:30".
  String _summary(ChallengeViewData data) {
    final prev = data.previousAttempt;
    return [
      data.bestAttempt == null ? 'No attempts yet' : 'Best ${data.bestLabel}',
      'goal ${data.targetLabel}',
      if (prev != null) 'last ${data.formatAttempt(prev)}',
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final mode = data.mode;

    return AppSheet(
      title: data.exercise.name,
      subtitle: _summary(data),
      primary: switch (mode) {
        ExerciseTrackingMode.timed => _timedAction(),
        _ => PrimaryButton(
          label: 'Save attempt',
          icon: Icons.check_rounded,
          onPressed: _saving ? null : _saveAttempt,
        ),
      },
      child: switch (mode) {
        ExerciseTrackingMode.timed => _buildTimedBody(),
        ExerciseTrackingMode.bodyweightReps => _buildBodyweightBody(),
        ExerciseTrackingMode.weightedReps => _buildWeightedBody(),
      },
    );
  }

  /// The one button of the timed sheet: Start, Cancel (during the 5 s
  /// prep), Stop, then Save.
  Widget _timedAction() {
    return switch (_phase) {
      _TimerPhase.ready => PrimaryButton(
        label: 'Start',
        icon: Icons.play_arrow_rounded,
        onPressed: _startPrepCountdown,
      ),
      _TimerPhase.countdown => SecondaryButton(
        label: 'Cancel',
        onPressed: () {
          _timer?.cancel();
          setState(() => _phase = _TimerPhase.ready);
        },
      ),
      _TimerPhase.running => PrimaryButton(
        label: 'Stop',
        icon: Icons.stop_rounded,
        onPressed: _stopForReview,
      ),
      _TimerPhase.review => PrimaryButton(
        label: 'Save attempt · ${fmtChallengeSec(_elapsedSeconds)}',
        icon: Icons.check_rounded,
        onPressed: _saving ? null : _saveAttempt,
      ),
    };
  }

  Widget _buildTimedBody() {
    final c = context.colors;
    final t = context.type;
    final goal = _goalSec > 0 ? _goalSec : 60;
    final timing =
        _phase == _TimerPhase.running || _phase == _TimerPhase.review;
    final goalReached = timing && _elapsedSeconds >= goal;
    final progress = switch (_phase) {
      _TimerPhase.ready => 0.0,
      _TimerPhase.countdown => (5 - _prepSecondsLeft) / 5.0,
      _ => (_elapsedSeconds / goal).clamp(0.0, 1.0),
    };
    final status = switch (_phase) {
      _TimerPhase.ready => 'Starts after a 5 s countdown',
      _TimerPhase.countdown => 'Get in position',
      _TimerPhase.running when goalReached => 'Goal reached',
      _TimerPhase.running when _crossedBest =>
        'Past your best · ${goal - _elapsedSeconds} s to goal',
      _TimerPhase.running => '${goal - _elapsedSeconds} s to goal',
      _TimerPhase.review when goalReached =>
        'Goal reached · tap the time to edit',
      _TimerPhase.review => 'Tap the time to edit it, or trim below',
    };
    final editable =
        _phase == _TimerPhase.ready || _phase == _TimerPhase.review;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpace.sm),
        Center(
          child: Semantics(
            button: editable,
            label: editable ? 'Edit time' : null,
            child: GestureDetector(
              onTap: editable ? _editManualSeconds : null,
              child: RingTimer.large(
                size: 200,
                progress: progress,
                label: _phase == _TimerPhase.countdown
                    ? '$_prepSecondsLeft'
                    : fmtChallengeSec(_elapsedSeconds),
                color: goalReached ? c.success : null,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.md),
        Text(
          status,
          textAlign: TextAlign.center,
          style: goalReached
              ? t.meta.copyWith(color: c.success, fontWeight: FontWeight.w600)
              : t.meta,
        ),
        // One fixed slot under the status, so the sheet keeps its height
        // from Start to Save: "Enter time manually", then the trim row.
        SizedBox(
          height: 64,
          child: switch (_phase) {
            _TimerPhase.ready => Center(
              child: TextAction(
                label: 'Enter time manually',
                onPressed: _editManualSeconds,
              ),
            ),
            _TimerPhase.review => Align(
              alignment: Alignment.bottomCenter,
              child: Row(
                spacing: AppSpace.sm,
                children: [
                  for (final delta in const [-5, -1, 1, 5])
                    Expanded(
                      child: SecondaryButton(
                        label: delta > 0 ? '+$delta s' : '−${-delta} s',
                        onPressed: () => setState(() {
                          _elapsedSeconds = (_elapsedSeconds + delta).clamp(
                            1,
                            7200,
                          );
                        }),
                      ),
                    ),
                ],
              ),
            ),
            _ => null,
          },
        ),
      ],
    );
  }

  Widget _buildBodyweightBody() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.lg),
      child: CounterField(
        controller: _repsCtrl,
        unit: 'reps',
        semanticLabel: 'Reps',
        onDecrement: _repsInput > 1
            ? () => setState(() {
                _repsInput--;
                _repsCtrl.text = '$_repsInput';
              })
            : null,
        onIncrement: () => setState(() {
          _repsInput++;
          _repsCtrl.text = '$_repsInput';
        }),
        onChanged: (v) {
          final parsed = int.tryParse(v);
          if (parsed != null && parsed > 0) {
            setState(() => _repsInput = parsed);
          }
        },
      ),
    );
  }

  Widget _buildWeightedBody() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
      child: Row(
        spacing: AppSpace.md,
        children: [
          Expanded(
            child: LabeledField(
              label: 'Weight',
              child: CounterField(
                controller: _weightCtrl,
                unit: 'kg',
                decimal: true,
                autofocus: true,
                semanticLabel: 'Weight',
              ),
            ),
          ),
          Expanded(
            child: LabeledField(
              label: 'Reps',
              child: CounterField(controller: _repsCtrl, semanticLabel: 'Reps'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Raises a challenge's target (or reopens a completed one with a higher
/// target): a sheet with the new target, prefilled one step up.
Future<void> showExtendChallengeDialog(
  BuildContext context,
  WidgetRef ref,
  ChallengeViewData data,
) async {
  final mode = data.mode;
  final durCtrl = TextEditingController(
    text: '${(data.challenge.targetDurationSeconds ?? 60) + 15}',
  );
  final repsCtrl = TextEditingController(
    text: '${(data.challenge.targetReps ?? 10) + 5}',
  );
  final weightCtrl = TextEditingController(
    text: fmtChallengeKg((data.challenge.targetWeightKg ?? 60) + 5),
  );

  Widget field(
    BuildContext ctx,
    TextEditingController ctrl,
    String suffix, {
    bool autofocus = false,
    bool decimal = false,
  }) => TextField(
    controller: ctrl,
    autofocus: autofocus,
    style: ctx.type.body,
    keyboardType: TextInputType.numberWithOptions(decimal: decimal),
    decoration: InputDecoration(suffixText: suffix),
  );

  final ok = await showAppSheet<bool>(
    context,
    builder: (ctx) => AppSheet(
      title: 'Extend target',
      subtitle: '${data.exercise.name} · now ${data.targetLabel}',
      primary: PrimaryButton(
        label: 'Save new target',
        onPressed: () => Navigator.pop(ctx, true),
      ),
      child: switch (mode) {
        ExerciseTrackingMode.timed => LabeledField(
          label: 'New target time',
          hint: 'seconds',
          child: field(ctx, durCtrl, 's', autofocus: true),
        ),
        ExerciseTrackingMode.bodyweightReps => LabeledField(
          label: 'New target reps',
          child: field(ctx, repsCtrl, 'reps', autofocus: true),
        ),
        ExerciseTrackingMode.weightedReps => Row(
          spacing: AppSpace.md,
          children: [
            Expanded(
              child: LabeledField(
                label: 'New target weight',
                child: field(
                  ctx,
                  weightCtrl,
                  'kg',
                  autofocus: true,
                  decimal: true,
                ),
              ),
            ),
            Expanded(
              child: LabeledField(
                label: 'Target reps',
                child: field(ctx, repsCtrl, 'reps'),
              ),
            ),
          ],
        ),
      },
    ),
  );

  if (ok != true || !context.mounted) return;
  final container = ProviderScope.containerOf(context, listen: false);
  final db = container.read(databaseProvider);
  await db.challengesDao.extendChallengeTarget(
    challengeId: data.challenge.id,
    newTargetDurationSeconds: mode == ExerciseTrackingMode.timed
        ? int.tryParse(durCtrl.text.trim())
        : null,
    newTargetReps: mode != ExerciseTrackingMode.timed
        ? int.tryParse(repsCtrl.text.trim())
        : null,
    newTargetWeightKg: mode == ExerciseTrackingMode.weightedReps
        ? double.tryParse(weightCtrl.text.replaceAll(',', '.'))
        : null,
  );
  container.invalidate(activeChallengesProvider);
  container.invalidate(completedChallengesProvider);
}
