import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' show Value;
import '../../database/app_database.dart';
import '../../database/daos/fasting_mappers.dart';
import '../../services/feature_flags.dart';
import '../../services/notification_service.dart';
import '../../services/screen_wake_lock.dart';
import '../../services/workout_progress_store.dart';
import '../../services/personal_record_detection.dart';
import '../../models/exercise_tracking_mode.dart';
import '../../models/next_wod_result.dart';
import '../../models/weight_suggestion.dart';
import '../../models/wod_item.dart';
import '../../providers/database_provider.dart';
import '../../providers/fasted_training_providers.dart';
import '../../providers/fasting_providers.dart';
import '../../providers/next_workout_provider.dart';
import '../../utils/fasting_calculations.dart';
import '../../utils/rir_conversion.dart';
import '../../theme/app_theme.dart';
import '../../widgets/exercise_media.dart';
import '../../widgets/ui/ui.dart';
import 'active_session_controller.dart';
import 'models/session_models.dart';
import 'audio/session_sound_player.dart';
import 'session_formatters.dart';
import 'widgets/session_common.dart';
import 'widgets/config_stepper.dart';
import 'widgets/exercise_library_sheet.dart';
import 'widgets/exercise_notes_sheet.dart';
import 'widgets/exercise_swap_sheet.dart';
import 'widgets/finish_view.dart';
import 'widgets/circuit_strip.dart';
import 'widgets/hold_view.dart';
import 'widgets/lift_view.dart';
import 'widgets/numeric_keypad.dart';
import 'widgets/plan_sheet.dart';
import 'widgets/rest_view.dart';
import 'widgets/rir_row.dart';
import 'widgets/session_top_bar.dart';
import 'widgets/set_up_view.dart';
import 'widgets/stage_motion.dart';
import 'widgets/ready_view.dart';
import 'widgets/countdown_overlay.dart';
import 'widgets/coaching_note_popover.dart';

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
    with WidgetsBindingObserver, TickerProviderStateMixin {
  // ── Data maps ─────────────────────────────────────────────────────────────────
  /// Session items, logged values, cursors and the rules that move them.
  /// Replaced by a fresh one on "Start over".
  ActiveSessionController _s = ActiveSessionController();
  final Map<int, List<WorkoutSet>> _lastSets = {};
  final Map<int, double?> _prData = {};
  final Map<int, int> _prBestReps = {};
  final Map<int, int?> _prDurationData = {};

  bool _loading = true;
  bool _saving = false;

  // ── Stage ──────────────────────────────────────────────────────────────────────
  /// The flood level of the current stage (session spec §7 "The flood"):
  /// Rest drains it from the remaining share to 0, Hold fills it from 0 to 1
  /// over the target. One controller, so only the flood's clip repaints
  /// between the once-a-second rebuilds.
  late final AnimationController _level = AnimationController(vsync: this);

  /// How long the rise at the start of the current Rest or Set up lasts
  /// (motion spec §5): the level runs [RiseThenDrain] and is still rising
  /// while its elapsed time is under this. Null when the level only drains.
  Duration? _riseLength;

  // ── Stage motion (motion spec §5) ──────────────────────────────────────────────
  /// The stage views fade in over [AppMotion.quick] on a stage change. One
  /// controller, so both copies under the flood show the same frame.
  late final AnimationController _viewFade =
      AnimationController(vsync: this, value: 1);

  /// The chalk over Ready after Start or Resume: rises to 1, then drains
  /// back to 0 from the first stage.
  late final AnimationController _reveal = AnimationController(vsync: this);

  /// True while the chalk is on screen (rising or draining).
  bool _revealing = false;

  /// True while the chalk rises: input is ignored, for this part only.
  bool _revealRising = false;

  /// The last Ready view built, and the one held on screen under the rising
  /// chalk (the session has already started; the view swaps at full).
  Widget? _lastReady;
  Widget? _heldReady;

  /// The set the Rest stage reports on ("Set 2 logged", "New best"), and
  /// the one its RIR row writes to. Null after a resume into a rest.
  _LoggedSet? _lastLogged;


  late final ScreenWakeLock _wakeLock = ref.read(screenWakeLockProvider);

  /// Set for a moment after Done, so a double tap on a workout without rest
  /// (Lift follows Lift at once) does not log the next set too.
  bool _doneGuard = false;
  Timer? _doneGuardTimer;
  static const Duration _doneGuardTime = Duration(milliseconds: 400);

  // ── Plan and Finish ────────────────────────────────────────────────────────────
  /// Bumped on every [setState], so an open plan sheet rebuilds with the new
  /// items in the same frame (a reorder that waited a frame would snap back).
  final ValueNotifier<int> _planRevision = ValueNotifier(0);

  /// True while the plan sheet is open, so a second tap does not stack one.
  bool _planOpen = false;

  /// The newest best set of each exercise this session (live or edited),
  /// by exercise id, for the Finish view. Values are read from the
  /// controller, so later edits show.
  final Map<int, _LoggedSet> _newBests = {};

  /// True when Finish directly follows the last set: only then does it ask
  /// for that set's RIR (spec §5 "RIR").
  bool _finishFollowsSet = false;

  /// Volume of the last session of this workout, loaded when Finish opens;
  /// null when there is none.
  double? _priorVolume;

  /// When Finish was entered, so its time stops there.
  DateTime? _finishedAt;

  @override
  void setState(VoidCallback fn) {
    final before = _shownStage;
    super.setState(fn);
    _planRevision.value++;
    final after = _shownStage;
    if (before != after) _fadeInStage(before, after);
  }

  /// Fades the new stage's view in (motion spec §5, `quick`). Leaving or
  /// arriving on Ready does not fade: Ready has its own arrival, and Start
  /// swaps under the chalk. A set change inside Lift is no stage change.
  void _fadeInStage(SessionStage before, SessionStage after) {
    if (_loading ||
        before == SessionStage.ready ||
        after == SessionStage.ready ||
        AppMotion.reduced(context)) {
      _viewFade.value = 1;
      return;
    }
    _viewFade.duration = AppMotion.quick;
    _viewFade.forward(from: 0);
  }

  // ── Stage timer (Rest and Set up) ──────────────────────────────────────────────
  /// Ticks the countdown of the Rest or Set up stage, whichever is up.
  Timer? _stageTimer;
  int _stageSecondsLeft = 90;
  int _stageTotalSeconds = 90;
  DateTime? _stageEndsAt;

  bool get _resting => _s.stage == SessionStage.rest;
  bool get _settingUp => _s.stage == SessionStage.setUp;

  /// The Set up that follows the current rest (spec §3: set-up time is
  /// added to the rest), in seconds; 0 when the rest leads back to Lift.
  int _setupAfterRest = 0;

  /// True while a Set up that directly follows a logged set is up: only
  /// then does it ask for that set's RIR (spec §5 "RIR").
  bool _setUpFollowsSet = false;

  /// The newest note of the exercise being set up, by exercise id; loaded
  /// when Set up starts.
  ({int exerciseId, String? note})? _setUpNote;

  // ── Exercise timer ─────────────────────────────────────────────────────────────
  Timer? _exerciseTicker;
  int _timedElapsed = 0;
  int _holdTargetSeconds = 0;
  bool _timedRunning = false;
  bool _timedStopped = false;

  // ── Audio ──────────────────────────────────────────────────────────────────────
  final SessionSoundPlayer _sound = SessionSoundPlayer();

  // ── Circuit autopilot ──────────────────────────────────────────────────────────
  bool _countingDown = false;
  int _countdownLeft = 3;
  Timer? _countdownTimer;
  DateTime? _exerciseStartTime;

  // ── Ready ──────────────────────────────────────────────────────────────────────
  /// True while Ready shows its resume form: the saved progress is applied
  /// to [_s] (so the rows show what was logged), but the session has not
  /// resumed yet. Nothing is saved or notified until Resume.
  bool _resumeForm = false;

  /// When the saved progress was saved, for "Paused 25 min ago".
  int? _savedAtMs;

  /// True on Ready, before Start or Resume: nothing is logged, saved or
  /// notified, and no coaching note pops (spec 2026-12-05 §3).
  bool get _onReady => _resumeForm || _s.stage == SessionStage.ready;

  // ── Lifecycle ─────────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_wakeLock.enable());
    _load();
    _sound.load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_wakeLock.disable());
    _stageTimer?.cancel();
    _exerciseTicker?.cancel();
    _countdownTimer?.cancel();
    _doneGuardTimer?.cancel();
    _level.dispose();
    _viewFade.dispose();
    _reveal.dispose();
    _planRevision.dispose();
    _sound.dispose();
    NotificationService.cancelRestTimerAlert();
    NotificationService.cancelWorkoutStatus();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      unawaited(_wakeLock.disable());
      return;
    }
    if (state != AppLifecycleState.resumed) return;
    unawaited(_wakeLock.enable());
    if ((_resting || _settingUp) && _stageEndsAt != null) {
      final endedAt = _stageEndsAt!;
      final remaining = endedAt.difference(DateTime.now()).inSeconds;
      if (remaining <= 0) {
        _stageTimer?.cancel();
        _stageEndsAt = null;
        if (_resting) {
          NotificationService.cancelRestTimerAlert();
          _sound.playBeep();
          // The set-up ran on from the rest's end while the app was away.
          _enterStageAfterRest(restEndedAt: endedAt);
        } else {
          _sound.playGoSound();
          _enterLift(afterSetUp: true);
        }
      } else {
        setState(() => _stageSecondsLeft = remaining);
        _drainLevel(remaining);
      }
    }
  }

  // ── Load ──────────────────────────────────────────────────────────────────────

  Future<void> _load() async {
    final db = ref.read(databaseProvider);
    final wodId = widget.result.wodTemplate.id;

    for (final entry in widget.result.allExercises) {
      final exerciseId = entry.templateExercise.exerciseId;
      _lastSets[exerciseId] =
          await db.setsDao.getLastSetsForExerciseInWod(exerciseId, wodId);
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
    }

    _seedSession();

    final saved =
        await WorkoutProgressStore.load(widget.result.wodTemplate.id);
    if (!mounted) return;
    if (saved == null) {
      // A new session: Ready, with nothing saved or notified until Start.
      setState(() => _loading = false);
      return;
    }
    _savedAtMs = saved.savedAtMs;
    _s.applyProgress(saved);
    if (widget.autoResume) {
      // The Resume button on a card already was the decision: straight to
      // the saved stage.
      _s.startedAtMs ??= DateTime.now().millisecondsSinceEpoch;
      await _refreshAllPrBaselines(notify: false);
      if (!mounted) return;
      setState(() => _loading = false);
      _restoreStage();
    } else {
      setState(() {
        _loading = false;
        _resumeForm = true;
      });
    }
  }

  /// Fills [_s] with the planned items and their prefilled set values (from
  /// the last session and the suggestions), as a new session begins.
  void _seedSession() {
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
      final lastSets = _lastSets[te.exerciseId] ?? const <WorkoutSet>[];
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

    _s.addPlannedItems(widget.result);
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

  /// Checks the set just logged against the session's PR maps (updating
  /// them, as before) and says whether it is a new best and what it beats.
  /// Null when it is not a new best.
  ({String? beats})? _detectNewBest(WodExerciseEntry entry, SetData logged) {
    final exerciseId = entry.templateExercise.exerciseId;
    switch (entry.exercise.mode) {
      case ExerciseTrackingMode.weightedReps:
        if (logged.reps <= 0) return null;
        final oldKg = _prData[exerciseId];
        final oldReps = _prBestReps[exerciseId];
        if (!_checkPrAndUpdate(exerciseId, logged.weightKg, logged.reps)) {
          return null;
        }
        return (
          beats: oldKg != null && oldKg > 0
              ? 'Beats ${fmtW(oldKg)} kg × ${oldReps ?? 0}'
              : null,
        );
      case ExerciseTrackingMode.bodyweightReps:
        if (logged.reps <= 0) return null;
        final oldReps = _prBestReps[exerciseId];
        if (logged.reps <= (oldReps ?? 0)) return null;
        _prBestReps[exerciseId] = logged.reps;
        return (beats: oldReps != null && oldReps > 0 ? 'Beats $oldReps reps' : null);
      case ExerciseTrackingMode.timed:
        if (logged.durationSeconds <= 0) return null;
        final oldSec = _prDurationData[exerciseId];
        if (!_checkDurationPrAndUpdate(exerciseId, logged.durationSeconds)) {
          return null;
        }
        return (
          beats: oldSec != null && oldSec > 0 ? 'Beats ${fmtSec(oldSec)}' : null,
        );
    }
  }

  /// Logs the set at the cursor and moves the loop on (session spec §3):
  /// Rest when the outcome has one, Set up when the next set is a different
  /// exercise and there is no rest, otherwise straight back to Lift. A new
  /// best turns the rest's flood to `best` and plays the chime; nothing is
  /// shown on top and nothing waits for a tap.
  void _onDoneSet() {
    if (_loading || _s.items.isEmpty || _s.allExercisesDone) return;
    if (_doneGuard) return;
    _armDoneGuard();
    // Hold → Rest (or Set up): the flood rises from where the hold left it.
    final riseFrom = _s.stage == SessionStage.hold ? _level.value : 0.0;
    final entry = _s.currentEntry;
    final slotId = entry.templateExercise.id;
    final setIdx = _s.currentSetIdx;
    final isCircuit = _s.isCircuit;
    final logged = _s.setData[slotId]?[setIdx];
    final best = logged == null ? null : _detectNewBest(entry, logged);

    late final DoneSetOutcome outcome;
    setState(() {
      outcome = _s.advanceAfterDoneSet(
        defaultRestSeconds: widget.result.wodTemplate.restSeconds,
        setupSeconds: widget.result.wodTemplate.setupSeconds,
      );
      _resetTimedSet();
      _lastLogged = _LoggedSet(
        entry: entry,
        slotId: slotId,
        setIdx: setIdx,
        isCircuit: isCircuit,
        isNewBest: best != null,
        beats: best?.beats,
      );
      if (best != null) {
        _newBests[entry.templateExercise.exerciseId] = _lastLogged!;
      }
    });
    if (best != null) unawaited(_sound.playMilestoneChime());

    _setupAfterRest = outcome.setupSeconds;
    switch (outcome.nextStage) {
      case SessionStage.rest:
        _startRest(outcome.restStageSeconds, riseFrom: riseFrom);
      case SessionStage.setUp:
        _setupAfterRest = 0;
        _startSetUp(outcome.setupSeconds, followsSet: true, riseFrom: riseFrom);
      case SessionStage.finish:
        _enterFinish(followsSet: true);
      case SessionStage.ready:
      case SessionStage.lift:
      case SessionStage.hold:
        _enterLift();
    }
  }

  /// Ignores Done for [_doneGuardTime], so the second tap of a double tap
  /// (on Done, or on Start and Resume, which sit where Done is) does not
  /// log a set.
  void _armDoneGuard() {
    _doneGuard = true;
    _doneGuardTimer?.cancel();
    _doneGuardTimer = Timer(_doneGuardTime, () => _doneGuard = false);
  }

  void _resetTimedSet() {
    _timedRunning = false;
    _timedStopped = false;
    _timedElapsed = 0;
    _exerciseTicker?.cancel();
  }

  /// Writes [rir] to the set the Rest (or the save view) reports on. "5+"
  /// stores 5; `rpe` is derived from it when the session is stored.
  void _setLoggedRir(int rir) {
    final logged = _lastLogged;
    if (logged == null) return;
    final sets = _s.setData[logged.slotId];
    if (sets == null || logged.setIdx >= sets.length) return;
    final d = sets[logged.setIdx];
    setState(() {
      sets[logged.setIdx] = SetData(
        weightKg: d.weightKg,
        reps: d.reps,
        durationSeconds: d.durationSeconds,
        rir: rir.toDouble(),
      );
    });
    unawaited(_saveProgress());
  }

  // ── Stages ────────────────────────────────────────────────────────────────────

  /// Back to Lift for the set at the cursor. In a circuit, a timed station
  /// starts itself: at once after a Set up ([afterSetUp], whose last ticks
  /// and go sound are the count-in), otherwise after the 3-2-1 countdown
  /// (the autopilot).
  void _enterLift({bool afterSetUp = false}) {
    _stageTimer?.cancel();
    _stageEndsAt = null;
    _setupAfterRest = 0;
    _setUpFollowsSet = false;
    _level.stop();
    _level.value = 0;
    setState(() => _s.enterStage(SessionStage.lift));
    unawaited(_saveProgress());
    _updateNotification();
    if (afterSetUp &&
        _s.isCircuit &&
        !_s.allExercisesDone &&
        _s.currentEntry.exercise.isTimedMode) {
      _startExerciseTimer();
      return;
    }
    Future.delayed(const Duration(milliseconds: 200), () {
      if (mounted) _maybeAutoStartCountdown();
    });
  }

  /// Where the loop goes when a rest ends: Set up when one follows the rest
  /// (counted from [restEndedAt], default now, so a set-up that ran out
  /// while the app was away goes straight on to Lift), otherwise Lift.
  void _enterStageAfterRest({DateTime? restEndedAt}) {
    final setup = _setupAfterRest;
    _setupAfterRest = 0;
    if (setup <= 0) {
      _enterLift();
      return;
    }
    final endsAt = (restEndedAt ?? DateTime.now()).add(Duration(seconds: setup));
    final left = (endsAt.difference(DateTime.now()).inMilliseconds / 1000).ceil();
    if (left <= 0) {
      _enterLift(afterSetUp: true);
      return;
    }
    _startSetUp(left, total: setup);
  }

  // ── Set up ────────────────────────────────────────────────────────────────────

  /// Starts the Set up stage for the set at the cursor: [seconds] to go,
  /// out of [total] (default [seconds]). The white level drains like a
  /// rest's; at zero the go sound plays and Lift follows (spec §3, §5).
  ///
  /// The chalk rises from [riseFrom] to full first (motion spec §5); the
  /// rise is taken out of the drain, so the set-up ends when it always did.
  void _startSetUp(
    int seconds, {
    int? total,
    bool followsSet = false,
    double riseFrom = 0,
  }) {
    _stageTimer?.cancel();
    final endsAt = DateTime.now().add(Duration(seconds: seconds));
    _stageEndsAt = endsAt;
    setState(() {
      _stageTotalSeconds = max(total ?? seconds, seconds);
      _stageSecondsLeft = seconds;
      _setUpFollowsSet = followsSet;
      _s.enterStage(SessionStage.setUp, endsAtMs: endsAt.millisecondsSinceEpoch);
    });
    _level.value = riseFrom;
    _drainLevel(seconds, rise: AppMotion.of(context, AppMotion.rise));
    unawaited(_saveProgress());
    _updateNotification();
    final next = _s.upcomingSet;
    if (next != null) unawaited(_loadSetUpNote(next.exerciseId));
    _startStageTicker();
  }

  /// "I'm ready": ends the set-up now. Ignored for a moment after Done, so
  /// the second tap of a double tap does not skip the set-up it opened.
  void _endSetUp() {
    if (!_settingUp || _doneGuard) return;
    _stageTimer?.cancel();
    _enterLift(afterSetUp: true);
  }

  void _onSetUpComplete() {
    _stageTimer?.cancel();
    _stageEndsAt = null;
    _sound.playGoSound();
    _enterLift(afterSetUp: true);
  }

  /// Loads the newest note of [exerciseId] for the Set up view.
  Future<void> _loadSetUpNote(int exerciseId) async {
    final notes =
        await ref.read(databaseProvider).exerciseNotesDao.getNotesForExercise(exerciseId);
    if (!mounted) return;
    final text = notes.isEmpty ? null : notes.first.note.trim();
    setState(() => _setUpNote = (
          exerciseId: exerciseId,
          note: text == null || text.isEmpty ? null : text,
        ));
  }

  /// The set-up that follows a rest resumed after an app kill, where the
  /// outcome of the set before it is gone: the rule of
  /// [ActiveSessionController.advanceAfterDoneSet] read back from the
  /// cursor. A rest that ends at the start of a new item leads into the
  /// workout's set-up time, unless the item before it ended on the same
  /// exercise; a rest inside an item (between sets or rounds) has none.
  int _setupAfterResumedRest() {
    final next = _s.upcomingSet;
    if (next == null) return 0;
    final itemIdx = next.itemIdx;
    final atItemStart = switch (_s.items[itemIdx].wodItem) {
      StandaloneWodExercise(:final entry) => next.setIdx ==
          _s.nextNonSkippedSet(itemIdx, 0, entry.templateExercise.targetSets),
      WodCircuit() => next.setIdx == 0 && next.circuitExerciseIdx == 0,
    };
    if (!atItemStart) return 0;
    var prev = itemIdx - 1;
    while (prev >= 0 && _s.items[prev].skipped) {
      prev--;
    }
    if (prev < 0) return 0;
    final prevExerciseId = switch (_s.items[prev].wodItem) {
      StandaloneWodExercise(:final entry) => entry.templateExercise.exerciseId,
      WodCircuit(:final exercises) => exercises.last.templateExercise.exerciseId,
    };
    if (prevExerciseId == next.exerciseId) return 0;
    final setup = widget.result.wodTemplate.setupSeconds;
    return setup > 0 ? setup : 0;
  }

  // ── Rest timer ────────────────────────────────────────────────────────────────

  /// Starts the Rest stage: [seconds] to go. The flood rises from
  /// [riseFrom] (0 from Lift, the hold's level from Hold) to full, then
  /// drains linearly for the time left (motion spec §5); the rest still
  /// ends [seconds] from now.
  void _startRest(int seconds, {double riseFrom = 0}) {
    _stageTimer?.cancel();
    final endsAt = DateTime.now().add(Duration(seconds: seconds));
    _stageEndsAt = endsAt;
    setState(() {
      _stageTotalSeconds = seconds;
      _stageSecondsLeft = seconds;
      _s.enterStage(SessionStage.rest, endsAtMs: endsAt.millisecondsSinceEpoch);
    });
    _level.value = riseFrom;
    _drainLevel(seconds, rise: AppMotion.of(context, AppMotion.rise));
    unawaited(_saveProgress());
    _updateNotification();
    NotificationService.scheduleRestTimerAlert(
      endsAt: endsAt,
      title: 'Rest complete!',
      body: _getCurrentRestLabel(),
    );
    _startStageTicker();
  }

  /// Ticks the Rest or Set up countdown once a second, with the last-ten
  /// ticks, and ends the stage at zero. Counted by ticks so the countdown
  /// and the level move together; the end time is re-read when the app
  /// comes back to the foreground.
  void _startStageTicker() {
    _stageTimer?.cancel();
    _stageTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) { t.cancel(); return; }
      final left = _stageSecondsLeft - 1;
      if (left <= 0) {
        t.cancel();
        setState(() => _stageSecondsLeft = 0);
        if (_settingUp) {
          _onSetUpComplete();
        } else {
          _onRestComplete();
        }
        return;
      }
      if (left <= 10) _sound.playTick();
      setState(() => _stageSecondsLeft = left);
    });
  }

  /// Drains the flood from the share of the stage still left to empty over
  /// [seconds]. With a [rise], the level first rises from where it is to
  /// that share (`weight`) and drains over what is left of [seconds], so it
  /// is empty at the same moment either way (motion spec §4 "Timers stay
  /// honest"). Without one, it jumps to the share.
  void _drainLevel(int seconds, {Duration rise = Duration.zero}) {
    _level.stop();
    _riseLength = null;
    if (_stageTotalSeconds <= 0 || seconds <= 0) {
      _level.value = 0;
      return;
    }
    final peak = (seconds / _stageTotalSeconds).clamp(0.0, 1.0);
    final total = Duration(seconds: seconds);
    if (rise <= Duration.zero || rise >= total) {
      _level.value = peak;
      _level.animateTo(0, duration: total, curve: Curves.linear);
      return;
    }
    _riseLength = rise;
    _level.animateWith(RiseThenDrain(
      from: _level.value,
      peak: peak,
      rise: rise,
      total: total,
    ));
  }

  /// What is left of the rise the level is in, or zero when it has risen.
  Duration _riseLeft() {
    final length = _riseLength;
    if (length == null || !_level.isAnimating) return Duration.zero;
    final elapsed = _level.lastElapsedDuration ?? Duration.zero;
    return elapsed < length ? length - elapsed : Duration.zero;
  }

  /// −15 / +15 on the rest or the set-up. The total grows when the stage
  /// outgrows it, so the level never overfills. Down to zero ends the stage.
  void _adjustRest(int delta) {
    if (!_resting && !_settingUp) return;
    final stage = _s.stage;
    final left = (_stageSecondsLeft + delta).clamp(0, 3600);
    if (left <= 0) {
      if (stage == SessionStage.setUp) {
        _stageTimer?.cancel();
        _enterLift(afterSetUp: true);
      } else {
        _skipRest();
      }
      return;
    }
    final endsAt = DateTime.now().add(Duration(seconds: left));
    _stageEndsAt = endsAt;
    setState(() {
      _stageSecondsLeft = left;
      if (left > _stageTotalSeconds) _stageTotalSeconds = left;
      _s.enterStage(stage, endsAtMs: endsAt.millisecondsSinceEpoch);
    });
    // During the rise, the level keeps rising (now to the new share) for
    // what is left of it, then drains to the new end.
    _drainLevel(left, rise: _riseLeft());
    unawaited(_saveProgress());
    _updateNotification();
    if (stage != SessionStage.rest) return;
    NotificationService.scheduleRestTimerAlert(
      endsAt: endsAt,
      title: 'Rest complete!',
      body: _getCurrentRestLabel(),
    );
  }

  void _skipRest() {
    _stageTimer?.cancel();
    NotificationService.cancelRestTimerAlert();
    _enterStageAfterRest();
  }

  // ── Exercise timer ────────────────────────────────────────────────────────────

  /// The hold's target: the set's time, or the slot's minimum when the set
  /// has none.
  int _holdTarget() {
    final entry = _s.currentEntry;
    final sets = _s.setData[entry.templateExercise.id];
    final d = sets != null && _s.currentSetIdx < sets.length
        ? sets[_s.currentSetIdx].durationSeconds
        : 0;
    return d > 0 ? d : entry.templateExercise.repRangeMin;
  }

  /// Starts the Hold stage: the level rises to the target and the set stops
  /// itself there (session spec §3).
  void _startExerciseTimer() {
    if (_timedRunning || _s.items.isEmpty || _s.allExercisesDone) return;
    _exerciseTicker?.cancel();
    _exerciseStartTime = DateTime.now();
    final target = _holdTarget();
    setState(() {
      _timedElapsed = 0;
      _timedRunning = true;
      _timedStopped = false;
      _holdTargetSeconds = target;
      _s.enterStage(SessionStage.hold);
    });
    _level.stop();
    _level.value = 0;
    if (target > 0) {
      _level.animateTo(1,
          duration: Duration(seconds: target), curve: Curves.linear);
    }
    _updateNotification();
    _exerciseTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _timedElapsed++);
      if (_holdTargetSeconds > 0 && _timedElapsed >= _holdTargetSeconds) {
        _stopExerciseTimer();
      }
    });
  }

  void _stopExerciseTimer() {
    if (!_timedRunning) return;
    _exerciseTicker?.cancel();
    _level.stop();
    final slotId = _s.currentEntry.templateExercise.id;
    setState(() {
      _timedRunning = false;
      _timedStopped = true;
      _s.setData[slotId]![_s.currentSetIdx] = SetData(weightKg: 0, reps: 0, durationSeconds: _timedElapsed);
    });
    _sound.playDoneSound();
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted && _timedStopped) _onDoneSet();
    });
  }

  // ── Audio ─────────────────────────────────────────────────────────────────────

  void _onRestComplete() {
    _stageTimer?.cancel();
    _stageEndsAt = null;
    _sound.playBeep();
    NotificationService.showRestCompleteAlert(
      title: 'Rest complete!',
      body: _getCurrentRestLabel(),
    );
    _enterStageAfterRest();
  }

  void _maybeAutoStartCountdown() {
    if (!_s.isCircuit || _s.allExercisesDone) return;
    if (_resting || _countingDown || _timedRunning || _timedStopped) return;
    if (_s.stage != SessionStage.lift) return;
    if (_onReady) return;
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

  /// Shows the stage on the workout-status notification (session spec §4
  /// "Notification"): state only, no actions. Rest and Set up count down to
  /// the stage's end; a hold counts up.
  void _updateNotification() {
    if (_loading || _s.items.isEmpty || _onReady) return;
    final next = _s.upcomingSet;
    String title;
    String body;
    int? chronoMs;
    var countDown = false;

    if (_s.stage == SessionStage.finish || _s.allExercisesDone) {
      title = 'Finish · ${widget.result.wodTemplate.name}';
      body = 'All sets done';
    } else if (next == null) {
      // The cursor is on a skipped item for a moment: name the workout only.
      title = widget.result.wodTemplate.name;
      body = '';
    } else if (_resting) {
      title = 'Rest · ${next.entry.exercise.name}';
      body = 'Next · ${_notificationSetLine(next)}';
      chronoMs = _stageEndsAt?.millisecondsSinceEpoch;
      countDown = chronoMs != null;
    } else if (_settingUp) {
      title = 'Set up · ${next.entry.exercise.name}';
      body = 'Next · ${_notificationSetLine(next)}';
      chronoMs = _stageEndsAt?.millisecondsSinceEpoch;
      countDown = chronoMs != null;
    } else if (_countingDown) {
      title = next.entry.exercise.name;
      body = 'Get ready · ${_unitOf(next)} ${next.setNumber} of ${next.totalSets}';
    } else if (_timedRunning) {
      title = next.entry.exercise.name;
      body = '${_capitalised(_unitOf(next))} ${next.setNumber} of ${next.totalSets} · hold';
      chronoMs = _exerciseStartTime?.millisecondsSinceEpoch;
    } else {
      title = next.entry.exercise.name;
      body = _capitalised(_notificationSetLine(next));
    }

    NotificationService.showWorkoutStatus(
      title: title, body: body, chronoMs: chronoMs, chronoCountDown: countDown,
    );
  }

  static String _unitOf(UpcomingSet next) =>
      next.circuitExerciseIdx != null ? 'round' : 'set';

  static String _capitalised(String s) =>
      s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

  /// "set 3 of 3 · 82.5 kg × 8" (the values left out when the set has none).
  static String _notificationSetLine(UpcomingSet next) {
    final values = next.values;
    final load =
        values == null ? '' : _fmtValues(next.entry.exercise.mode, values);
    return [
      '${_unitOf(next)} ${next.setNumber} of ${next.totalSets}',
      if (load.isNotEmpty) load,
    ].join(' · ');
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


  /// Saves the progress; nothing is saved on Ready (spec 2026-12-05 §3).
  Future<void> _saveProgress() async {
    if (_onReady) return;
    await WorkoutProgressStore.save(
      widget.result.wodTemplate.id,
      _s.toProgress(savedAtMs: DateTime.now().millisecondsSinceEpoch),
    );
  }


  Future<void> _clearProgress() =>
      WorkoutProgressStore.clear(widget.result.wodTemplate.id);

  /// Start on Ready: the moment the workout begins. The clock starts, the
  /// first notification shows and the first progress is saved.
  void _startWorkout() {
    if (_loading || _resumeForm) return;
    var started = false;
    setState(() {
      started = _s.start();
      if (started) _holdReadyForReveal();
    });
    if (!started) return; // A second tap.
    _playReveal();
    _armDoneGuard();
    unawaited(HapticFeedback.heavyImpact());
    unawaited(_sound.playGoSound());
    _updateNotification();
    unawaited(_saveProgress());
  }

  /// Resume on Ready's resume form: back to the saved stage, with the
  /// elapsed time carried over (a blob without a start time counts from
  /// now).
  Future<void> _resumeWorkout() async {
    if (_loading || !_resumeForm) return;
    _s.startedAtMs ??= DateTime.now().millisecondsSinceEpoch;
    setState(() {
      _holdReadyForReveal();
      _resumeForm = false;
    });
    _playReveal();
    _armDoneGuard();
    unawaited(HapticFeedback.heavyImpact());
    unawaited(_sound.playGoSound());
    _restoreStage();
    // The session's logged sets count towards the bests from here on.
    await _refreshAllPrBaselines();
  }

  /// Keeps the Ready view on screen while the chalk rises over it (motion
  /// spec §5 "Start"): the session starts on the press, the view swaps when
  /// the chalk is full. Under reduced motion it swaps at once. Call inside
  /// the [setState] that starts the session.
  void _holdReadyForReveal() {
    if (_revealing || AppMotion.reduced(context)) return;
    _heldReady = _lastReady;
  }

  /// Plays the chalk after Start or Resume: it rises over Ready (`rise`,
  /// `weight`), with input ignored; at full the first stage takes Ready's
  /// place; then the chalk drains away (`settle`, `drain`).
  void _playReveal() {
    if (_heldReady == null || _revealing) return;
    setState(() {
      _revealing = true;
      _revealRising = true;
    });
    _reveal.value = 0;
    _reveal
        .animateTo(1, duration: AppMotion.rise, curve: AppMotion.weight)
        .then((_) {
      if (!mounted) return;
      setState(() {
        _heldReady = null;
        _revealRising = false;
      });
      _reveal
          .animateTo(0, duration: AppMotion.settle, curve: AppMotion.drain)
          .then((_) {
        if (mounted) setState(() => _revealing = false);
      });
    });
  }

  /// Picks the stage back up after a resume: a rest or set-up whose timer
  /// is still running continues for the time left (a rest still leads into
  /// the set-up it was followed by); anything else is Lift (the
  /// controller's resume rule).
  void _restoreStage() {
    final endsAt = _s.stageEndsAtMs;
    final stage = _s.stage;
    if ((stage == SessionStage.rest || stage == SessionStage.setUp) &&
        endsAt != null) {
      final left =
          ((endsAt - DateTime.now().millisecondsSinceEpoch) / 1000).ceil();
      if (left > 0) {
        if (stage == SessionStage.rest) {
          _startRest(left);
          _setupAfterRest = _setupAfterResumedRest();
        } else {
          _startSetUp(left);
        }
        return;
      }
    }
    setState(() => _s.enterStage(SessionStage.lift));
    _updateNotification();
  }

  /// "Start over" on the resume form: forgets the saved progress and shows
  /// a fresh Ready.
  Future<void> _restartWorkout() async {
    final confirmed = await showAppConfirm(
      context,
      title: 'Start over?',
      message: 'Your saved progress will be lost.',
      confirmLabel: 'Start over',
      destructive: true,
    );
    if (confirmed != true || !mounted || !_resumeForm) return;
    await _clearProgress();
    if (!mounted) return;
    setState(() {
      _s = ActiveSessionController();
      _seedSession();
      _resumeForm = false;
      _savedAtMs = null;
    });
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

  // ── Finish stage ──────────────────────────────────────────────────────────────

  /// Finish waits while the session is loading or saving, while the
  /// circuit countdown covers the screen, and on Ready: the workout has not
  /// begun, or the user has not chosen what to do with saved progress yet
  /// (#24).
  bool get _canFinish =>
      !_saving && !_loading && !_onReady && !_countingDown;

  /// Enters the Finish stage (spec §3): after the last set ([followsSet],
  /// which asks for that set's RIR), or from the plan. Stops every timer
  /// and loads the last session's volume for the comparison.
  void _enterFinish({bool followsSet = false}) {
    _stageTimer?.cancel();
    _stageEndsAt = null;
    _setupAfterRest = 0;
    _setUpFollowsSet = false;
    _countdownTimer?.cancel();
    _level.stop();
    _level.value = 0;
    NotificationService.cancelRestTimerAlert();
    setState(() {
      _resetTimedSet();
      _countingDown = false;
      _finishFollowsSet = followsSet;
      _finishedAt = DateTime.now();
      _s.enterStage(SessionStage.finish);
    });
    unawaited(_saveProgress());
    _updateNotification();
    unawaited(_loadPriorVolume());
  }

  Future<void> _loadPriorVolume() async {
    final volume = await ref
        .read(databaseProvider)
        .setsDao
        .getVolumeForPriorSession(widget.result.wodTemplate.name, DateTime.now());
    if (!mounted) return;
    setState(() => _priorVolume = volume);
  }

  /// "Finish workout" in the plan: asks first when planned sets are still
  /// open (the incomplete-workout confirmation), then shows Finish.
  Future<void> _finishFromPlan() async {
    if (!_canFinish || _s.items.isEmpty) return;
    final summary = _s.completionSummary();
    if (!summary.isComplete) {
      final finishAnyway = await _showIncompleteWarning(summary);
      if (finishAnyway != true || !mounted || !_canFinish) return;
    }
    _enterFinish();
  }

  /// "Back to the workout": Lift at the cursor, or the plan when every set
  /// is logged and there is nothing left to lift.
  void _backToWorkout(BuildContext sessionContext) {
    if (_saving) return;
    if (_s.allExercisesDone) {
      unawaited(_openPlan(sessionContext));
      return;
    }
    _enterLift();
  }

  /// "Save workout".
  Future<void> _saveWorkout() async {
    if (!_canFinish || _s.items.isEmpty) return;
    await _finish();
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

    final fastedMinutes = await _fastedMinutesAtStart(db);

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
          fastedMinutes: Value(fastedMinutes),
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

    _stageTimer?.cancel();
    _countdownTimer?.cancel();
    _exerciseTicker?.cancel();
    unawaited(NotificationService.cancelRestTimerAlert());
    unawaited(NotificationService.cancelWorkoutStatus());
    await _clearProgress();

    if (mounted) Navigator.of(context).pop();
  }


  /// Minutes into the timed fast that was running when the workout started
  /// (`startedAtMs`, so a resumed workout keeps its original start), for
  /// `workout_sessions.fastedMinutes` (fasting spec §3.3, §5.4). Null when
  /// no fast was running, while the fasting flag is off, or when the fasts
  /// cannot be read: the workout is saved either way.
  Future<int?> _fastedMinutesAtStart(AppDatabase db) async {
    try {
      final flags = ref.read(featureFlagsProvider.notifier);
      await flags.ready;
      if (!flags.isEnabled(AppFeature.fasting)) return null;
      final started = _s.startedAtMs;
      if (started == null) return null;
      final fasts = await db.fastingDao.getFasts();
      return FastingCalculations.fastedMinutesAt(
        DateTime.fromMillisecondsSinceEpoch(started),
        [for (final f in fasts) f.toModel()],
      );
    } catch (e) {
      debugPrint('ActiveSession: reading the fast at the start failed: $e');
      return null;
    }
  }

  // ── Mutations ─────────────────────────────────────────────────────────────────

  void _skipExercise(int itemIdx) {
    setState(() {
      _s.skipExercise(itemIdx);
      _resetTimedSet();
    });
    // On Ready the workout has not begun: the skip only changes the plan.
    if (_onReady) return;
    NotificationService.cancelRestTimerAlert();
    _enterLift();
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
      // An edit into a new best shows no overlay (the loop has none, spec
      // §4): the Finish view lists it with the other new bests.
      if (prResult.isPersonalRecord) {
        _newBests[exerciseId] = _LoggedSet(
          entry: entry,
          slotId: slotId,
          setIdx: setIdx,
          isCircuit: unitLabel == 'Round',
          isNewBest: true,
        );
      }
      await _refreshPrBaseline(exerciseId);
    }
  }

  void _onReorder(int oldIndex, int newIndex) {
    // Index-based completion and reorder clamping live in
    // ActiveSessionController.reorder.
    late final ({bool moved, bool activeItemChanged}) result;
    setState(() {
      result = _s.reorder(oldIndex, newIndex);
      if (result.activeItemChanged) {
        _resetTimedSet();
        if (_s.stage == SessionStage.hold) _s.enterStage(SessionStage.lift);
      }
    });
    if (!result.moved) return;
    _saveProgress();
    if (result.activeItemChanged) _updateNotification();
    final next = _s.upcomingSet;
    if (result.activeItemChanged && _settingUp && next != null) {
      unawaited(_loadSetUpNote(next.exerciseId));
    }
  }

  /// "Tap an exercise to jump to it": moves the to-do item at [itemIdx] into
  /// the current slot, through the same clamped reorder as a drag, so the
  /// completed region never changes.
  void _jumpTo(int itemIdx) {
    if (itemIdx <= _s.currentItemIdx || itemIdx >= _s.items.length) return;
    _onReorder(itemIdx, _s.currentItemIdx);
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
            // The sets still to come of the exercise being lifted, as the
            // old list's long press on a set row offered.
            for (final setIdx in _skippableSets(itemIdx))
              ActionTile(icon: Icons.redo_rounded, label: 'Skip set ${setIdx + 1}',
                  onTap: () { Navigator.pop(ctx); _skipSet(itemIdx, setIdx); }),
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

  /// The sets of the current standalone item after the one at the cursor
  /// that are not skipped yet; empty for any other item.
  List<int> _skippableSets(int itemIdx) {
    if (itemIdx != _s.currentItemIdx || _s.allExercisesDone) return const [];
    final si = _s.items[itemIdx];
    final wodItem = si.wodItem;
    if (si.skipped || wodItem is! StandaloneWodExercise) return const [];
    return [
      for (var i = _s.currentSetIdx + 1;
          i < wodItem.entry.templateExercise.targetSets;
          i++)
        if (!si.skippedSets.contains(i)) i,
    ];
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
    final trackOriginal = baseId != exercise.id;
    setState(() {
      _s.items[itemIdx] = SessionItem(
        id: oldItem.id,
        wodItem: StandaloneWodExercise(entry: newEntry, restSeconds: original.restSeconds),
        isAdHoc: true,
        originalExerciseId: trackOriginal ? baseId : null,
      );
      _s.setData[newEntry.templateExercise.id] = List.generate(origEntry.templateExercise.targetSets, (_) => SetData(weightKg: 0, reps: 0));
      _lastSets[exercise.id] = [];
      _prData[exercise.id] = null;
      if (itemIdx == _s.currentItemIdx) { _s.currentSetIdx = 0; _s.circuitExerciseIdx = 0; }
    });
    _loadExerciseHistory(exercise.id);
    _saveProgress();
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
    var reopened = false;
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
        reopened = true;
      } else if (safeInsertAt < _s.currentItemIdx) {
        // Inserting before the current item shifts it forward.
        _s.currentItemIdx++;
      }
      // insertAt >= _s.currentItemIdx and not all done → new item is upcoming,
      // current item stays active (user will reach it naturally).
    });
    _loadExerciseHistory(exercise.id);
    _saveProgress();
    // Finish after the last set: the added exercise is the one to lift.
    if (reopened && _s.stage == SessionStage.finish) _enterLift();
  }

  // ── Build ─────────────────────────────────────────────────────────────────────

  /// Key of the exercise whose coaching notes were last auto-shown, so each
  /// exercise pops its notes once when it becomes the active one.
  String? _coachingNotesShownKey;

  /// Pops the coaching notes sheet when an exercise becomes the active one
  /// on Lift (including the first exercise when the workout starts).
  void _maybeShowCoachingNotes() {
    if (!mounted || _loading || _onReady || _countingDown ||
        _s.allExercisesDone || _s.items.isEmpty ||
        _s.currentItemIdx >= _s.items.length ||
        _shownStage != SessionStage.lift) {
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
    showCoachingNote(context, notes);
  }

  /// Side margin of the stage views (the designs' 20 px; [HoldView] applies
  /// its own).
  static const double _stageMargin = HoldView.sideMargin;

  /// Stepper steps (session spec §5 "Steppers").
  static const double _weightStep = 2.5;
  static const int _timeStep = 5;
  static const int _minHoldSeconds = 5;

  /// The stage the screen shows. Once every set is logged there is nothing
  /// to lift, so that is Finish whatever the saved stage says; a Set up with
  /// nothing left to set up shows as Lift.
  SessionStage get _shownStage {
    if (_onReady || _heldReady != null) return SessionStage.ready;
    if (_s.items.isNotEmpty && _s.allExercisesDone) return SessionStage.finish;
    return switch (_s.stage) {
      SessionStage.rest => SessionStage.rest,
      SessionStage.hold => SessionStage.hold,
      SessionStage.finish => SessionStage.finish,
      SessionStage.setUp when _s.upcomingSet != null => SessionStage.setUp,
      _ => SessionStage.lift,
    };
  }

  @override
  Widget build(BuildContext context) {
    // The session is always iron and chalk, whatever the app's theme
    // (session spec §5 "Always dark").
    return Theme(
      data: AppThemeData.session(),
      child: Builder(builder: _buildSession),
    );
  }

  Widget _buildSession(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowCoachingNotes());
    final floods = context.floods;
    final stage = _shownStage;
    final flood = _loading || _s.items.isEmpty
        ? null
        : switch (stage) {
            SessionStage.rest =>
              (_lastLogged?.isNewBest ?? false) ? floods.best : floods.rest,
            SessionStage.hold => floods.hold,
            SessionStage.setUp => floods.setUp,
            _ => null,
          };

    return Scaffold(
      backgroundColor: floods.ground.flood,
      // Input is ignored while the chalk rises after Start, and only then.
      body: AbsorbPointer(
        absorbing: _revealRising,
        child: Stack(
          children: [
            Positioned.fill(
              // Built twice by the flood: nothing below holds a GlobalKey.
              child: StateFlood(
                flood: flood,
                level: _level,
                child: SafeArea(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : _stageLayout(context, stage),
                ),
              ),
            ),
            if (_countingDown && !_loading && _s.items.isNotEmpty)
              CountdownOverlay(
                secondsLeft: _countdownLeft,
                exerciseName: _s.currentEntry.exercise.name,
                setLabel: _s.circuitContext ?? 'Set ${_s.currentSetIdx + 1} / ${_s.currentEntry.templateExercise.targetSets}',
                circuitNextLabel: _s.circuitNextLabel,
              ),
            if (_revealing)
              Positioned.fill(
                child: RevealCurtain(level: _reveal, color: floods.setUp.flood),
              ),
          ],
        ),
      ),
    );
  }

  /// Top bar, then the view of the current stage.
  Widget _stageLayout(BuildContext context, SessionStage stage) {
    Widget margins(Widget child) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: _stageMargin),
          child: child,
        );
    // Ready stands alone, placed like Lift, so Start lands where Done is.
    // After Start, the Ready view is held under the rising chalk.
    if (stage == SessionStage.ready) {
      final ready = _heldReady ?? (_lastReady = _readyView(context));
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.lg),
        child: margins(ready),
      );
    }
    // The stage views fade in on a stage change, both flood copies on the
    // one controller.
    Widget fade(Widget child) => FadeTransition(opacity: _viewFade, child: child);
    // Finish stands alone: no top bar, the summary is the whole screen.
    if (stage == SessionStage.finish && _s.items.isNotEmpty) {
      return fade(_finishView(context));
    }
    final Widget view;
    if (_s.items.isEmpty) {
      view = const SizedBox.shrink();
    } else {
      view = switch (stage) {
        SessionStage.rest => margins(_restView(context)),
        SessionStage.hold => _holdView(),
        SessionStage.setUp => _setUpView(),
        _ => margins(_liftView(context)),
      };
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          margins(_topBar(context)),
          const SizedBox(height: AppSpace.lg),
          Expanded(child: fade(view)),
        ],
      ),
    );
  }

  // ── Top bar ───────────────────────────────────────────────────────────────────

  Widget _topBar(BuildContext context) {
    final total = _s.items.length;
    final position = total == 0
        ? 0
        : _s.allExercisesDone ? total : min(_s.currentItemIdx + 1, total);
    return SessionTopBar(
      segments: [for (var i = 0; i < total; i++) _segmentFill(i)],
      title: total == 0
          ? widget.result.wodTemplate.name
          : '${widget.result.wodTemplate.name} · exercise $position of $total',
      elapsed: _fmtElapsed(_elapsedAt(DateTime.now())),
      segmentsSemantics: total == 0 ? null : 'Exercise $position of $total',
      onOpenPlan: total == 0 || _resumeForm
          ? null
          : () => unawaited(_openPlan(context)),
    );
  }

  /// How much of plan item [i] is logged, 0 to 1.
  double _segmentFill(int i) {
    final si = _s.items[i];
    if (si.skipped || i < _s.currentItemIdx) return 1;
    if (i == _s.currentItemIdx && _s.allExercisesDone) return 1;
    final current = i == _s.currentItemIdx;
    final setIdx = current ? _s.currentSetIdx : si.savedSetIdx;
    final exIdx = current ? _s.circuitExerciseIdx : si.savedCircuitExIdx;
    return switch (si.wodItem) {
      StandaloneWodExercise(:final entry) =>
        entry.templateExercise.targetSets <= 0
            ? 0
            : setIdx / entry.templateExercise.targetSets,
      WodCircuit(:final rounds, :final exercises) =>
        rounds * exercises.length <= 0
            ? 0
            : (setIdx * exercises.length + exIdx) / (rounds * exercises.length),
    };
  }

  /// The workout's time at [end], counted from Start (spec 2026-12-05 §3);
  /// zero before Start.
  Duration _elapsedAt(DateTime end) {
    final started = _s.startedAtMs;
    if (started == null) return Duration.zero;
    final d = end.difference(DateTime.fromMillisecondsSinceEpoch(started));
    return d.isNegative ? Duration.zero : d;
  }

  static String _fmtElapsed(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$s' : '$m:$s';
  }

  // ── Ready ─────────────────────────────────────────────────────────────────────

  /// The Ready stage (spec 2026-12-05 §3): the workout before its first
  /// set, or, with [_resumeForm], a paused one before it resumes.
  Widget _readyView(BuildContext context) {
    final wod = widget.result.wodTemplate;
    final resume = _resumeForm;
    final planned = _plannedSetCount();
    final List<ReadyStat> stats;
    if (resume) {
      final done = _loggedSets().length;
      final started = _s.startedAtMs;
      final saved = _savedAtMs;
      stats = [
        ReadyStat(label: 'Sets done', value: '$done'),
        ReadyStat(label: 'Sets left', value: '${max(0, planned - done)}'),
        ReadyStat(
          label: 'Time so far',
          value: started == null || saved == null
              ? ''
              : _fmtElapsed(Duration(milliseconds: max(0, saved - started))),
        ),
      ];
    } else {
      stats = [
        ReadyStat(label: 'Exercises', value: '${_s.plannedEntries.length}'),
        ReadyStat(label: 'Sets', value: '$planned'),
        ReadyStat(
          label: 'Minutes, about',
          value: '${_s.estimateMinutes(
            defaultRestSeconds: wod.restSeconds,
            setupSeconds: wod.setupSeconds,
          )}',
        ),
        ?_fastingReadyStat(),
      ];
    }
    return ReadyView(
      context: resume ? _pausedLine() : _readyContextLine(),
      title: wod.name,
      stats: stats,
      items: [for (var i = 0; i < _s.items.length; i++) _readyItem(i)],
      primaryLabel: resume ? 'Resume' : 'Start',
      primarySubLabel:
          (resume ? _s.resumeLine : _s.readyFirstLine) ?? '',
      onClose: () => unawaited(Navigator.of(context).maybePop()),
      onEditPlan: resume ? null : () => unawaited(_openPlan(context)),
      onPrimary: resume ? () => unawaited(_resumeWorkout()) : _startWorkout,
      onStartOver: resume ? () => unawaited(_restartWorkout()) : null,
      onDiscard: resume ? () => unawaited(_discardWorkout()) : null,
    );
  }

  /// Ready's fourth stat (fasting spec §5.4, §6.6): "Fasted" over "16 h"
  /// while a timed fast is running, else "Today" over "Fast day" on a fast
  /// day; null (three stats, as before) otherwise or with the flag off.
  ReadyStat? _fastingReadyStat() {
    if (!ref.watch(featureEnabledProvider(AppFeature.fasting))) return null;
    final spans = ref.watch(fastSpansProvider).valueOrNull;
    final days = ref.watch(fastDayLogsProvider).valueOrNull;
    if (spans == null || days == null) return null;
    final fast = FastingCalculations.trainingContextAt(
      DateTime.now(),
      spans,
      days,
      ref.watch(fastingScheduleModelProvider),
    );
    final minutes = fast.fastedMinutes;
    if (minutes != null) {
      return ReadyStat(label: 'Fasted', value: fastedDurationText(minutes));
    }
    if (fast.fastDayType != null) {
      return const ReadyStat(label: 'Today', value: 'Fast day');
    }
    return null;
  }

  /// "Hypertrophy · week 3 of 8" for a program workout, "Flash workout"
  /// for one outside a program.
  String _readyContextLine() {
    final r = widget.result;
    if (r.wodTemplate.phaseId == null) return 'Flash workout';
    final week = r.weekNumberInProgram;
    final total = r.totalProgramWeeks;
    final parts = [
      ?r.phase?.name,
      if (week != null)
        total != null && total > 0 ? 'week $week of $total' : 'week $week',
    ];
    if (parts.isEmpty) return r.program?.name ?? '';
    final line = parts.join(' · ');
    return '${line[0].toUpperCase()}${line.substring(1)}';
  }

  /// "Paused 25 min ago" on the resume form.
  String _pausedLine() {
    final saved = _savedAtMs;
    if (saved == null) return 'Paused';
    final minutes = (DateTime.now().millisecondsSinceEpoch - saved) ~/ 60000;
    if (minutes < 1) return 'Paused just now';
    if (minutes < 60) return 'Paused $minutes min ago';
    final hours = minutes ~/ 60;
    return 'Paused $hours ${hours == 1 ? 'hour' : 'hours'} ago';
  }

  /// Plan item [i] as a Ready row: on the resume form, done items muted
  /// with what was logged and the current one "Next".
  ReadyItem _readyItem(int i) {
    final si = _s.items[i];
    final state = !_resumeForm
        ? ReadyRowState.toDo
        : switch (_planState(i)) {
            PlanItemState.done || PlanItemState.skipped => ReadyRowState.done,
            PlanItemState.current => ReadyRowState.next,
            PlanItemState.todo => ReadyRowState.toDo,
          };
    switch (si.wodItem) {
      case StandaloneWodExercise(:final entry):
        return ReadyItem.exercise(_readyExercise(
          entry,
          state: state,
          skipped: si.skipped,
          logged: [
            for (var k = 0; k < entry.templateExercise.targetSets; k++)
              if (!si.skipped &&
                  !si.skippedSets.contains(k) &&
                  _s.standaloneSetLogged(i, k))
                ?_valueAt(entry, k),
          ],
        ));
      case final WodCircuit circuit:
        final rounds = circuit.rounds;
        final n = circuit.exercises.length;
        return ReadyItem.circuit(
          name: _circuitTitle(circuit),
          summary: si.skipped
              ? 'Skipped'
              : '$rounds ${rounds == 1 ? 'round' : 'rounds'} · '
                  '$n ${n == 1 ? 'exercise' : 'exercises'}',
          state: state,
          exercises: [
            for (var x = 0; x < n; x++)
              _readyExercise(
                circuit.exercises[x],
                sets: rounds,
                state: state == ReadyRowState.done
                    ? ReadyRowState.done
                    : ReadyRowState.toDo,
                skipped: si.skipped,
                logged: [
                  for (var r = 0; r < rounds; r++)
                    if (!si.skipped && _s.circuitSlotLogged(i, r, x))
                      ?_valueAt(circuit.exercises[x], r),
                ],
              ),
          ],
        );
    }
  }

  /// Set [k] of [entry] when it has a value.
  SetData? _valueAt(WodExerciseEntry entry, int k) {
    final sets = _s.setData[entry.templateExercise.id];
    if (sets == null || k >= sets.length) return null;
    return _hasValue(entry.exercise.mode, sets[k]) ? sets[k] : null;
  }

  ReadyExercise _readyExercise(
    WodExerciseEntry entry, {
    required ReadyRowState state,
    required bool skipped,
    required List<SetData> logged,
    int? sets,
  }) {
    final mode = entry.exercise.mode;
    final last = _lastSets[entry.templateExercise.exerciseId];
    final marker = _resumeForm
        ? null
        : _s.markerFor(
            entry,
            lastFirstSet: last == null || last.isEmpty
                ? null
                : SetData(
                    weightKg: last.first.weightKg,
                    reps: last.first.reps,
                    durationSeconds: last.first.durationSeconds ?? 0,
                  ),
          );
    final String summary;
    if (state == ReadyRowState.done) {
      summary = skipped
          ? 'Skipped'
          : logged.isEmpty
              ? 'Done'
              : _valuesSummary(mode, logged);
    } else {
      summary = _s.readySummary(entry, sets: sets);
    }
    final exercise = entry.exercise;
    return ReadyExercise(
      name: exercise.name,
      summary: summary,
      figure: exerciseHasMedia(exercise)
          ? (context, motion) => ExcludeSemantics(
                child: ExerciseMedia(
                  exercise: exercise,
                  size: ReadyView.thumbSize,
                  animate: motion.animate,
                  plays: motion.plays,
                  radius: AppRadius.tile,
                ),
              )
          : null,
      marker: marker?.text,
      markerTone: marker?.tone ?? ReadyMarkerTone.muted,
      state: state,
    );
  }

  // ── Plan ──────────────────────────────────────────────────────────────────────

  /// Opens the plan (spec §4 "The plan") from [sessionContext], which sits
  /// under the session theme, so the sheet takes it. The sheet rebuilds on
  /// every [setState] through [_planRevision]: a reorder shows in the same
  /// frame and the row does not snap back.
  Future<void> _openPlan(BuildContext sessionContext) async {
    if (_loading || _s.items.isEmpty || _resumeForm || _planOpen) return;
    _planOpen = true;
    try {
      await showAppSheet<void>(
        sessionContext,
        builder: (sheetContext) => ValueListenableBuilder<int>(
          valueListenable: _planRevision,
          builder: (_, _, _) => _planSheet(sheetContext),
        ),
      );
    } finally {
      _planOpen = false;
    }
  }

  Widget _planSheet(BuildContext sheetContext) {
    final items = _planItems();
    final toGo = items
        .where((i) =>
            i.state == PlanItemState.current || i.state == PlanItemState.todo)
        .length;
    return PlanSheet(
      title: widget.result.wodTemplate.name,
      progress: PlanSheet.progressLabel(
        setsDone: _loggedSets().length,
        setsTotal: _plannedSetCount(),
        exercisesToGo: toGo,
      ),
      elapsed: _fmtElapsed(_elapsedAt(DateTime.now())),
      items: items,
      onReorder: _onReorder,
      onItemActions: (i) {
        if (i < 0 || i >= _s.items.length) return;
        if (_s.items[i].wodItem is WodCircuit) {
          _showCircuitActions(context, i);
        } else {
          _showExerciseActions(context, i);
        }
      },
      onCircuitExerciseActions: (i, e) =>
          _showCircuitExerciseActions(context, i, e),
      onEditSet: (i, e, set) => unawaited(e == null
          ? _editSet(context, i, set)
          : _editCircuitRound(context, i, e, set)),
      onAddExercise: () => _showAddExerciseSheet(_s.items.length),
      onFinish: () {
        Navigator.pop(sheetContext);
        unawaited(_finishFromPlan());
      },
      onJump: (i) {
        Navigator.pop(sheetContext);
        _jumpTo(i);
      },
    );
  }

  List<PlanItem> _planItems() => [
        for (var i = 0; i < _s.items.length; i++) _planItem(i),
      ];

  /// Index-based, like [ActiveSessionController.cardStateFor]; the current
  /// item is done once every set of the workout is logged.
  PlanItemState _planState(int i) {
    if (_s.items[i].skipped) return PlanItemState.skipped;
    if (i < _s.currentItemIdx) return PlanItemState.done;
    if (i == _s.currentItemIdx) {
      return _s.allExercisesDone ? PlanItemState.done : PlanItemState.current;
    }
    return PlanItemState.todo;
  }

  PlanItem _planItem(int i) {
    final si = _s.items[i];
    final state = _planState(i);
    final skipped = state == PlanItemState.skipped;
    switch (si.wodItem) {
      case StandaloneWodExercise(:final entry):
        final te = entry.templateExercise;
        final mode = entry.exercise.mode;
        final sets = _s.setData[te.id] ?? const <SetData>[];
        final logged = [
          if (!skipped)
            for (var k = 0; k < te.targetSets && k < sets.length; k++)
              if (!si.skippedSets.contains(k) &&
                  _s.standaloneSetLogged(i, k) &&
                  _hasValue(mode, sets[k]))
                k,
        ];
        final values = [for (final k in logged) sets[k]];
        final summary = switch (state) {
          PlanItemState.skipped => 'Skipped',
          PlanItemState.done => values.isEmpty
              ? 'Done'
              : 'Done · ${_valuesSummary(mode, values)}',
          PlanItemState.current => [
              'Set ${min(_s.currentSetIdx + 1, te.targetSets)} of ${te.targetSets}',
              if (values.isNotEmpty) _valuesSummary(mode, values),
            ].join(' · '),
          PlanItemState.todo => _targetLine(entry, sets: te.targetSets),
        };
        return PlanItem.exercise(
          id: si.id,
          state: state,
          exercise: PlanExercise(
            name: entry.exercise.name,
            thumbnail: _planThumbnail(entry.exercise),
            summary: summary,
            loggedSets: [
              for (final k in logged)
                PlanLoggedSet(
                  index: k,
                  label: 'Set ${k + 1} · ${_fmtValues(mode, sets[k])}',
                ),
            ],
          ),
        );
      case final WodCircuit circuit:
        final rounds = circuit.rounds;
        final roundsLabel = '$rounds ${rounds == 1 ? 'round' : 'rounds'}';
        final summary = switch (state) {
          PlanItemState.skipped => 'Skipped',
          PlanItemState.done => 'Done · $roundsLabel',
          PlanItemState.current =>
            'Round ${min(_s.currentSetIdx + 1, rounds)} of $rounds',
          PlanItemState.todo => roundsLabel,
        };
        return PlanItem.circuit(
          id: si.id,
          state: state,
          name: _circuitTitle(circuit),
          summary: summary,
          exercises: [
            for (var x = 0; x < circuit.exercises.length; x++)
              _planCircuitExercise(i, x, circuit, skipped: skipped),
          ],
        );
    }
  }

  PlanExercise _planCircuitExercise(int i, int x, WodCircuit circuit,
      {required bool skipped}) {
    final entry = circuit.exercises[x];
    final mode = entry.exercise.mode;
    final sets = _s.setData[entry.templateExercise.id] ?? const <SetData>[];
    final logged = [
      if (!skipped)
        for (var r = 0; r < circuit.rounds && r < sets.length; r++)
          if (_s.circuitSlotLogged(i, r, x) && _hasValue(mode, sets[r])) r,
    ];
    return PlanExercise(
      name: entry.exercise.name,
      thumbnail: _planThumbnail(entry.exercise),
      summary: logged.isEmpty
          ? _targetLine(entry)
          : _valuesSummary(mode, [for (final r in logged) sets[r]]),
      loggedSets: [
        for (final r in logged)
          PlanLoggedSet(
            index: r,
            label: 'Round ${r + 1} · ${_fmtValues(mode, sets[r])}',
          ),
      ],
    );
  }

  /// Planned sets of the items not skipped, less the skipped sets.
  int _plannedSetCount() {
    var n = 0;
    for (final si in _s.items) {
      if (si.skipped) continue;
      switch (si.wodItem) {
        case StandaloneWodExercise(:final entry):
          final t = entry.templateExercise.targetSets;
          n += t - si.skippedSets.where((k) => k < t).length;
        case WodCircuit(:final rounds, :final exercises):
          n += rounds * exercises.length;
      }
    }
    return n;
  }

  static bool _hasValue(ExerciseTrackingMode mode, SetData d) =>
      mode == ExerciseTrackingMode.timed ? d.durationSeconds > 0 : d.reps > 0;

  /// "50 kg × 8, 8, 7", "60 kg × 10, 62.5 kg × 8", "12, 10 reps",
  /// "0:45, 0:40".
  static String _valuesSummary(
      ExerciseTrackingMode mode, List<SetData> values) {
    switch (mode) {
      case ExerciseTrackingMode.weightedReps:
        final w = values.first.weightKg;
        if (values.every((d) => d.weightKg == w)) {
          return '${fmtW(w)} kg × ${values.map((d) => d.reps).join(', ')}';
        }
        return values.map((d) => _fmtValues(mode, d)).join(', ');
      case ExerciseTrackingMode.bodyweightReps:
        return '${values.map((d) => d.reps).join(', ')} reps';
      case ExerciseTrackingMode.timed:
        return values.map((d) => fmtSec(d.durationSeconds)).join(', ');
    }
  }

  /// "3 sets · 8–12 reps", "3 sets · 0:45 hold"; without [sets] (a circuit
  /// station) only the range.
  static String _targetLine(WodExerciseEntry entry, {int? sets}) {
    final te = entry.templateExercise;
    final lo = te.repRangeMin;
    final hi = te.repRangeMax;
    final String? range;
    if (entry.exercise.isTimedMode) {
      range = lo <= 0
          ? null
          : '${hi > lo ? '${fmtSec(lo)}–${fmtSec(hi)}' : fmtSec(lo)} hold';
    } else {
      range = lo <= 0 && hi <= 0
          ? null
          : hi > lo ? '$lo–$hi reps' : '${max(lo, hi)} reps';
    }
    return [
      if (sets != null) '$sets ${sets == 1 ? 'set' : 'sets'}',
      ?range,
    ].join(' · ');
  }

  // ── Finish ────────────────────────────────────────────────────────────────────

  /// Every set the session has logged: passed by the cursor, not skipped,
  /// with a value. What the plan and the Finish view count.
  Iterable<({WodExerciseEntry entry, SetData data})> _loggedSets() sync* {
    for (var i = 0; i < _s.items.length; i++) {
      final si = _s.items[i];
      if (si.skipped) continue;
      switch (si.wodItem) {
        case StandaloneWodExercise(:final entry):
          final sets =
              _s.setData[entry.templateExercise.id] ?? const <SetData>[];
          final total = entry.templateExercise.targetSets;
          for (var k = 0; k < total && k < sets.length; k++) {
            if (si.skippedSets.contains(k) || !_s.standaloneSetLogged(i, k)) {
              continue;
            }
            if (_hasValue(entry.exercise.mode, sets[k])) {
              yield (entry: entry, data: sets[k]);
            }
          }
        case WodCircuit(:final rounds, :final exercises):
          for (var x = 0; x < exercises.length; x++) {
            final entry = exercises[x];
            final sets =
                _s.setData[entry.templateExercise.id] ?? const <SetData>[];
            for (var r = 0; r < rounds && r < sets.length; r++) {
              if (_s.circuitSlotLogged(i, r, x) &&
                  _hasValue(entry.exercise.mode, sets[r])) {
                yield (entry: entry, data: sets[r]);
              }
            }
          }
      }
    }
  }

  static FinishSet _finishSet(ExerciseTrackingMode mode, SetData d) =>
      FinishSet(
        mode: mode,
        weightKg: d.weightKg,
        reps: d.reps,
        durationSeconds: d.durationSeconds,
      );

  /// The heaviest set (then the most reps), the most reps, or the longest
  /// hold; null when none has a value.
  static SetData? _topSet(ExerciseTrackingMode mode, Iterable<SetData> sets) {
    SetData? top;
    for (final s in sets) {
      if (!_hasValue(mode, s)) continue;
      if (top == null) {
        top = s;
        continue;
      }
      final better = switch (mode) {
        ExerciseTrackingMode.weightedReps => s.weightKg > top.weightKg ||
            (s.weightKg == top.weightKg && s.reps > top.reps),
        ExerciseTrackingMode.bodyweightReps => s.reps > top.reps,
        ExerciseTrackingMode.timed => s.durationSeconds > top.durationSeconds,
      };
      if (better) top = s;
    }
    return top;
  }

  /// One Finish row: this session's top set against the top set of the
  /// last session data the screen loaded for the exercise.
  FinishExercise _finishExercise(WodExerciseEntry entry, List<SetData> sets) {
    final mode = entry.exercise.mode;
    final top = _topSet(mode, sets)!;
    final last = _topSet(mode, [
      for (final s in _lastSets[entry.templateExercise.exerciseId] ??
          const <WorkoutSet>[])
        SetData(
          weightKg: s.weightKg,
          reps: s.reps,
          durationSeconds: s.durationSeconds ?? 0,
        ),
    ]);
    final FinishChange? change = last == null
        ? null
        : switch (mode) {
            ExerciseTrackingMode.weightedReps => top.weightKg != last.weightKg
                ? FinishChange.weight(top.weightKg - last.weightKg)
                : FinishChange.reps(top.reps - last.reps),
            ExerciseTrackingMode.bodyweightReps =>
              FinishChange.reps(top.reps - last.reps),
            ExerciseTrackingMode.timed =>
              FinishChange.seconds(top.durationSeconds - last.durationSeconds),
          };
    return FinishExercise(
      name: entry.exercise.name,
      topSet: _finishSet(mode, top),
      change: change,
    );
  }

  Widget _finishView(BuildContext context) {
    final logged = _loggedSets().toList();
    var volume = 0.0;
    final byExercise = <int, List<SetData>>{};
    final entries = <int, WodExerciseEntry>{};
    for (final l in logged) {
      if (l.entry.exercise.isWeightedReps) {
        volume += l.data.weightKg * l.data.reps;
      }
      final id = l.entry.templateExercise.exerciseId;
      (byExercise[id] ??= []).add(l.data);
      entries[id] ??= l.entry;
    }
    final prior = _priorVolume;
    final week = widget.result.weekNumberInProgram;
    final end = _finishedAt ?? DateTime.now();
    return FinishView(
      workoutName: widget.result.wodTemplate.name,
      detail: week == null ? null : 'week $week',
      elapsed: _elapsedAt(end),
      sets: logged.length,
      volumeKg: volume,
      volumeChangePercent:
          prior == null || prior <= 0 ? null : (volume - prior) / prior * 100,
      newBests: [
        for (final b in _newBests.values)
          if (byExercise.containsKey(b.entry.templateExercise.exerciseId))
            if (_loggedValues(b) case final v?)
              if (_hasValue(b.entry.exercise.mode, v))
                FinishBest(
                  exerciseName: b.entry.exercise.name,
                  set: _finishSet(b.entry.exercise.mode, v),
                ),
      ],
      exercises: [
        for (final e in byExercise.entries)
          _finishExercise(entries[e.key]!, e.value),
      ],
      rir: _finishFollowsSet ? _rirRowFor(_lastLogged) : null,
      onBack: () => _backToWorkout(context),
      onSave: () => unawaited(_saveWorkout()),
      saving: _saving,
    );
  }

  // ── Lift ──────────────────────────────────────────────────────────────────────

  static LiftMode _liftMode(ExerciseTrackingMode mode) => switch (mode) {
        ExerciseTrackingMode.weightedReps => LiftMode.weighted,
        ExerciseTrackingMode.bodyweightReps => LiftMode.bodyweight,
        ExerciseTrackingMode.timed => LiftMode.timed,
      };

  /// "82.5 kg × 8", "14 reps", "0:45".
  static String _fmtValues(ExerciseTrackingMode mode, SetData d) =>
      switch (mode) {
        ExerciseTrackingMode.weightedReps => '${fmtW(d.weightKg)} kg × ${d.reps}',
        ExerciseTrackingMode.bodyweightReps => '${d.reps} reps',
        ExerciseTrackingMode.timed => fmtSec(d.durationSeconds),
      };

  /// A chip's value: "82.5 × 8", "14", "0:45".
  static String _fmtChip(ExerciseTrackingMode mode, SetData d) =>
      switch (mode) {
        ExerciseTrackingMode.weightedReps => '${fmtW(d.weightKg)} × ${d.reps}',
        ExerciseTrackingMode.bodyweightReps => '${d.reps}',
        ExerciseTrackingMode.timed => fmtSec(d.durationSeconds),
      };

  /// "1 minute 12 seconds", for screen readers.
  static String _spokenDuration(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return [
      if (m > 0) '$m ${m == 1 ? 'minute' : 'minutes'}',
      if (s > 0 || m == 0) '$s ${s == 1 ? 'second' : 'seconds'}',
    ].join(' ');
  }

  /// "Last time 80 kg × 8 · RIR 2" for set [setIdx] of [entry], or null
  /// without history.
  String? _historyLine(WodExerciseEntry entry, int setIdx) {
    final last = _lastSets[entry.templateExercise.exerciseId];
    if (last == null || last.isEmpty) return null;
    final s = setIdx < last.length ? last[setIdx] : last.last;
    final values = switch (entry.exercise.mode) {
      ExerciseTrackingMode.weightedReps => '${fmtW(s.weightKg)} kg × ${s.reps}',
      ExerciseTrackingMode.bodyweightReps => '${s.reps} reps',
      ExerciseTrackingMode.timed => fmtSec(s.durationSeconds ?? 0),
    };
    final rir = s.rir;
    return rir == null
        ? 'Last time $values'
        : 'Last time $values · RIR ${fmtRir(rir)}';
  }

  /// [exercise]'s figure (drawn motion or attached picture) for a stage
  /// view's figure slot, or null when it has nothing to show, so the view
  /// keeps its layout without a figure. The stage view is built twice by
  /// the flood; both copies start their loop in the same frame, so they stay
  /// in step. A tap shows it large, except on Hold, where any tap stops the
  /// set ([tappable] false).
  Widget? _figureFor(Exercise exercise, {bool tappable = true}) {
    if (!exerciseHasMedia(exercise)) return null;
    final media = ExerciseMedia(exercise: exercise, radius: AppRadius.card);
    if (!tappable) return ExcludeSemantics(child: media);
    return Semantics(
      button: true,
      label: 'Show how ${exercise.name} moves',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => unawaited(showExerciseMediaSheet(context, exercise)),
        child: media,
      ),
    );
  }

  /// A still thumbnail for a plan row, or null (the row's empty tile).
  static Widget? _planThumbnail(Exercise exercise) =>
      exerciseHasMedia(exercise)
          ? ExcludeSemantics(child: ExerciseMedia.thumbnail(exercise: exercise))
          : null;

  Widget _liftView(BuildContext context) {
    final itemIdx = _s.currentItemIdx;
    final entry = _s.currentEntry;
    final te = entry.templateExercise;
    final circuit = _s.currentCircuit;
    final setIdx = _s.currentSetIdx;
    final sets = _s.setData[te.id] ?? const <SetData>[];
    final d = setIdx < sets.length ? sets[setIdx] : SetData(weightKg: 0, reps: 0);
    final mode = _liftMode(entry.exercise.mode);
    final unit = circuit != null ? 'Round' : 'Set';
    final total = circuit?.rounds ?? te.targetSets;
    final targetRir = te.targetRir;
    final subtitle = [
      '$unit ${setIdx + 1} of $total',
      if (mode == LiftMode.timed) 'hold',
      if (targetRir != null && mode != LiftMode.timed)
        'target RIR ${fmtRir(targetRir)}',
    ].join(' · ');
    var doneSub = mode == LiftMode.timed
        ? 'Hold ${fmtSec(d.durationSeconds)}'
        : 'Log ${_fmtValues(entry.exercise.mode, d)}';
    final then = _circuitThen(circuit);
    if (then != null) doneSub = '$doneSub · then $then';

    return LiftView(
      figure: _figureFor(entry.exercise),
      title: entry.exercise.name,
      subtitle: subtitle,
      mode: mode,
      weight: fmtW(d.weightKg),
      reps: '${d.reps}',
      time: fmtSec(d.durationSeconds),
      minimumFields: {
        if (d.weightKg <= 0) LiftField.weight,
        if (d.reps <= 0) LiftField.reps,
        if (d.durationSeconds <= _minHoldSeconds) LiftField.time,
      },
      historyLine: _historyLine(entry, setIdx),
      adviceLine: suggestionText(entry.suggestion),
      sets: _setChips(itemIdx, entry, circuit),
      circuitStrip: circuit == null
          ? null
          : CircuitStrip(items: _circuitStripItems(circuit)),
      doneLabel: mode == LiftMode.timed ? 'Start' : 'Done',
      doneSubLabel: doneSub,
      onStep: (field, delta) => _stepValue(te.id, setIdx, field, delta),
      onTapValue: (field) => _openKeypad(context, te.id, setIdx, field),
      onChipTap: (i) => _onChipTap(context, itemIdx, i),
      onDone: mode == LiftMode.timed ? _startExerciseTimer : _onDoneSet,
    );
  }

  List<LiftSetChip> _setChips(
      int itemIdx, WodExerciseEntry entry, WodCircuit? circuit) {
    final te = entry.templateExercise;
    final sets = _s.setData[te.id] ?? const <SetData>[];
    final si = _s.items[itemIdx];
    final total = circuit?.rounds ?? te.targetSets;
    final unit = circuit != null ? 'Round' : 'Set';
    final exIdx = _s.circuitExerciseIdx;
    final chips = <LiftSetChip>[];
    for (var i = 0; i < total; i++) {
      final value =
          i < sets.length ? _fmtChip(entry.exercise.mode, sets[i]) : null;
      final LiftSetState state;
      if (circuit == null && si.skippedSets.contains(i)) {
        state = LiftSetState.skipped;
      } else if (circuit == null
          ? _s.standaloneSetLogged(itemIdx, i)
          : _s.circuitSlotLogged(itemIdx, i, exIdx)) {
        state = LiftSetState.done;
      } else if (i == _s.currentSetIdx) {
        state = LiftSetState.current;
      } else {
        state = LiftSetState.toDo;
      }
      chips.add(LiftSetChip(
        label: '$unit ${i + 1}',
        state: state,
        value: value,
        semanticsLabel: state == LiftSetState.done
            ? 'Edit ${unit.toLowerCase()} ${i + 1}, $value'
            : null,
      ));
    }
    return chips;
  }

  /// Now / Then / Then from the current station, within the circuit.
  List<CircuitStripItem> _circuitStripItems(WodCircuit c) {
    final n = c.exercises.length;
    final items = <CircuitStripItem>[];
    var ex = _s.circuitExerciseIdx;
    var round = _s.currentSetIdx;
    for (var k = 0; k < 3 && k < n && round < c.rounds; k++) {
      items.add(CircuitStripItem(
        label: k == 0 ? 'Now' : 'Then',
        title: c.exercises[ex].exercise.name,
        isCurrent: k == 0,
      ));
      ex++;
      if (ex >= n) {
        ex = 0;
        round++;
      }
    }
    return items;
  }

  /// What follows the current station in its circuit, for the Done button.
  String? _circuitThen(WodCircuit? c) {
    if (c == null) return null;
    final ex = _s.circuitExerciseIdx;
    if (ex < c.exercises.length - 1) return c.exercises[ex + 1].exercise.name;
    if (_s.currentSetIdx < c.rounds - 1) return 'round ${_s.currentSetIdx + 2}';
    return null;
  }

  void _stepValue(int slotId, int setIdx, LiftField field, int delta) {
    final sets = _s.setData[slotId];
    if (sets == null || setIdx >= sets.length) return;
    final d = sets[setIdx];
    _onSetChanged(slotId, setIdx, switch (field) {
      LiftField.weight => SetData(
          weightKg: max(0.0, d.weightKg + delta * _weightStep),
          reps: d.reps,
          durationSeconds: d.durationSeconds,
          rir: d.rir),
      LiftField.reps => SetData(
          weightKg: d.weightKg,
          reps: max(0, d.reps + delta),
          durationSeconds: d.durationSeconds,
          rir: d.rir),
      LiftField.time => SetData(
          weightKg: d.weightKg,
          reps: d.reps,
          durationSeconds: (d.durationSeconds + delta * _timeStep)
              .clamp(_minHoldSeconds, 3600),
          rir: d.rir),
    });
  }

  Future<void> _openKeypad(
      BuildContext context, int slotId, int setIdx, LiftField field) async {
    final sets = _s.setData[slotId];
    if (sets == null || setIdx >= sets.length) return;
    final d = sets[setIdx];
    final subtitle = '${_s.isCircuit ? 'Round' : 'Set'} ${setIdx + 1}';
    final result = await switch (field) {
      LiftField.weight => showNumericKeypadSheet(
          context,
          title: 'Weight',
          subtitle: subtitle,
          initialValue: d.weightKg,
          allowDecimal: true,
          unit: 'kg',
          quickAdjusts: const [-2.5, -2.0, -1.0, 1.0, 2.0, 2.5],
        ),
      LiftField.reps => showNumericKeypadSheet(
          context,
          title: 'Reps',
          subtitle: subtitle,
          initialValue: d.reps.toDouble(),
          allowDecimal: false,
          unit: 'reps',
          quickAdjusts: const [-1.0, 1.0],
          min: 1,
          max: 999,
        ),
      LiftField.time => showNumericKeypadSheet(
          context,
          title: 'Duration',
          subtitle: subtitle,
          initialValue: d.durationSeconds.toDouble(),
          allowDecimal: false,
          unit: 'sec',
          quickAdjusts: const [-15.0, -5.0, 5.0, 15.0],
          min: _minHoldSeconds.toDouble(),
          max: 3600,
        ),
    };
    if (result == null || !mounted) return;
    final cur = _s.setData[slotId]?[setIdx];
    if (cur == null) return;
    final v = result.value;
    _onSetChanged(slotId, setIdx, switch (field) {
      LiftField.weight => SetData(
          weightKg: v,
          reps: cur.reps,
          durationSeconds: cur.durationSeconds,
          rir: cur.rir),
      LiftField.reps => SetData(
          weightKg: cur.weightKg,
          reps: v.round(),
          durationSeconds: cur.durationSeconds,
          rir: cur.rir),
      LiftField.time => SetData(
          weightKg: cur.weightKg,
          reps: cur.reps,
          durationSeconds: v.round(),
          rir: cur.rir),
    });
  }

  /// A logged set's chip: edit it.
  void _onChipTap(BuildContext context, int itemIdx, int setIdx) {
    if (_s.items[itemIdx].wodItem is WodCircuit) {
      unawaited(_editCircuitRound(context, itemIdx, _s.circuitExerciseIdx, setIdx));
    } else {
      unawaited(_editSet(context, itemIdx, setIdx));
    }
  }

  // ── Rest ──────────────────────────────────────────────────────────────────────

  SetData? _loggedValues(_LoggedSet? logged) {
    if (logged == null) return null;
    final sets = _s.setData[logged.slotId];
    if (sets == null || logged.setIdx >= sets.length) return null;
    return sets[logged.setIdx];
  }

  /// The RIR row for [logged], or null when it is not asked (timed sets, a
  /// set with no reps, nothing logged yet).
  Widget? _rirRowFor(_LoggedSet? logged) {
    final values = _loggedValues(logged);
    if (logged == null || values == null) return null;
    if (logged.entry.exercise.isTimedMode || values.reps <= 0) return null;
    return RirRow(
      value: values.rir,
      onSelected: _setLoggedRir,
      target: logged.entry.templateExercise.targetRir,
    );
  }

  Widget _restView(BuildContext context) {
    final logged = _lastLogged;
    final values = _loggedValues(logged);
    final String loggedLine;
    if (logged == null || values == null) {
      loggedLine = 'Back to your rest';
    } else if (logged.isNewBest) {
      loggedLine = 'New best · ${_fmtValues(logged.entry.exercise.mode, values)}';
    } else {
      loggedLine = '${logged.isCircuit ? 'Round' : 'Set'} ${logged.setIdx + 1} logged · '
          '${_fmtValues(logged.entry.exercise.mode, values)}';
    }

    final next = _s.upcomingSet;
    final nextValues = next?.values;
    final sameSlot = next != null &&
        logged != null &&
        next.entry.templateExercise.id == logged.slotId;
    final nextUnit = next?.circuitExerciseIdx != null ? 'round' : 'set';
    final newExercise = next != null && !sameSlot;
    final setUp = _setupAfterRest;

    return RestView(
      logged: loggedLine,
      isNewBest: logged?.isNewBest ?? false,
      // The swell waits for the rising flood to fill (motion spec §5).
      newBestSwellDelay: AppMotion.of(context, AppMotion.rise),
      beats: logged?.beats,
      onEditLogged: logged == null
          ? null
          : () => unawaited(_editLoggedSet(context, logged.entry, logged.setIdx,
              unitLabel: logged.isCircuit ? 'Round' : 'Set')),
      countdown: fmtSec(_stageSecondsLeft),
      countdownSemantics: '${_spokenDuration(_stageSecondsLeft)} of rest left',
      total: 'of ${fmtSec(_stageTotalSeconds)}',
      rir: _rirRowFor(logged),
      nextLabel: next == null
          ? 'Next'
          : sameSlot
              ? 'Next · $nextUnit ${next.setNumber} of ${next.totalSets}'
              : 'Next up',
      nextValue: next == null || nextValues == null
          ? ''
          : _fmtValues(next.entry.exercise.mode, nextValues),
      nextExercise: newExercise ? next.entry.exercise.name : null,
      nextFigure: newExercise ? _figureFor(next.entry.exercise) : null,
      nextDetail: newExercise
          ? '${nextUnit == 'round' ? 'Round' : 'Set'} ${next.setNumber} of ${next.totalSets}'
          : null,
      nextHistory: newExercise ? _historyLine(next.entry, next.setIdx) : null,
      nextAdvice: newExercise ? suggestionText(next.entry.suggestion) : null,
      setUpHint: setUp > 0 ? '${fmtSec(setUp)} to set up after this rest' : null,
      onAdjust: _adjustRest,
      primaryLabel: setUp > 0
          ? 'Skip to set-up'
          : next == null
              ? 'Start now'
              : 'Start $nextUnit ${next.setNumber}',
      onPrimary: _skipRest,
    );
  }

  // ── Set up ────────────────────────────────────────────────────────────────────

  /// "3 sets · 8–12 reps · target RIR 2"; in a circuit, the round instead
  /// of the set count.
  static String _planLine(UpcomingSet next) {
    final te = next.entry.templateExercise;
    final timed = next.entry.exercise.isTimedMode;
    final count = next.circuitExerciseIdx != null
        ? 'Round ${next.setNumber} of ${next.totalSets}'
        : '${next.totalSets} ${next.totalSets == 1 ? 'set' : 'sets'}';
    final lo = te.repRangeMin;
    final hi = te.repRangeMax;
    final String? range;
    if (timed) {
      range = lo <= 0 ? null : (hi > lo ? '${fmtSec(lo)}–${fmtSec(hi)}' : fmtSec(lo));
    } else {
      range = lo <= 0 && hi <= 0
          ? null
          : hi > lo ? '$lo–$hi reps' : '${max(lo, hi)} reps';
    }
    final rir = te.targetRir;
    return [
      count,
      ?range,
      if (rir != null && !timed) 'target RIR ${fmtRir(rir)}',
    ].join(' · ');
  }

  Widget _setUpView() {
    final next = _s.upcomingSet!;
    final values = next.values;
    final unit = next.circuitExerciseIdx != null ? 'round' : 'set';
    final timed = next.entry.exercise.isTimedMode;
    final note = _setUpNote;
    return SetUpView(
      figure: _figureFor(next.entry.exercise),
      name: next.entry.exercise.name,
      plan: _planLine(next),
      countdown: fmtSec(_stageSecondsLeft),
      countdownSemantics:
          '${_spokenDuration(_stageSecondsLeft)} of set-up time left',
      load: values == null ? '' : _fmtValues(next.entry.exercise.mode, values),
      loadLabel: '${timed ? 'Hold' : 'Load'} for $unit ${next.setNumber}',
      note: note != null && note.exerciseId == next.exerciseId ? note.note : null,
      rirRow: _setUpFollowsSet ? _rirRowFor(_lastLogged) : null,
      onAdjust: _adjustRest,
      onReady: _endSetUp,
    );
  }

  // ── Hold ──────────────────────────────────────────────────────────────────────

  Widget _holdView() {
    final entry = _s.currentEntry;
    final te = entry.templateExercise;
    final circuit = _s.currentCircuit;
    final best = _prDurationData[te.exerciseId];
    return HoldView(
      figure: _figureFor(entry.exercise, tappable: false),
      name: entry.exercise.name,
      subtitle: '${circuit != null ? 'Round' : 'Set'} ${_s.currentSetIdx + 1} of '
          '${circuit?.rounds ?? te.targetSets} · hold',
      elapsed: fmtSec(_timedElapsed),
      elapsedSemantics: '${_spokenDuration(_timedElapsed)} held',
      targetLine: [
        'Target ${fmtSec(_holdTargetSeconds)}',
        if (best != null && best > 0) 'best ${fmtSec(best)}',
      ].join(' · '),
      onStop: _stopExerciseTimer,
    );
  }
}

/// The set the Rest stage reports on. Its values are read from the
/// controller, so an edit or an RIR pick shows at once.
class _LoggedSet {
  const _LoggedSet({
    required this.entry,
    required this.slotId,
    required this.setIdx,
    required this.isCircuit,
    required this.isNewBest,
    this.beats,
  });

  final WodExerciseEntry entry;
  final int slotId;
  final int setIdx;
  final bool isCircuit;
  final bool isNewBest;

  /// "Beats 80 kg × 8"; null when there was no earlier best.
  final String? beats;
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
