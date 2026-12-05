import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' show Value;
import '../../database/app_database.dart';
import '../../models/workout_progress.dart';
import '../../services/notification_service.dart';
import '../../services/workout_progress_store.dart';
import '../../services/personal_record_detection.dart';
import '../../models/exercise_tracking_mode.dart';
import '../../models/next_wod_result.dart';
import '../../models/weight_suggestion.dart';
import '../../models/wod_item.dart';
import '../../providers/database_provider.dart';
import '../../providers/next_workout_provider.dart';
import '../../widgets/celebration_overlay.dart';
import '../../widgets/exercise_media.dart';
import '../../widgets/ui/ui.dart';
import 'active_session_controller.dart';
import 'models/session_models.dart';
import 'audio/session_sound_player.dart';
import 'session_formatters.dart';
import 'widgets/session_common.dart';
import 'widgets/rir_sheet.dart';
import '../../utils/rir_conversion.dart';
import 'widgets/exercise_card.dart';
import 'widgets/circuit_card.dart';
import 'widgets/config_stepper.dart';
import 'widgets/exercise_library_sheet.dart';
import 'widgets/exercise_notes_sheet.dart';
import 'widgets/exercise_swap_sheet.dart';
import 'widgets/rest_pill.dart';
import 'widgets/resume_prompt_overlay.dart';
import 'widgets/countdown_overlay.dart';

enum _ProgramChangeScope { temporary, permanent }

class _ProgramOrderItem {
  final String key;
  final int sortOrder;
  final WodTemplateExercise? exercise;
  final WodExerciseGroup? group;

  _ProgramOrderItem.exercise(WodTemplateExercise templateExercise)
      : key = 'e:${templateExercise.id}',
        sortOrder = templateExercise.sortOrder,
        exercise = templateExercise,
        group = null;

  _ProgramOrderItem.group(WodExerciseGroup exerciseGroup)
      : key = 'g:${exerciseGroup.id}',
        sortOrder = exerciseGroup.sortOrder,
        group = exerciseGroup,
        exercise = null;
}

// ─── Screen ────────────────────────────────────────────────────────────────────

class ActiveSessionScreen extends ConsumerStatefulWidget {
  final NextWodResult result;
  final bool autoResume;
  const ActiveSessionScreen({super.key, required this.result, this.autoResume = false});

  @override
  ConsumerState<ActiveSessionScreen> createState() => _ActiveSessionScreenState();
}

class _ActiveSessionScreenState extends ConsumerState<ActiveSessionScreen>
    with WidgetsBindingObserver {
  // ── Data maps ─────────────────────────────────────────────────────────────────
  /// Session items, logged values, cursors and the rules that move them.
  final ActiveSessionController _s = ActiveSessionController();
  final Map<int, List<WorkoutSet>> _lastSets = {};
  final Map<int, double?> _prData = {};
  final Map<int, int> _prBestReps = {};
  final Map<int, int?> _prDurationData = {};
  final Map<int, bool> _historyExpanded = {};
  /// Per standalone session item (by SessionItem.id): up to 2 variation/swap
  /// histories for the "Last" panel.
  final Map<int, List<ExerciseHistory>> _swapHistory = {};
  /// Per circuit exercise (by exerciseId): up to 2 variation/swap histories
  /// for the circuit exercise's "Last" panel.
  final Map<int, List<ExerciseHistory>> _circuitVariationHistory = {};

  bool _loading = true;
  bool _saving = false;

  // ── Rest timer ─────────────────────────────────────────────────────────────────
  Timer? _restTimer;
  int _restSecondsLeft = 90;
  int _restTotalSeconds = 90;
  bool _resting = false;
  DateTime? _restEndsAt;

  // ── Exercise timer ─────────────────────────────────────────────────────────────
  Timer? _exerciseTicker;
  int _timedElapsed = 0;
  bool _timedRunning = false;
  bool _timedStopped = false;

  // ── Audio ──────────────────────────────────────────────────────────────────────
  final SessionSoundPlayer _sound = SessionSoundPlayer();

  // ── Circuit autopilot ──────────────────────────────────────────────────────────
  bool _countingDown = false;
  int _countdownLeft = 3;
  Timer? _countdownTimer;
  DateTime? _exerciseStartTime;

  // ── Resume prompt ──────────────────────────────────────────────────────────────
  bool _showResumePrompt = false;
  int? _savedAtMs;
  WorkoutProgress? _pendingResume;

  // ── Lifecycle ─────────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _sound.load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _restTimer?.cancel();
    _exerciseTicker?.cancel();
    _countdownTimer?.cancel();
    _sound.dispose();
    NotificationService.cancelRestTimerAlert();
    NotificationService.cancelWorkoutStatus();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _resting && _restEndsAt != null) {
      final remaining = _restEndsAt!.difference(DateTime.now()).inSeconds;
      if (remaining <= 0) {
        _restTimer?.cancel();
        setState(() {
          _resting = false;
          _restEndsAt = null;
          _restSecondsLeft = 0;
        });
        NotificationService.cancelRestTimerAlert();
        _updateNotification();
        _sound.playBeep();
      } else {
        setState(() => _restSecondsLeft = remaining);
      }
    }
  }

  // ── Load ──────────────────────────────────────────────────────────────────────

  Future<void> _load() async {
    final db = ref.read(databaseProvider);
    final wodId = widget.result.wodTemplate.id;

    final slotsNeeded = <int, int>{};
    for (final item in widget.result.items) {
      switch (item) {
        case StandaloneWodExercise(:final entry):
          slotsNeeded[entry.templateExercise.id] = entry.templateExercise.targetSets;
        case WodCircuit(:final rounds, :final exercises):
          for (final e in exercises) {
            slotsNeeded[e.templateExercise.id] = rounds;
          }
      }
    }

    for (final entry in widget.result.allExercises) {
      final te = entry.templateExercise;
      final exerciseId = te.exerciseId;
      final lastSets = await db.setsDao.getLastSetsForExerciseInWod(exerciseId, wodId);
      _lastSets[exerciseId] = lastSets;
      switch (entry.exercise.mode) {
        case ExerciseTrackingMode.timed:
          _prDurationData[exerciseId] =
              await db.setsDao.getPersonalRecordDuration(exerciseId);
        case ExerciseTrackingMode.bodyweightReps:
          _prBestReps[exerciseId] =
              await db.setsDao.getBestRepsAtWeight(exerciseId, 0.0);
        case ExerciseTrackingMode.weightedReps:
          final pr = await db.setsDao.getPersonalRecord(exerciseId);
          _prData[exerciseId] = pr;
          if (pr != null && pr > 0) {
            _prBestReps[exerciseId] =
                await db.setsDao.getBestRepsAtWeight(exerciseId, pr);
          }
      }
      final numSets = slotsNeeded[te.id] ?? te.targetSets;
      final isTimed = entry.exercise.isTimedMode;
      final isBw = entry.exercise.isBodyweightReps;
      _s.setData[te.id] = List.generate(numSets, (idx) {
        if (idx < lastSets.length) {
          final ls = lastSets[idx];
          return SetData(
            weightKg: (isTimed || isBw) ? 0.0 : ls.weightKg,
            reps: isTimed ? 0 : (entry.suggestion.suggestedReps ?? ls.reps),
            durationSeconds: isTimed
                ? (entry.suggestion.suggestedDurationSeconds ?? ls.durationSeconds ?? te.repRangeMin)
                : 0,
          );
        }
        if (idx == 0 && !isTimed) {
          return SetData(
            weightKg: isBw ? 0.0 : (entry.suggestion.suggestedKg ?? 0.0),
            reps: entry.suggestion.suggestedReps ?? (te.repRangeMax * 0.8).round(),
          );
        }
        if (isTimed) {
          return SetData(
            weightKg: 0,
            reps: 0,
            durationSeconds: entry.suggestion.suggestedDurationSeconds ?? te.repRangeMin,
          );
        }
        return SetData(weightKg: 0, reps: 0);
      });
    }

    // Build mutable session items from the original result
    _s.addPlannedItems(widget.result);

    // Preload variation-aware "Last" histories for every standalone & circuit
    // exercise so "Last" shows the 2 most relevant variations without needing
    // to swap first.
    for (final si in _s.items) {
      switch (si.wodItem) {
        case StandaloneWodExercise(:final entry):
          _swapHistory[si.id] = await _buildFamilyHistories(entry.exercise);
        case WodCircuit(:final exercises):
          for (final ex in exercises) {
            _circuitVariationHistory[ex.exercise.id] =
                await _buildFamilyHistories(ex.exercise);
          }
      }
    }

    final saved =
        await WorkoutProgressStore.load(widget.result.wodTemplate.id);
    if (saved != null) {
      _savedAtMs = saved.savedAtMs;
      _pendingResume = saved;
      if (widget.autoResume) {
        _s.applyProgress(saved);
        await _refreshAllPrBaselines(notify: false);
        setState(() { _loading = false; _pendingResume = null; });
      } else {
        setState(() { _loading = false; _showResumePrompt = true; });
      }
    } else {
      setState(() => _loading = false);
      _updateNotification();
    }
  }


  // ── Set change ────────────────────────────────────────────────────────────────

  void _onSetChanged(int slotId, int setIndex, SetData data) {
    setState(() => _s.updateSet(slotId, setIndex, data));
  }

  // ── Done set ──────────────────────────────────────────────────────────────────

  // ── PR helpers ────────────────────────────────────────────────────────────────

  /// Returns true if this set is a new PR; updates _prData / _prBestReps when it is.
  bool _checkPrAndUpdate(int exerciseId, double weightKg, int reps) {
    final result = evaluateWeightPersonalRecord(
      currentTopWeightKg: _prData[exerciseId],
      bestRepsAtCurrentTopWeight: _prBestReps[exerciseId] ?? 0,
      weightKg: weightKg,
      reps: reps,
    );
    if (result.isNewTopWeight) {
      _prData[exerciseId] = weightKg;
      _prBestReps[exerciseId] = reps;
    } else if (result.isMoreRepsAtTopWeight) {
      _prBestReps[exerciseId] = reps;
    }
    return result.isPersonalRecord;
  }

  /// Returns true if this timed set is a new duration PR; updates _prDurationData when it is.
  bool _checkDurationPrAndUpdate(int exerciseId, int durationSeconds) {
    final isPr = evaluateDurationPersonalRecord(
      currentTopDurationSeconds: _prDurationData[exerciseId],
      durationSeconds: durationSeconds,
    );
    if (isPr) {
      _prDurationData[exerciseId] = durationSeconds;
    }
    return isPr;
  }


  Future<({double? topWeightKg, int bestRepsAtTopWeight})>
      _calculatePrBaseline(int exerciseId) async {
    final db = ref.read(databaseProvider);
    double topWeight = await db.setsDao.getPersonalRecord(exerciseId) ?? 0.0;
    int bestReps = topWeight > 0
        ? await db.setsDao.getBestRepsAtWeight(exerciseId, topWeight)
        : 0;

    for (final set in _s.loggedSetDataForExercise(exerciseId)) {
      final result = evaluateWeightPersonalRecord(
        currentTopWeightKg: topWeight,
        bestRepsAtCurrentTopWeight: bestReps,
        weightKg: set.weightKg,
        reps: set.reps,
      );
      if (result.isNewTopWeight) {
        topWeight = set.weightKg;
        bestReps = set.reps;
      } else if (result.isMoreRepsAtTopWeight) {
        bestReps = set.reps;
      }
    }

    return (
      topWeightKg: topWeight > 0 ? topWeight : null,
      bestRepsAtTopWeight: bestReps,
    );
  }

  Future<void> _refreshPrBaseline(int exerciseId, {bool notify = true}) async {
    final baseline = await _calculatePrBaseline(exerciseId);
    if (!mounted) return;
    void applyBaseline() {
      _prData[exerciseId] = baseline.topWeightKg;
      if (baseline.bestRepsAtTopWeight > 0) {
        _prBestReps[exerciseId] = baseline.bestRepsAtTopWeight;
      } else {
        _prBestReps.remove(exerciseId);
      }
    }
    if (notify) {
      setState(applyBaseline);
    } else {
      applyBaseline();
    }
  }

  Future<void> _refreshAllPrBaselines({bool notify = true}) async {
    final exerciseIds = _prData.keys.toList();
    for (final exerciseId in exerciseIds) {
      await _refreshPrBaseline(exerciseId, notify: false);
    }
    if (notify && mounted) setState(() {});
  }

  Future<RirPick?> _showRirSheet(String exerciseName, int setNumber) {
    return showRirSheet(context, exerciseName: exerciseName, setNumber: setNumber);
  }

  Future<void> _onDoneSet() async {
    // ── Capture BEFORE state mutation ────────────────────────────────────────
    final entry = _s.currentEntry;
    final exerciseId = entry.templateExercise.exerciseId;
    final slotId = entry.templateExercise.id;
    final capturedSetIdx = _s.currentSetIdx;
    final capturedSetNumber = capturedSetIdx + 1;
    final capturedName = entry.exercise.name;
    final isTimed = entry.exercise.isTimedMode;
    final loggedData = _s.setData[slotId]?[capturedSetIdx];

    // ── Advance the cursor (rules in ActiveSessionController) ─────────────────
    late final DoneSetOutcome outcome;
    setState(() {
      outcome = _s.advanceAfterDoneSet(
        defaultRestSeconds: widget.result.wodTemplate.restSeconds,
      );
      _timedRunning = false;
      _timedStopped = false;
      _timedElapsed = 0;
      _exerciseTicker?.cancel();
    });
    final startRestAfter = outcome.startRest;
    final restDuration = outcome.restSeconds;
    final needAutoStart = outcome.autoStartNext;

    // ── PR overlay ───────────────────────────────────────────────────────────
    if (entry.exercise.isWeightedReps &&
        loggedData != null &&
        loggedData.reps > 0 &&
        mounted) {
      final oldPrKg = _prData[exerciseId];
      if (_checkPrAndUpdate(exerciseId, loggedData.weightKg, loggedData.reps)) {
        unawaited(HapticFeedback.heavyImpact());
        if (mounted) {
          await showPrOverlay(
            context,
            exerciseName: capturedName,
            newWeightKg: loggedData.weightKg,
            reps: loggedData.reps,
            oldWeightKg: oldPrKg,
          );
        }
      }
    } else if (entry.exercise.isBodyweightReps &&
        loggedData != null &&
        loggedData.reps > 0 &&
        mounted) {
      final oldReps = _prBestReps[exerciseId];
      if (loggedData.reps > (oldReps ?? 0)) {
        _prBestReps[exerciseId] = loggedData.reps;
        unawaited(HapticFeedback.heavyImpact());
        if (mounted) {
          await showPrOverlay(
            context,
            exerciseName: capturedName,
            isBodyweight: true,
            reps: loggedData.reps,
            oldReps: oldReps,
          );
        }
      }
    } else if (isTimed && loggedData != null && loggedData.durationSeconds > 0 && mounted) {
      final oldPrSec = _prDurationData[exerciseId];
      if (_checkDurationPrAndUpdate(exerciseId, loggedData.durationSeconds)) {
        unawaited(HapticFeedback.heavyImpact());
        if (mounted) {
          await showPrOverlay(
            context,
            exerciseName: capturedName,
            newDurationSeconds: loggedData.durationSeconds,
            oldDurationSeconds: oldPrSec,
          );
        }
      }
    }

    // ── RIR sheet (non-timed only) ───────────────────────────────────────────
    if (!isTimed && loggedData != null && loggedData.reps > 0 && mounted) {
      final picked = await _showRirSheet(capturedName, capturedSetNumber);
      if (picked != null && mounted) {
        setState(() {
          _s.setData[slotId]![capturedSetIdx] = SetData(
            weightKg: loggedData.weightKg,
            reps: loggedData.reps,
            rir: picked.rir,
          );
        });
      }
    }

    // ── Persist + rest ───────────────────────────────────────────────────────
    if (!mounted) return;
    unawaited(_saveProgress());
    _updateNotification();
    if (startRestAfter) {
      _startRest(restDuration);
    } else if (needAutoStart) {
      Future.delayed(const Duration(milliseconds: 200), () {
        if (mounted) _maybeAutoStartCountdown();
      });
    }
  }

  // ── Rest timer ────────────────────────────────────────────────────────────────

  void _startRest(int seconds) {
    _restTimer?.cancel();
    final endsAt = DateTime.now().add(Duration(seconds: seconds));
    _restEndsAt = endsAt;
    setState(() { _restTotalSeconds = seconds; _restSecondsLeft = seconds; _resting = true; });
    _updateNotification();
    NotificationService.scheduleRestTimerAlert(
      endsAt: endsAt,
      title: 'Rest complete!',
      body: _getCurrentRestLabel(),
    );
    _restTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) { t.cancel(); return; }
      final remaining = _restEndsAt!.difference(DateTime.now()).inSeconds;
      setState(() {
        _restSecondsLeft = remaining.clamp(0, _restTotalSeconds);
        if (_restSecondsLeft <= 0) {
          t.cancel();
          _resting = false;
          _restEndsAt = null;
          _onRestComplete();
        }
      });
    });
  }

  void _skipRest() {
    _restTimer?.cancel();
    NotificationService.cancelRestTimerAlert();
    setState(() { _resting = false; _restEndsAt = null; });
    _updateNotification();
  }

  // ── Exercise timer ────────────────────────────────────────────────────────────

  void _startExerciseTimer() {
    _exerciseTicker?.cancel();
    _exerciseStartTime = DateTime.now();
    setState(() { _timedElapsed = 0; _timedRunning = true; _timedStopped = false; });
    _updateNotification();
    _exerciseTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _timedElapsed++);
      if (_s.isCircuit) {
        final target = _s.currentEntry.templateExercise.repRangeMin;
        if (_timedElapsed >= target) _stopExerciseTimer();
      }
    });
  }

  void _stopExerciseTimer() {
    _exerciseTicker?.cancel();
    final slotId = _s.currentEntry.templateExercise.id;
    setState(() {
      _timedRunning = false;
      _timedStopped = true;
      _s.setData[slotId]![_s.currentSetIdx] = SetData(weightKg: 0, reps: 0, durationSeconds: _timedElapsed);
    });
    _sound.playDoneSound();
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted) _onDoneSet();
    });
  }

  // ── Audio ─────────────────────────────────────────────────────────────────────

  void _onRestComplete() {
    _sound.playBeep();
    NotificationService.showRestCompleteAlert(
      title: 'Rest complete!',
      body: _getCurrentRestLabel(),
    );
    _updateNotification();
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted && !_resting) _maybeAutoStartCountdown();
    });
  }

  void _maybeAutoStartCountdown() {
    if (!_s.isCircuit) return;
    if (_resting || _countingDown || _timedRunning || _timedStopped) return;
    if (!_s.currentEntry.exercise.isTimedMode) return;
    _startCountdown();
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    setState(() { _countingDown = true; _countdownLeft = 3; });
    _sound.playTick();
    _updateNotification();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) { t.cancel(); return; }
      setState(() => _countdownLeft--);
      if (_countdownLeft > 0) {
        _sound.playTick();
      } else {
        t.cancel();
        setState(() => _countingDown = false);
        _sound.playGoSound();
        _startExerciseTimer();
      }
    });
  }

  // ── Notification ──────────────────────────────────────────────────────────────

  void _updateNotification() {
    if (_loading || _s.items.isEmpty) return;
    final current = _s.currentEntry;
    final circuit = _s.currentCircuit;
    final contextLabel = circuit != null
        ? 'Round ${_s.currentSetIdx + 1}/${circuit.rounds}'
        : 'Set ${_s.currentSetIdx + 1}/${current.templateExercise.targetSets}';
    String title;
    String body;
    int? chronoMs;
    bool countDown = false;

    if (_countingDown) {
      title = current.exercise.name;
      body = '$contextLabel · Get ready...';
    } else if (_resting) {
      title = 'Rest';
      body = _getCurrentRestLabel();
      chronoMs = _restEndsAt?.millisecondsSinceEpoch;
      countDown = true;
    } else if (_timedRunning) {
      title = current.exercise.name;
      body = contextLabel;
      chronoMs = _exerciseStartTime?.millisecondsSinceEpoch;
    } else {
      title = current.exercise.name;
      body = contextLabel;
    }

    NotificationService.showWorkoutStatus(
      title: title, body: body, chronoMs: chronoMs, chronoCountDown: countDown,
    );
  }

  /// What the user is about to do after the current rest (shown as primary in the pill).
  String _getCurrentRestLabel() {
    if (_s.items.isEmpty || _s.currentItemIdx >= _s.items.length) return '';
    final circuit = _s.currentCircuit;
    if (circuit != null) {
      return _s.circuitContext ?? 'Round ${_s.currentSetIdx + 1}/${circuit.rounds}';
    }
    final entry = _s.currentEntry;
    return '${entry.exercise.name}  ·  Set ${_s.currentSetIdx + 1}/${entry.templateExercise.targetSets}';
  }

  // ── Save / restore ────────────────────────────────────────────────────────────


  Future<void> _saveProgress() => WorkoutProgressStore.save(
        widget.result.wodTemplate.id,
        _s.toProgress(savedAtMs: DateTime.now().millisecondsSinceEpoch),
      );


  Future<void> _clearProgress() =>
      WorkoutProgressStore.clear(widget.result.wodTemplate.id);

  void _resumeWorkout() {
    final saved = _pendingResume;
    if (saved == null) return;
    _s.applyProgress(saved);
    setState(() { _showResumePrompt = false; _pendingResume = null; });
  }

  Future<void> _restartWorkout() async {
    final confirmed = await showAppConfirm(
      context,
      title: 'Restart workout?',
      message: 'Your saved progress will be lost.',
      confirmLabel: 'Restart',
      destructive: true,
    );
    if (confirmed == true && mounted) {
      await _clearProgress();
      setState(() { _showResumePrompt = false; _pendingResume = null; });
    }
  }

  Future<void> _discardWorkout() async {
    final confirmed = await showAppConfirm(
      context,
      title: 'Discard workout?',
      message: 'You will return to the home screen with no sets logged.',
      confirmLabel: 'Discard',
      destructive: true,
    );
    if (confirmed == true && mounted) {
      await _clearProgress();
      if (mounted) Navigator.of(context).pop();
    }
  }

  // ── Review & Finish ─────────────────────────────────────────────────────────────


  /// Finish waits while the session is loading or saving, and while the
  /// resume prompt or the circuit countdown covers the list: the user has
  /// not chosen what to do with saved progress yet (#24).
  bool get _canFinish =>
      !_saving && !_loading && !_showResumePrompt && !_countingDown;

  /// Entry point for the deliberate finish path (FR-002). Opens the review
  /// summary; only completes after an explicit confirmation (FR-003/FR-013).
  Future<void> _reviewAndFinish() async {
    if (!_canFinish || _s.items.isEmpty) return;
    final summary = _s.completionSummary();
    final wantsFinish = await _showReviewSheet(summary);
    if (wantsFinish != true || !mounted) return;
    if (!summary.isComplete) {
      final finishAnyway = await _showIncompleteWarning(summary);
      if (finishAnyway != true || !mounted) return;
    }
    if (_saving) return;
    await _finish();
  }

  Future<bool?> _showReviewSheet(SessionCompletionSummary summary) {
    return showAppSheet<bool>(
      context,
      builder: (ctx) {
        final c = ctx.colors;
        final t = ctx.type;
        return AppSheet(
          title: 'Review & finish',
          subtitle: '${summary.resolvedExercises} of ${summary.totalExercises} exercises done',
          primary: Row(children: [
            Expanded(
              child: SecondaryButton(
                label: 'Keep logging',
                onPressed: () => Navigator.pop(ctx, false),
              ),
            ),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: PrimaryButton(
                label: 'Finish',
                icon: Icons.check_rounded,
                onPressed: () => Navigator.pop(ctx, true),
              ),
            ),
          ]),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _reviewStatRow(Icons.fitness_center_rounded, 'Exercises',
                  '${summary.totalExercises}'),
              _reviewStatRow(Icons.check_rounded, 'Completed / resolved',
                  '${summary.resolvedExercises}'),
              _reviewStatRow(Icons.playlist_add_check_rounded, 'Sets logged',
                  '${summary.setsLogged}'),
              if (summary.skippedExercises > 0)
                _reviewStatRow(Icons.skip_next_rounded, 'Skipped',
                    '${summary.skippedExercises}'),
              if (summary.unfinishedExercises.isNotEmpty) ...[
                const SizedBox(height: AppSpace.lg),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    'Unfinished · ${summary.unfinishedExercises.length}',
                    style: t.meta.copyWith(color: c.danger, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(height: AppSpace.xs),
                for (final name in summary.unfinishedExercises)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 2, 4, 2),
                    child: Text('• $name', style: t.body),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }

  /// One line of the review: icon tile, label, the number on the right.
  Widget _reviewStatRow(IconData icon, String label, String value) {
    final t = context.type;
    return ListRow(
      icon: icon,
      title: label,
      trailing: Text(value, style: t.body.copyWith(fontWeight: FontWeight.w700)),
    );
  }

  Future<bool?> _showIncompleteWarning(SessionCompletionSummary summary) {
    final unfinished = summary.unfinishedExercises;
    const maxNamed = 6;
    final named = unfinished.take(maxNamed).toList();
    final remaining = unfinished.length - named.length;
    final t = context.type;
    return showAppConfirm(
      context,
      title: 'Finish with unfinished work?',
      cancelLabel: 'Keep going',
      confirmLabel: 'Finish anyway',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'You\'ve completed ${summary.resolvedExercises} of '
            '${summary.totalExercises} exercises. '
            'These still have unfinished sets:',
          ),
          const SizedBox(height: AppSpace.sm),
          for (final name in named)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('• $name', style: t.body),
            ),
          if (remaining > 0)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('• +$remaining more', style: t.meta),
            ),
        ],
      ),
    );
  }

  // ── Finish ────────────────────────────────────────────────────────────────────

  Future<void> _finish() async {
    if (_saving) return;
    setState(() => _saving = true);
    final db = ref.read(databaseProvider);
    final wod = widget.result.wodTemplate;

    // Save the whole session atomically first; the saved in-progress copy is
    // cleared only once the save has committed, so a crash or a failed insert
    // never loses the workout (#38).
    try {
      await db.sessionsDao.saveCompletedSession(
        WorkoutSessionsCompanion.insert(
          date: DateTime.now(),
          workoutName: wod.name,
          wodTemplateId: Value(wod.id),
          weekNumber: Value(widget.result.weekNumberInProgram),
        ),
        _s.completedSetRows,
      );
    } catch (e) {
      debugPrint('ActiveSession: saving the finished workout failed: $e');
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Couldn't save the workout. Your progress is kept, try again.",
          ),
        ),
      );
      return;
    }

    _restTimer?.cancel();
    _countdownTimer?.cancel();
    _exerciseTicker?.cancel();
    unawaited(NotificationService.cancelRestTimerAlert());
    unawaited(NotificationService.cancelWorkoutStatus());
    await _clearProgress();

    if (mounted) {
      await showWorkoutCompleteOverlay(context, wod.name);
      if (mounted) Navigator.of(context).pop();
    }
  }


  // ── Mutations ─────────────────────────────────────────────────────────────────

  void _skipExercise(int itemIdx) {
    setState(() => _s.skipExercise(itemIdx));
    _restTimer?.cancel();
    setState(() { _resting = false; _restEndsAt = null; });
    _saveProgress();
    _updateNotification();
  }

  void _skipSet(int itemIdx, int setIdx) {
    setState(() => _s.skipSet(itemIdx, setIdx));
    _saveProgress();
  }

  Future<void> _editSet(BuildContext parentContext, int itemIdx, int setIdx) async {
    final si = _s.items[itemIdx];
    if (si.wodItem is! StandaloneWodExercise) return;
    final entry = (si.wodItem as StandaloneWodExercise).entry;
    await _editLoggedSet(parentContext, entry, setIdx);
  }

  Future<void> _editCircuitRound(
      BuildContext parentContext, int itemIdx, int exIdx, int round) async {
    final si = _s.items[itemIdx];
    if (si.wodItem is! WodCircuit) return;
    final circuit = si.wodItem as WodCircuit;
    if (exIdx < 0 || exIdx >= circuit.exercises.length) return;
    final entry = circuit.exercises[exIdx];
    await _editLoggedSet(parentContext, entry, round, unitLabel: 'Round');
  }

  Future<void> _editLoggedSet(
    BuildContext parentContext,
    WodExerciseEntry entry,
    int setIdx, {
    String unitLabel = 'Set',
  }) async {
    final exerciseId = entry.templateExercise.exerciseId;
    final slotId = entry.templateExercise.id;
    final isTimed = entry.exercise.isTimedMode;
    final sets = _s.setData[slotId] ?? [];
    final current = setIdx < sets.length ? sets[setIdx] : SetData(weightKg: 0, reps: 0);

    final saved = await showAppSheet<SetData>(
      parentContext,
      builder: (ctx) => _EditSetSheet(
        title: 'Edit ${unitLabel.toLowerCase()} ${setIdx + 1}',
        exerciseName: entry.exercise.name,
        isTimed: isTimed,
        trackingMode: entry.exercise.mode,
        current: current,
      ),
    );

    if (saved != null && mounted) {
      final changed = entry.exercise.isWeightedReps &&
          (!sameRecordWeight(saved.weightKg, current.weightKg) ||
              saved.reps != current.reps);
      final baseline = changed ? await _calculatePrBaseline(exerciseId) : null;
      final oldPrKg = baseline?.topWeightKg;
      final prResult = baseline == null
          ? PersonalRecordAttemptResult.none
          : evaluateWeightPersonalRecord(
              currentTopWeightKg: baseline.topWeightKg,
              bestRepsAtCurrentTopWeight: baseline.bestRepsAtTopWeight,
              weightKg: saved.weightKg,
              reps: saved.reps,
            );
      if (!mounted) return;
      _onSetChanged(slotId, setIdx, saved);
      await _refreshPrBaseline(exerciseId);
      if (prResult.isPersonalRecord && mounted) {
        unawaited(HapticFeedback.heavyImpact());
        await showPrOverlay(
          context,
          exerciseName: entry.exercise.name,
          newWeightKg: saved.weightKg,
          reps: saved.reps,
          oldWeightKg: oldPrKg,
        );
      }
    }
  }

  void _onReorder(int oldIndex, int newIndex) {
    // Index-based completion and reorder clamping live in
    // ActiveSessionController.reorder.
    late final ({bool moved, bool activeItemChanged}) result;
    setState(() {
      result = _s.reorder(oldIndex, newIndex);
      if (result.activeItemChanged) {
        _timedRunning = false;
        _timedStopped = false;
        _timedElapsed = 0;
        _exerciseTicker?.cancel();
      }
    });
    if (result.moved) _saveProgress();
  }

  void _removeSessionItem(int i) {
    setState(() => _s.removeItem(i));
    _saveProgress();
  }

  Future<void> _removeExerciseWithProgramChoice(int itemIdx) async {
    if (itemIdx < 0 || itemIdx >= _s.items.length) {
      return;
    }
    final si = _s.items[itemIdx];
    final wodItem = si.wodItem;
    if (wodItem is! StandaloneWodExercise) {
      return;
    }

    final templateExerciseId = wodItem.entry.templateExercise.id;
    final hasProgramEntry = !si.isAdHoc && templateExerciseId > 0;
    final choice = await _showProgramChangeScopeSheet(
      title: 'Remove ${wodItem.entry.exercise.name}?',
      message: hasProgramEntry
          ? 'Remove it only from this workout, or save the removal to the program so future sessions skip it too.'
          : 'This exercise was added only for this workout, so removing it will not change the program.',
      temporaryLabel: 'Just for this workout',
      temporaryIcon: Icons.delete_sweep_outlined,
      permanentLabel: 'Save to program permanently',
      permanentIcon: Icons.playlist_remove_rounded,
      permanentColor: context.colors.danger,
      showPermanent: hasProgramEntry,
    );
    if (!mounted || choice == null) {
      return;
    }

    final sessionItemId = si.id;
    if (choice == _ProgramChangeScope.permanent && hasProgramEntry) {
      await ref
          .read(databaseProvider)
          .programsDao
          .deleteWodTemplateExercise(templateExerciseId);
      if (!mounted) {
        return;
      }
    }
    final currentIndex = _s.items.indexWhere((item) => item.id == sessionItemId);
    if (currentIndex != -1) {
      _removeSessionItem(currentIndex);
    }
  }

  /// Removes a single exercise from a circuit (session-only). Removing the last
  /// remaining exercise removes the whole circuit item. Keeps the circuit cursor
  /// (`_s.circuitExerciseIdx`) consistent when the active circuit is edited.
  void _removeCircuitExercise(int itemIdx, int exIdx) {
    var changed = false;
    setState(() => changed = _s.removeCircuitExercise(itemIdx, exIdx));
    if (changed) _saveProgress();
  }

  /// Removes an entire circuit item from this session (session-only).
  void _removeCircuit(int itemIdx) {
    if (itemIdx < 0 || itemIdx >= _s.items.length) return;
    if (_s.items[itemIdx].wodItem is! WodCircuit) return;
    _removeSessionItem(itemIdx);
  }

  // ── Action sheets ─────────────────────────────────────────────────────────────

  /// The circuit's name as its card shows it.
  String _circuitTitle(WodCircuit circuit) =>
      circuit.name != null && circuit.name!.isNotEmpty ? circuit.name! : 'Circuit';

  /// Title of an action menu: the exercise or circuit it acts on.
  String _sessionItemTitle(SessionItem item) => switch (item.wodItem) {
        StandaloneWodExercise(:final entry) => entry.exercise.name,
        final WodCircuit circuit => _circuitTitle(circuit),
      };

  void _showExerciseActions(BuildContext context, int itemIdx) {
    final si = _s.items[itemIdx];
    final wodItem = si.wodItem;
    final standalone = wodItem is StandaloneWodExercise ? wodItem.entry : null;
    showAppSheet<void>(
      context,
      builder: (ctx) => AppSheet(
        title: _sessionItemTitle(si),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (standalone != null)
              ActionTile(icon: Icons.notes_rounded, label: 'Notes',
                  onTap: () { Navigator.pop(ctx); _showExerciseNotesSheet(standalone); }),
            ActionTile(icon: Icons.swap_horiz_rounded, label: 'Swap exercise',
                onTap: () { Navigator.pop(ctx); _showSwapExerciseSheet(itemIdx); }),
            ActionTile(icon: Icons.add_rounded, label: 'Add exercise',
                onTap: () { Navigator.pop(ctx); _showAddExerciseSheet(itemIdx + 1); }),
            ActionTile(icon: Icons.skip_next_rounded, label: 'Skip exercise',
                onTap: () { Navigator.pop(ctx); _skipExercise(itemIdx); }),
            if (wodItem is StandaloneWodExercise)
              ActionTile(icon: Icons.delete_outline_rounded, label: 'Remove', color: context.colors.danger,
                  onTap: () { Navigator.pop(ctx); _removeExerciseWithProgramChoice(itemIdx); }),
          ]),
      ),
    );
  }

  void _showCircuitExerciseActions(BuildContext context, int itemIdx, int exIdx) {
    final circuit = _s.items[itemIdx].wodItem as WodCircuit;
    final entry = circuit.exercises[exIdx];
    final isLastInCircuit = circuit.exercises.length <= 1;
    showAppSheet<void>(
      context,
      builder: (ctx) => AppSheet(
        title: entry.exercise.name,
        subtitle: _circuitTitle(circuit),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
            ActionTile(icon: Icons.notes_rounded, label: 'Notes',
                onTap: () { Navigator.pop(ctx); _showExerciseNotesSheet(entry); }),
            ActionTile(icon: Icons.swap_horiz_rounded, label: 'Swap exercise',
                onTap: () { Navigator.pop(ctx); _showSwapCircuitExerciseSheet(itemIdx, exIdx); }),
            ActionTile(
                icon: Icons.delete_outline_rounded,
                label: isLastInCircuit ? 'Remove (last · removes circuit)' : 'Remove from circuit',
                color: context.colors.danger,
                onTap: () { Navigator.pop(ctx); _removeCircuitExercise(itemIdx, exIdx); }),
          ]),
      ),
    );
  }

  void _showCircuitActions(BuildContext context, int itemIdx) {
    showAppSheet<void>(
      context,
      builder: (ctx) => AppSheet(
        title: _sessionItemTitle(_s.items[itemIdx]),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
            ActionTile(icon: Icons.add_rounded, label: 'Add exercise',
                onTap: () { Navigator.pop(ctx); _showAddExerciseSheet(itemIdx + 1); }),
            ActionTile(icon: Icons.skip_next_rounded, label: 'Skip circuit',
                onTap: () { Navigator.pop(ctx); _skipExercise(itemIdx); }),
            ActionTile(icon: Icons.delete_outline_rounded, label: 'Remove circuit', color: context.colors.danger,
                onTap: () { Navigator.pop(ctx); _removeCircuit(itemIdx); }),
          ]),
      ),
    );
  }

  void _showExerciseNotesSheet(WodExerciseEntry entry) {
    showAppSheet<void>(
      context,
      builder: (_) => ExerciseNotesSheet(
        exerciseId: entry.templateExercise.exerciseId,
        exerciseName: entry.exercise.name,
      ),
    );
  }

  // ── Swap exercise ─────────────────────────────────────────────────────────────

  void _showSwapExerciseSheet(int itemIdx) {
    final original = _s.items[itemIdx].wodItem;
    if (original is! StandaloneWodExercise) {
      _showSwapExercisePicker(null, null, onSwap: (e) => _swapExercise(itemIdx, e));
      return;
    }
    final entry = original.entry;
    showAppSheet<void>(
      context,
      builder: (_) => ExerciseSwapSheet(
        exerciseId: entry.templateExercise.exerciseId,
        exerciseName: entry.exercise.name,
        onVariationSelected: (exercise) {
          Navigator.pop(context);
          _swapExercise(itemIdx, exercise);
        },
        onOtherExercise: () {
          Navigator.pop(context);
          _showSwapExercisePicker(
            entry.templateExercise.exerciseId,
            entry.exercise.name,
            onSwap: (e) => _swapExercise(itemIdx, e),
          );
        },
      ),
    );
  }

  void _showSwapExercisePicker(
    int? originalExerciseId,
    String? originalExerciseName, {
    required void Function(Exercise) onSwap,
  }) {
    showAppSheet<void>(
      context,
      builder: (_) => ExerciseLibrarySheet(
        title: 'Choose replacement',
        onSelected: (exercise) {
          Navigator.pop(context);
          if (originalExerciseId == null ||
              originalExerciseName == null ||
              exercise.id == originalExerciseId) {
            onSwap(exercise);
            return;
          }
          _showAddVariationPrompt(
            originalExerciseId,
            originalExerciseName,
            exercise,
            onSwap: onSwap,
          );
        },
      ),
    );
  }

  void _showAddVariationPrompt(
    int originalExerciseId,
    String originalExerciseName,
    Exercise exercise, {
    required void Function(Exercise) onSwap,
  }) {
    showAppSheet<void>(
      context,
      builder: (ctx) => AppSheet(
        title: 'Save as variation?',
        primary: Column(mainAxisSize: MainAxisSize.min, children: [
          PrimaryButton(
            icon: Icons.playlist_add_rounded,
            label: 'Swap and save variation',
            onPressed: () async {
                  final navigator = Navigator.of(ctx);
                  final messenger = ScaffoldMessenger.of(context);
                  await ref
                      .read(databaseProvider)
                      .exerciseVariationsDao
                      .addVariation(originalExerciseId, exercise.id);
                  if (!mounted) {
                    return;
                  }
                  navigator.pop();
                  onSwap(exercise);
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        '${exercise.name} saved as a variation of '
                        '$originalExerciseName',
                      ),
                    ),
                  );
            },
          ),
          const SizedBox(height: AppSpace.sm),
          SecondaryButton(
            label: 'Swap once',
            onPressed: () {
              Navigator.pop(ctx);
              onSwap(exercise);
            },
          ),
        ]),
        child: Text(
          'Save ${exercise.name} as a variation of '
          '$originalExerciseName so it appears as a quick swap next time.',
          style: ctx.type.body.copyWith(color: ctx.colors.textMuted),
        ),
      ),
    );
  }

  void _swapExercise(int itemIdx, Exercise exercise) {
    final original = _s.items[itemIdx].wodItem;
    if (original is! StandaloneWodExercise) return;
    final origEntry = original.entry;
    final origTe = origEntry.templateExercise;
    final fakeTe = WodTemplateExercise(
      id: _s.newSyntheticTemplateExerciseId(),
      wodTemplateId: widget.result.wodTemplate.id,
      exerciseId: exercise.id,
      sortOrder: itemIdx,
      targetSets: origTe.targetSets,
      repRangeMin: origTe.repRangeMin,
      repRangeMax: origTe.repRangeMax,
      notes: origTe.notes,
      restSeconds: original.restSeconds,
      restBetweenSetsSeconds: origTe.restBetweenSetsSeconds,
      targetRpe: origTe.targetRpe,
      targetRir: origTe.targetRir,
      syncId: '',
      updatedAt: DateTime.now().toUtc(),
    );
    final newEntry = WodExerciseEntry(
      templateExercise: fakeTe, exercise: exercise, suggestion: WeightSuggestion.noHistory,
    );
    // Remember what this slot was originally (survives repeated swaps); swapping
    // back to the original clears it.
    final oldItem = _s.items[itemIdx];
    final baseId = oldItem.originalExerciseId ?? origEntry.templateExercise.exerciseId;
    final originalExercise = baseId == origEntry.templateExercise.exerciseId
        ? origEntry.exercise
        : widget.result.allExercises
            .map((e) => e.exercise)
            .where((e) => e.id == baseId)
            .firstOrNull;
    final trackOriginal = baseId != exercise.id;
    setState(() {
      _s.items[itemIdx] = SessionItem(
        id: oldItem.id,
        wodItem: StandaloneWodExercise(entry: newEntry, restSeconds: original.restSeconds),
        isAdHoc: true,
        originalExerciseId: trackOriginal ? baseId : null,
      );
      _swapHistory.remove(oldItem.id);
      _s.setData[newEntry.templateExercise.id] = List.generate(origEntry.templateExercise.targetSets, (_) => SetData(weightKg: 0, reps: 0));
      _lastSets[exercise.id] = [];
      _prData[exercise.id] = null;
      if (itemIdx == _s.currentItemIdx) { _s.currentSetIdx = 0; _s.circuitExerciseIdx = 0; }
    });
    _loadExerciseHistory(exercise.id);
    _loadSwapHistory(oldItem.id, exercise, trackOriginal ? (baseId, originalExercise) : null);
    _saveProgress();
  }

  /// Builds up to 2 most relevant [ExerciseHistory] tabs across [current],
  /// its linked variations, and any swapped-from [original] exercise:
  /// - Always puts the single most recently performed exercise in the family
  ///   first (marked [ExerciseHistory.isLastDone] = true).
  /// - When another family member also has history, includes [current] if
  ///   [current] itself was logged, otherwise the 2nd most recent variation.
  Future<List<ExerciseHistory>> _buildFamilyHistories(
    Exercise current, [
    (int, Exercise?)? original,
  ]) async {
    final db = ref.read(databaseProvider);
    final candidatesById = <int, ({String name, ExerciseTrackingMode mode})>{
      current.id: (name: current.name, mode: current.mode),
    };

    final curVars = await db.exerciseVariationsDao.getVariations(current.id);
    for (final v in curVars) {
      candidatesById.putIfAbsent(v.id, () => (name: v.name, mode: v.mode));
    }

    if (original != null) {
      final origEx = original.$2;
      candidatesById.putIfAbsent(
        original.$1,
        () => (
          name: origEx?.name ?? 'Original',
          mode: origEx?.mode ?? current.mode,
        ),
      );
      final origVars =
          await db.exerciseVariationsDao.getVariations(original.$1);
      for (final v in origVars) {
        candidatesById.putIfAbsent(v.id, () => (name: v.name, mode: v.mode));
      }
    }

    final logged = <({
      int exerciseId,
      String name,
      ExerciseTrackingMode mode,
      int sessionId,
      DateTime date,
      List<WorkoutSet> sets,
    })>[];

    for (final entry in candidatesById.entries) {
      final last = await db.setsDao.getLastSessionSetsForExercise(entry.key);
      if (last != null && last.sets.isNotEmpty) {
        logged.add((
          exerciseId: entry.key,
          name: entry.value.name,
          mode: entry.value.mode,
          sessionId: last.sessionId,
          date: last.date,
          sets: last.sets,
        ));
      }
    }

    if (logged.isEmpty) return const [];

    logged.sort((a, b) {
      final cmp = b.date.compareTo(a.date);
      return cmp != 0 ? cmp : b.sessionId.compareTo(a.sessionId);
    });

    final mostRecent = logged.first;
    final selected = [mostRecent];

    if (logged.length >= 2) {
      final currentMatch = logged
          .where((e) =>
              e.exerciseId == current.id &&
              e.exerciseId != mostRecent.exerciseId)
          .firstOrNull;
      selected.add(currentMatch ?? logged[1]);
    }

    return [
      for (int i = 0; i < selected.length; i++)
        ExerciseHistory(
          name: selected[i].name,
          date: selected[i].date,
          sets: selected[i].sets,
          trackingMode: selected[i].mode,
          isLastDone: i == 0,
          isVariation: selected[i].exerciseId != current.id,
        ),
    ];
  }

  /// Loads the variation/swap family history for a standalone slot's "Last" panel.
  Future<void> _loadSwapHistory(int itemId, Exercise current, (int, Exercise?)? original) async {
    final histories = await _buildFamilyHistories(current, original);
    if (!mounted) return;
    // Ignore if the slot was swapped again while loading.
    final stillCurrent = _s.items.any((si) =>
        si.id == itemId &&
        si.wodItem is StandaloneWodExercise &&
        (si.wodItem as StandaloneWodExercise).entry.templateExercise.exerciseId == current.id);
    if (!stillCurrent) return;
    setState(() => _swapHistory[itemId] = histories);
  }

  Future<void> _loadCircuitVariationHistory(
      Exercise current, [(int, Exercise?)? original]) async {
    final histories = await _buildFamilyHistories(current, original);
    if (!mounted) return;
    setState(() => _circuitVariationHistory[current.id] = histories);
  }

  void _showSwapCircuitExerciseSheet(int itemIdx, int exIdx) {
    final circuit = _s.items[itemIdx].wodItem as WodCircuit;
    final entry = circuit.exercises[exIdx];
    showAppSheet<void>(
      context,
      builder: (_) => ExerciseSwapSheet(
        exerciseId: entry.templateExercise.exerciseId,
        exerciseName: entry.exercise.name,
        onVariationSelected: (exercise) {
          Navigator.pop(context);
          _swapCircuitExercise(itemIdx, exIdx, exercise);
        },
        onOtherExercise: () {
          Navigator.pop(context);
          _showSwapExercisePicker(
            entry.templateExercise.exerciseId,
            entry.exercise.name,
            onSwap: (e) => _swapCircuitExercise(itemIdx, exIdx, e),
          );
        },
      ),
    );
  }

  void _swapCircuitExercise(int itemIdx, int exIdx, Exercise newExercise) {
    final circuit = _s.items[itemIdx].wodItem as WodCircuit;
    final original = circuit.exercises[exIdx];
    final origTe = original.templateExercise;
    final fakeTe = WodTemplateExercise(
      id: _s.newSyntheticTemplateExerciseId(),
      wodTemplateId: widget.result.wodTemplate.id,
      exerciseId: newExercise.id,
      sortOrder: exIdx,
      groupId: circuit.groupId,
      targetSets: circuit.rounds,
      repRangeMin: origTe.repRangeMin,
      repRangeMax: origTe.repRangeMax,
      notes: origTe.notes,
      restSeconds: origTe.restSeconds,
      restBetweenSetsSeconds: origTe.restBetweenSetsSeconds,
      targetRpe: origTe.targetRpe,
      targetRir: origTe.targetRir,
      syncId: '',
      updatedAt: DateTime.now().toUtc(),
    );
    final newEntry = WodExerciseEntry(
      templateExercise: fakeTe, exercise: newExercise, suggestion: WeightSuggestion.noHistory,
    );
    final newExercises = List<WodExerciseEntry>.from(circuit.exercises);
    newExercises[exIdx] = newEntry;
    final newCircuit = WodCircuit(
      groupId: circuit.groupId, name: circuit.name, rounds: circuit.rounds,
      restBetweenExercisesSeconds: circuit.restBetweenExercisesSeconds,
      restBetweenRoundsSeconds: circuit.restBetweenRoundsSeconds,
      exercises: newExercises,
    );
    setState(() {
      _s.items[itemIdx] = SessionItem(id: _s.items[itemIdx].id, wodItem: newCircuit, isAdHoc: _s.items[itemIdx].isAdHoc);
      _s.setData[fakeTe.id] = List.generate(circuit.rounds, (_) => SetData(weightKg: 0, reps: 0));
      _lastSets[newExercise.id] = [];
      _prData[newExercise.id] = null;
      if (itemIdx == _s.currentItemIdx && exIdx == _s.circuitExerciseIdx) _s.currentSetIdx = 0;
    });
    _loadExerciseHistory(newExercise.id);
    _loadCircuitVariationHistory(
      newExercise,
      original.exercise.id != newExercise.id
          ? (original.exercise.id, original.exercise)
          : null,
    );
    _saveProgress();
  }

  Future<void> _loadExerciseHistory(int exerciseId) async {
    final db = ref.read(databaseProvider);
    var referenceSets = await db.setsDao.getLastSetsForExerciseInWod(
      exerciseId,
      widget.result.wodTemplate.id,
    );
    if (referenceSets.isEmpty) {
      final anySession =
          await db.setsDao.getLastSessionSetsForExercise(exerciseId);
      if (anySession != null) {
        referenceSets = anySession.sets;
      }
    }

    final pr = await db.setsDao.getPersonalRecord(exerciseId);
    final prDuration = await db.setsDao.getPersonalRecordDuration(exerciseId);
    final bestReps = pr != null && pr > 0
        ? await db.setsDao.getBestRepsAtWeight(exerciseId, pr)
        : await db.setsDao.getBestRepsAtWeight(exerciseId, 0.0);

    if (!mounted) return;
    setState(() {
      _lastSets[exerciseId] = referenceSets;
      _prData[exerciseId] = pr;
      _prDurationData[exerciseId] = prDuration;
      if (bestReps > 0) {
        _prBestReps[exerciseId] = bestReps;
      } else {
        _prBestReps.remove(exerciseId);
      }

      // Recompute WeightSuggestion & pre-fill untouched 0/0 sets for any
      // standalone or circuit slot using this exercise when history exists.
      final matched = <(WodTemplateExercise, Exercise, WeightSuggestion)>[];

      for (int i = 0; i < _s.items.length; i++) {
        final si = _s.items[i];
        switch (si.wodItem) {
          case StandaloneWodExercise(:final entry, :final restSeconds):
            if (entry.templateExercise.exerciseId == exerciseId) {
              final te = entry.templateExercise;
              final suggestion = computeExerciseSuggestion(
                mode: entry.exercise.mode,
                lastSets: referenceSets,
                repRangeMin: te.repRangeMin,
                repRangeMax: te.repRangeMax,
                targetRir: effectiveRir(te.targetRir, te.targetRpe),
              );
              matched.add((te, entry.exercise, suggestion));
              si.wodItem = StandaloneWodExercise(
                entry: WodExerciseEntry(
                  templateExercise: te,
                  exercise: entry.exercise,
                  suggestion: suggestion,
                ),
                restSeconds: restSeconds,
              );
            }
          case WodCircuit():
            final c = si.wodItem as WodCircuit;
            var changed = false;
            final updatedExercises = <WodExerciseEntry>[];
            for (final exEntry in c.exercises) {
              if (exEntry.templateExercise.exerciseId == exerciseId) {
                final te = exEntry.templateExercise;
                final suggestion = computeExerciseSuggestion(
                  mode: exEntry.exercise.mode,
                  lastSets: referenceSets,
                  repRangeMin: te.repRangeMin,
                  repRangeMax: te.repRangeMax,
                  targetRir: effectiveRir(te.targetRir, te.targetRpe),
                );
                matched.add((te, exEntry.exercise, suggestion));
                updatedExercises.add(WodExerciseEntry(
                  templateExercise: te,
                  exercise: exEntry.exercise,
                  suggestion: suggestion,
                ));
                changed = true;
              } else {
                updatedExercises.add(exEntry);
              }
            }
            if (changed) {
              si.wodItem = WodCircuit(
                groupId: c.groupId,
                name: c.name,
                rounds: c.rounds,
                restBetweenExercisesSeconds: c.restBetweenExercisesSeconds,
                restBetweenRoundsSeconds: c.restBetweenRoundsSeconds,
                exercises: updatedExercises,
              );
            }
        }
      }

      // Pre-fill each untouched slot of this exercise from its history.
      for (final (te, ex, sug) in referenceSets.isEmpty ? const <(WodTemplateExercise, Exercise, WeightSuggestion)>[] : matched) {
        final existingSets = _s.setData[te.id];
        final untouched = existingSets != null &&
            existingSets.every(
              (s) => s.weightKg == 0 && s.reps == 0 && s.durationSeconds == 0,
            );
        if (untouched) {
          final isTimed = ex.isTimedMode;
          final isBw = ex.isBodyweightReps;
          _s.setData[te.id] = List.generate(existingSets.length, (idx) {
            if (idx < referenceSets.length) {
              final ls = referenceSets[idx];
              return SetData(
                weightKg: (isTimed || isBw) ? 0.0 : ls.weightKg,
                reps: isTimed ? 0 : (sug.suggestedReps ?? ls.reps),
                durationSeconds: isTimed
                    ? (sug.suggestedDurationSeconds ??
                        ls.durationSeconds ??
                        te.repRangeMin)
                    : 0,
              );
            }
            if (idx == 0 && !isTimed) {
              return SetData(
                weightKg: isBw ? 0.0 : (sug.suggestedKg ?? 0.0),
                reps: sug.suggestedReps ?? (te.repRangeMax * 0.8).round(),
              );
            }
            if (isTimed) {
              return SetData(
                weightKg: 0,
                reps: 0,
                durationSeconds: sug.suggestedDurationSeconds ?? te.repRangeMin,
              );
            }
            return SetData(weightKg: 0, reps: 0);
          });
        }
      }
    });
    if (referenceSets.isNotEmpty) {
      await _saveProgress();
    }
  }

  Future<_ProgramChangeScope?> _showProgramChangeScopeSheet({
    required String title,
    required String message,
    required String temporaryLabel,
    required IconData temporaryIcon,
    required String permanentLabel,
    required IconData permanentIcon,
    Color? permanentColor,
    bool showPermanent = true,
  }) {
    return showAppSheet<_ProgramChangeScope>(
      context,
      builder: (ctx) => AppSheet(
        title: title,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(message, style: ctx.type.body.copyWith(color: ctx.colors.textMuted)),
          const SizedBox(height: AppSpace.sm),
          ActionTile(
            icon: temporaryIcon,
            label: temporaryLabel,
            onTap: () => Navigator.pop(ctx, _ProgramChangeScope.temporary),
          ),
          if (showPermanent)
            ActionTile(
              icon: permanentIcon,
              label: permanentLabel,
              color: permanentColor,
              onTap: () => Navigator.pop(ctx, _ProgramChangeScope.permanent),
            ),
        ]),
      ),
    );
  }

  String? _programOrderKeyForSessionItem(SessionItem item) {
    switch (item.wodItem) {
      case StandaloneWodExercise(:final entry):
        final id = entry.templateExercise.id;
        return !item.isAdHoc && id > 0 ? 'e:$id' : null;
      case WodCircuit(:final groupId):
        return groupId > 0 ? 'g:$groupId' : null;
    }
  }

  Future<WodTemplateExercise> _insertProgramExercise(
    int insertAt,
    Exercise exercise,
    int sets,
    int repMin,
    int repMax,
  ) async {
    final db = ref.read(databaseProvider);
    final id = await db.programsDao.insertWodTemplateExercise(
      WodTemplateExercisesCompanion(
        wodTemplateId: Value(widget.result.wodTemplate.id),
        exerciseId: Value(exercise.id),
        groupId: const Value(null),
        sortOrder: Value(insertAt + 1),
        targetSets: Value(sets),
        repRangeMin: Value(repMin),
        repRangeMax: Value(repMax),
      ),
    );
    return _moveProgramExerciseToSessionPosition(id, insertAt);
  }

  Future<WodTemplateExercise> _moveProgramExerciseToSessionPosition(
    int templateExerciseId,
    int insertAt,
  ) async {
    final db = ref.read(databaseProvider);
    final safeInsertAt = insertAt.clamp(0, _s.items.length).toInt();
    final standaloneExercises =
        await db.programsDao.getTemplateExercises(widget.result.wodTemplate.id);
    final groups = await db.programsDao.getGroupsForWod(widget.result.wodTemplate.id);
    final orderItems = <_ProgramOrderItem>[
      for (final exercise in standaloneExercises) _ProgramOrderItem.exercise(exercise),
      for (final group in groups) _ProgramOrderItem.group(group),
    ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    final newKey = 'e:$templateExerciseId';
    final newItemIndex = orderItems.indexWhere((item) => item.key == newKey);
    if (newItemIndex == -1) {
      throw StateError('Inserted exercise was not found in the WOD template.');
    }
    final newItem = orderItems.removeAt(newItemIndex);

    String? previousKey;
    for (int i = safeInsertAt - 1; i >= 0; i--) {
      previousKey = _programOrderKeyForSessionItem(_s.items[i]);
      if (previousKey != null) {
        break;
      }
    }

    String? nextKey;
    for (int i = safeInsertAt; i < _s.items.length; i++) {
      nextKey = _programOrderKeyForSessionItem(_s.items[i]);
      if (nextKey != null) {
        break;
      }
    }

    var targetIndex = orderItems.length;
    if (nextKey != null) {
      final nextIndex = orderItems.indexWhere((item) => item.key == nextKey);
      if (nextIndex != -1) {
        targetIndex = nextIndex;
      }
    } else if (previousKey != null) {
      final previousIndex = orderItems.indexWhere((item) => item.key == previousKey);
      if (previousIndex != -1) {
        targetIndex = previousIndex + 1;
      }
    } else {
      targetIndex = 0;
    }

    orderItems.insert(targetIndex, newItem);
    await _rewriteProgramOrder(orderItems);
    return (await db.programsDao.getTemplateExercises(widget.result.wodTemplate.id))
        .firstWhere((exercise) => exercise.id == templateExerciseId);
  }

  Future<void> _rewriteProgramOrder(List<_ProgramOrderItem> orderItems) async {
    final db = ref.read(databaseProvider);
    for (int i = 0; i < orderItems.length; i++) {
      final sortOrder = i + 1;
      final orderItem = orderItems[i];
      final exercise = orderItem.exercise;
      if (exercise != null) {
        if (exercise.sortOrder == sortOrder) {
          continue;
        }
        await db.programsDao.updateWodTemplateExercise(
          WodTemplateExercisesCompanion(
            id: Value(exercise.id),
            wodTemplateId: Value(exercise.wodTemplateId),
            exerciseId: Value(exercise.exerciseId),
            groupId: Value(exercise.groupId),
            sortOrder: Value(sortOrder),
            targetSets: Value(exercise.targetSets),
            repRangeMin: Value(exercise.repRangeMin),
            repRangeMax: Value(exercise.repRangeMax),
            notes: Value(exercise.notes),
            restSeconds: Value(exercise.restSeconds),
            restBetweenSetsSeconds: Value(exercise.restBetweenSetsSeconds),
            targetRpe: Value(exercise.targetRpe),
            targetRir: Value(exercise.targetRir),
            videoUrl: Value(exercise.videoUrl),
          ),
        );
        continue;
      }

      final group = orderItem.group;
      if (group != null && group.sortOrder != sortOrder) {
        await db.programsDao.updateGroup(
          WodExerciseGroupsCompanion(
            id: Value(group.id),
            wodTemplateId: Value(group.wodTemplateId),
            sortOrder: Value(sortOrder),
            name: Value(group.name),
            rounds: Value(group.rounds),
            restBetweenExercisesSeconds: Value(group.restBetweenExercisesSeconds),
            restBetweenRoundsSeconds: Value(group.restBetweenRoundsSeconds),
          ),
        );
      }
    }
  }

  // ── Add exercise ──────────────────────────────────────────────────────────────

  void _showAddExerciseSheet(int insertAt) {
    showAppSheet<void>(
      context,
      builder: (_) => ExerciseLibrarySheet(
        title: 'Add exercise',
        onSelected: (exercise) { Navigator.pop(context); _showAddExerciseConfig(insertAt, exercise); },
      ),
    );
  }

  void _showAddExerciseConfig(int insertAt, Exercise exercise) {
    int sets = 3, repMax = 12, durationSecs = 30;
    final isTimed = exercise.isTimedMode;
    showAppSheet<void>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) => AppSheet(
          title: exercise.name,
          subtitle: 'Configure for this session',
          primary: PrimaryButton(
            label: 'Add to workout',
            onPressed: () {
              Navigator.pop(ctx);
              _addExerciseWithProgramChoice(
                insertAt, exercise, sets,
                isTimed ? durationSecs : (repMax * 0.8).round(),
                isTimed ? durationSecs : repMax,
              );
            },
          ),
          child: isTimed
              ? Row(children: [
                  Expanded(child: ConfigStepper(label: 'Sets', value: sets, min: 1, max: 10, onChanged: (v) => setM(() => sets = v))),
                  const SizedBox(width: AppSpace.md),
                  Expanded(child: ConfigStepper(label: 'Duration (s)', value: durationSecs, min: 5, max: 600, step: 5, onChanged: (v) => setM(() => durationSecs = v))),
                ])
              : Row(children: [
                  Expanded(child: ConfigStepper(label: 'Sets', value: sets, min: 1, max: 10, onChanged: (v) => setM(() => sets = v))),
                  const SizedBox(width: AppSpace.md),
                  Expanded(child: ConfigStepper(label: 'Reps', value: repMax, min: 1, max: 100, onChanged: (v) => setM(() => repMax = v))),
                ]),
        ),
      ),
    );
  }

  Future<void> _addExerciseWithProgramChoice(
    int insertAt,
    Exercise exercise,
    int sets,
    int repMin,
    int repMax,
  ) async {
    final choice = await _showProgramChangeScopeSheet(
      title: 'Add ${exercise.name}?',
      message: 'Add it only to this workout, or save it to the program so it appears in future sessions too.',
      temporaryLabel: 'Just for this workout',
      temporaryIcon: Icons.add_circle_outline_rounded,
      permanentLabel: 'Save to program permanently',
      permanentIcon: Icons.playlist_add_rounded,
    );
    if (!mounted || choice == null) {
      return;
    }

    if (choice == _ProgramChangeScope.temporary) {
      _insertAdHocExercise(insertAt, exercise, sets, repMin, repMax);
      return;
    }

    final templateExercise =
        await _insertProgramExercise(insertAt, exercise, sets, repMin, repMax);
    if (!mounted) {
      return;
    }
    _insertSessionExercise(insertAt, exercise, templateExercise, isAdHoc: false);
  }

  void _insertAdHocExercise(int insertAt, Exercise exercise, int sets, int repMin, int repMax) {
    final fakeTe = WodTemplateExercise(
      id: _s.newSyntheticTemplateExerciseId(),
      wodTemplateId: widget.result.wodTemplate.id,
      exerciseId: exercise.id,
      sortOrder: insertAt,
      targetSets: sets,
      repRangeMin: repMin,
      repRangeMax: repMax,
      syncId: '',
      updatedAt: DateTime.now().toUtc(),
    );
    _insertSessionExercise(insertAt, exercise, fakeTe, isAdHoc: true);
  }

  void _insertSessionExercise(
    int insertAt,
    Exercise exercise,
    WodTemplateExercise templateExercise, {
    required bool isAdHoc,
  }) {
    final entry = WodExerciseEntry(
      templateExercise: templateExercise, exercise: exercise, suggestion: WeightSuggestion.noHistory,
    );
    final si = SessionItem(id: _s.newItemId(), wodItem: StandaloneWodExercise(entry: entry, restSeconds: null), isAdHoc: isAdHoc);
    final safeInsertAt = insertAt.clamp(0, _s.items.length).toInt();
    setState(() {
      _s.items.insert(safeInsertAt, si);
      _s.setData[templateExercise.id] = List.generate(templateExercise.targetSets, (_) => SetData(weightKg: 0, reps: 0));
      _lastSets[exercise.id] = [];
      _prData[exercise.id] = null;
      if (_s.allExercisesDone) {
        // All previous exercises were finished — make the new item active.
        _s.currentItemIdx = safeInsertAt;
        _s.currentSetIdx = 0;
        _s.allExercisesDone = false;
      } else if (safeInsertAt < _s.currentItemIdx) {
        // Inserting before the current item shifts it forward.
        _s.currentItemIdx++;
      }
      // insertAt >= _s.currentItemIdx and not all done → new item is upcoming,
      // current item stays active (user will reach it naturally).
    });
    _loadExerciseHistory(exercise.id);
    _loadSwapHistory(si.id, exercise, null);
    _saveProgress();
  }

  // ── Build ─────────────────────────────────────────────────────────────────────

  /// Key of the exercise whose coaching notes were last auto-shown, so each
  /// exercise pops its notes once when it becomes the active one.
  String? _coachingNotesShownKey;
  /// Keys of each card's (i) icon (by SessionItem.id) so the notes popover can
  /// animate out of it.
  final Map<int, GlobalKey> _infoIconKeys = {};

  /// Pops the coaching notes sheet when an exercise becomes the active one
  /// (including the first exercise when the workout starts).
  void _maybeShowCoachingNotes() {
    if (!mounted || _loading || _showResumePrompt || _countingDown ||
        _s.allExercisesDone || _s.items.isEmpty ||
        _s.currentItemIdx >= _s.items.length) {
      return;
    }
    final entry = _s.currentEntry;
    final key = '${_s.currentItemIdx}:${entry.templateExercise.exerciseId}';
    if (key == _coachingNotesShownKey) return;
    // Wait (retried on next build) if another sheet/dialog is on top.
    if (ModalRoute.of(context)?.isCurrent != true) return;
    _coachingNotesShownKey = key;
    final notes = entry.templateExercise.notes;
    if (notes == null || notes.trim().isEmpty) return;
    ExerciseCard.showCoachingNotes(context, entry, entry.templateExercise,
        anchorKey: _infoIconKeys[_s.items[_s.currentItemIdx].id]);
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowCoachingNotes());
    final totalItems = _s.items.length;
    // _s.currentItemIdx stays on the last item once everything is done, so fill
    // the bar completely in that case.
    final progressValue = totalItems == 0
        ? 0.0
        : _s.allExercisesDone ? 1.0 : _s.currentItemIdx / totalItems;

    final c = context.colors;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final headerMeta = () {
      final prefix = widget.result.isFlashWorkout
          ? 'Flash workout'
          : 'Week ${widget.result.weekNumberInProgram}';
      if (_loading || _s.items.isEmpty) return prefix;
      final circuit = _s.currentCircuit;
      if (circuit != null) {
        final name = (circuit.name != null && circuit.name!.isNotEmpty) ? circuit.name! : 'Circuit';
        return '$prefix · $name · Round ${_s.currentSetIdx + 1}/${circuit.rounds}';
      }
      final ts = _s.currentEntry.templateExercise.targetSets;
      return '$prefix · Set ${_s.currentSetIdx + 1}/$ts';
    }();

    return Scaffold(
      backgroundColor: c.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScreenHeader.pushed(
            title: widget.result.wodTemplate.name,
            meta: headerMeta,
            trailing: _saving
                ? SizedBox.square(
                    dimension: 44,
                    child: Center(
                      child: SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
                      ),
                    ),
                  )
                : TextAction(
                    label: 'Finish',
                    large: true,
                    onPressed: _canFinish ? _reviewAndFinish : null,
                  ),
          ),
          // Workout progress (exercises done / total).
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.sm),
            child: ProgressBar(value: progressValue),
          ),
          // Rest timer: slides in above the list while resting.
          AnimatedSize(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: (_resting && !_loading && _s.items.isNotEmpty)
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.xs, AppSpace.gutter, AppSpace.xs),
                    child: RestPill(
                      secondsLeft: _restSecondsLeft,
                      totalSeconds: _restTotalSeconds,
                      nextLabel: _restNextLabel(),
                      onSkip: _skipRest,
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          Expanded(
            child: Stack(
              children: [
                if (_loading)
                  const Center(child: CircularProgressIndicator())
                else
                  ReorderableListView.builder(
                    padding: EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.sm, AppSpace.gutter, AppSpace.xl + bottomInset),
                    buildDefaultDragHandles: false,
                    onReorder: _onReorder,
                    proxyDecorator: (child, _, _) => Material(type: MaterialType.transparency, child: child),
                    footer: _s.items.isEmpty
                        ? null
                        : Padding(
                            key: const ValueKey('finish-workout'),
                            padding: const EdgeInsets.only(top: AppSpace.md),
                            child: PrimaryButton(
                              label: 'Finish workout',
                              onPressed: _canFinish ? _reviewAndFinish : null,
                            ),
                          ),
                    itemCount: _s.items.length,
                    itemBuilder: (_, itemIdx) {
                      final state = _s.cardStateFor(itemIdx);
                      final si = _s.items[itemIdx];
                      return Padding(
                        key: ValueKey(si.id),
                        padding: const EdgeInsets.only(bottom: AppSpace.cardGap),
                        child: switch (si.wodItem) {
                          StandaloneWodExercise(:final entry) => ExerciseCard(
                              entry: entry,
                              cardState: state,
                              itemIndex: itemIdx,
                              dragIndex: state == CardState.completed ? null : itemIdx,
                              setData: _s.setData[entry.templateExercise.id] ?? [],
                              currentSetIdx: itemIdx == _s.currentItemIdx ? _s.currentSetIdx : si.savedSetIdx,
                              lastSets: _lastSets[entry.templateExercise.exerciseId] ?? [],
                              prKg: _prData[entry.templateExercise.exerciseId],
                              prDurationSeconds: _prDurationData[entry.templateExercise.exerciseId],
                              skippedSets: si.skippedSets,
                              isAdHoc: si.isAdHoc,
                              historyTabs: _swapHistory[si.id] ?? const [],
                              infoIconKey: _infoIconKeys.putIfAbsent(si.id, () => GlobalKey()),
                              onShowFigure: () => showExerciseMediaSheet(context, entry.exercise),
                              timedRunning: itemIdx == _s.currentItemIdx ? _timedRunning : false,
                              timedElapsed: itemIdx == _s.currentItemIdx ? _timedElapsed : 0,
                              timedStopped: itemIdx == _s.currentItemIdx ? _timedStopped : false,
                              historyExpanded: _historyExpanded[entry.templateExercise.exerciseId] ?? false,
                              onToggleHistory: () => setState(() {
                                final id = entry.templateExercise.exerciseId;
                                _historyExpanded[id] = !(_historyExpanded[id] ?? false);
                              }),
                              onSetDataChanged: (setIdx, data) => _onSetChanged(entry.templateExercise.id, setIdx, data),
                              onDoneSet: itemIdx == _s.currentItemIdx ? _onDoneSet : null,
                              onStartTimer: itemIdx == _s.currentItemIdx ? _startExerciseTimer : null,
                              onStopTimer: itemIdx == _s.currentItemIdx ? _stopExerciseTimer : null,
                              onSkipSet: (setIdx) => _skipSet(itemIdx, setIdx),
                              onEditSet: (setIdx) => _editSet(context, itemIdx, setIdx),
                              onShowActions: () => _showExerciseActions(context, itemIdx),
                            ),
                          WodCircuit() => CircuitCard(
                              circuit: si.wodItem as WodCircuit,
                              cardState: state,
                              itemIndex: itemIdx,
                              dragIndex: state == CardState.completed ? null : itemIdx,
                              currentItemIdx: _s.currentItemIdx,
                              currentSetIdx: _s.currentSetIdx,
                              currentCircuitExIdx: _s.circuitExerciseIdx,
                              setData: _s.setData,
                              lastSets: _lastSets,
                              prData: _prData,
                              prDurationData: _prDurationData,
                              historyTabsByExerciseId: _circuitVariationHistory,
                              historyExpanded: _historyExpanded,
                              onToggleHistory: (exerciseId) => setState(() {
                                _historyExpanded[exerciseId] = !(_historyExpanded[exerciseId] ?? false);
                              }),
                              onSetDataChanged: _onSetChanged,
                              onDoneSet: itemIdx == _s.currentItemIdx ? _onDoneSet : null,
                              onStartTimer: itemIdx == _s.currentItemIdx ? _startExerciseTimer : null,
                              onStopTimer: itemIdx == _s.currentItemIdx ? _stopExerciseTimer : null,
                              onShowCircuitActions: () => _showCircuitActions(context, itemIdx),
                              onShowExerciseActions: (exIdx) => _showCircuitExerciseActions(context, itemIdx, exIdx),
                              onEditRound: (exIdx, round) => _editCircuitRound(context, itemIdx, exIdx, round),
                              timedRunning: itemIdx == _s.currentItemIdx ? _timedRunning : false,
                              timedElapsed: itemIdx == _s.currentItemIdx ? _timedElapsed : 0,
                              timedStopped: itemIdx == _s.currentItemIdx ? _timedStopped : false,
                            ),
                        },
                      );
                    },
                  ),
                if (_showResumePrompt && !_loading)
                  ResumePromptOverlay(
                    savedAtMs: _savedAtMs,
                    onResume: _resumeWorkout,
                    onRestart: _restartWorkout,
                    onDiscard: _discardWorkout,
                  ),
                if (_countingDown && !_loading && _s.items.isNotEmpty)
                  CountdownOverlay(
                    secondsLeft: _countdownLeft,
                    exerciseName: _s.currentEntry.exercise.name,
                    setLabel: _s.circuitContext ?? 'Set ${_s.currentSetIdx + 1} / ${_s.currentEntry.templateExercise.targetSets}',
                    circuitNextLabel: _s.circuitNextLabel,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// "Next: Barbell Row · set 3" (circuits: "Next: Circuit · Round 2 / 3")
  /// for the rest timer.
  String _restNextLabel() {
    if (_s.items.isEmpty || _s.currentItemIdx >= _s.items.length) return '';
    final circuitContext = _s.circuitContext;
    if (circuitContext != null) return 'Next: $circuitContext';
    final entry = _s.currentEntry;
    return 'Next: ${entry.exercise.name} · set ${_s.currentSetIdx + 1}';
  }
}

class _EditSetSheet extends StatefulWidget {
  final String title;
  final String exerciseName;
  final bool isTimed;
  final ExerciseTrackingMode trackingMode;
  final SetData current;

  const _EditSetSheet({
    required this.title,
    required this.exerciseName,
    this.isTimed = false,
    ExerciseTrackingMode? trackingMode,
    required this.current,
  }) : trackingMode = trackingMode ??
            (isTimed
                ? ExerciseTrackingMode.timed
                : ExerciseTrackingMode.weightedReps);

  @override
  State<_EditSetSheet> createState() => _EditSetSheetState();
}

class _EditSetSheetState extends State<_EditSetSheet> {
  /// A `meta` label above a field (the theme's floating label would sit on
  /// the focus ring).
  Widget _fieldLabel(BuildContext context, String label) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: AppSpace.xs),
        child: Text(label, style: context.type.meta),
      );

  late final TextEditingController weightCtrl;
  late final TextEditingController secondaryCtrl;

  @override
  void initState() {
    super.initState();
    final current = widget.current;
    weightCtrl = TextEditingController(text: current.weightKg > 0 ? fmtW(current.weightKg) : '');
    secondaryCtrl = TextEditingController(
        text: widget.isTimed
            ? (current.durationSeconds > 0 ? '${current.durationSeconds}' : '')
            : (current.reps > 0 ? '${current.reps}' : ''));
  }

  @override
  void dispose() {
    weightCtrl.dispose();
    secondaryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext ctx) {
    final isTimed = widget.trackingMode == ExerciseTrackingMode.timed;
    final showWeight = widget.trackingMode == ExerciseTrackingMode.weightedReps;
    final current = widget.current;
    return AppSheet(
      title: widget.title,
      subtitle: widget.exerciseName,
      trailing: TextAction(
        label: 'Cancel',
        onPressed: () => Navigator.pop(ctx),
      ),
      primary: PrimaryButton(
        label: 'Save',
        onPressed: () {
          final w = double.tryParse(weightCtrl.text.replaceAll(',', '.')) ?? current.weightKg;
          final s = int.tryParse(secondaryCtrl.text);
          Navigator.pop(ctx, SetData(
            weightKg: showWeight ? w : 0,
            reps: isTimed ? 0 : (s ?? current.reps),
            durationSeconds: isTimed ? (s ?? current.durationSeconds) : 0,
            rir: current.rir,
          ));
        },
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (showWeight) ...[
          _fieldLabel(context, 'Weight (kg)'),
          TextField(
            key: const ValueKey('edit-set-Weight (kg)'),
            controller: weightCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            autofocus: true,
            style: context.type.body,
          ),
          const SizedBox(height: AppSpace.md),
        ],
        _fieldLabel(context, isTimed ? 'Duration (seconds)' : 'Reps'),
        TextField(
          key: ValueKey('edit-set-${isTimed ? 'Duration (seconds)' : 'Reps'}'),
          controller: secondaryCtrl,
          keyboardType: TextInputType.number,
          autofocus: !showWeight,
          style: context.type.body,
        ),
      ]),
    );
  }
}
