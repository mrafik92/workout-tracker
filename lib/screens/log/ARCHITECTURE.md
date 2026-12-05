# Active Session (Log) — Feature Architecture

This folder implements the **live workout logging screen** (`ActiveSessionScreen`) —
the screen the user drives while performing a workout: logging sets, resting,
reordering exercises, swapping/adding exercises, and finishing the session.

Since the session loop (spec `docs/specs/2026-12-04-active-session-phone-stays-down.md`,
plan tickets S9 to S12) the screen shows **one stage at a time** (Ready, Lift, Rest,
Hold, Set up, Finish): a top bar, then the view for the current stage inside a
`StateFlood`. Ready, the stage before the first set, and the way the stages move
come from `docs/specs/2026-12-05-session-ready-and-motion.md`; see "Ready" and
"Motion" below. The whole workout lives in a pull-up plan sheet. The old card list
(exercise and circuit cards, set rows, the rest pill, the RIR sheet flow, the PR
and workout-complete overlays) is gone. See "Stages and the flood" below.

The session's rules live in a plain-Dart controller (#44) that is unit-tested
without a widget tree. The screen state class (about 3,200 lines) keeps the
effects: timers, audio, notifications, sheets and DB work. The widgets are
presentational.

## Layout

```
lib/screens/log/
  active_session_controller.dart # ActiveSessionController: session items, set values, cursors
                                  #   and every rule that moves them (no Flutter, no Riverpod)
  active_session_screen.dart     # ConsumerStatefulWidget: timers, audio, notifications, sheets,
                                  #   DB loads/saves, build() composition
  session_formatters.dart        # fmtW / fmtSec / fmtShortDate — pure display formatters
  models/
    session_models.dart          # SetData, SessionItem, CardState, SessionStage (in-memory session state)
  audio/
    session_sounds.dart          # WAV tone generators for beeps/ticks/done cues
    session_sound_player.dart    # SessionSoundPlayer service (players + haptics + play* cues)
  widgets/                        # Presentational widgets (no business logic)
    session_top_bar.dart         # SessionTopBar: progress segments, name, elapsed, plan button
    lift_view.dart               # LiftView (+ LiftSetChip): one set, numerals, steppers, Done
    circuit_strip.dart           # CircuitStrip: Now / Then / Then in a circuit round
    rest_view.dart               # RestView: logged line, countdown, RIR row, next set, ±15
    rir_row.dart                 # RirRow: 0–5+ in one row (Rest, Set up after a set, Finish)
    hold_view.dart               # HoldView: a running timed set; the whole surface stops it
    set_up_view.dart             # SetUpView: next exercise, set-up countdown, load, note, ±15, I'm ready
    plan_sheet.dart              # PlanSheet: the whole workout as a pull-up sheet (plan button)
    finish_view.dart             # FinishView: time, sets, volume, changes, new bests, Save workout
    countdown_overlay.dart       # CountdownOverlay: 3-2-1 before a timed station that no Set up precedes
    ready_view.dart              # ReadyView: the workout before Start, or its resume form
    stage_motion.dart            # RiseThenDrain (a Rest/Set up level that rises, then drains) + RevealCurtain (chalk after Start)
    coaching_note_popover.dart   # showCoachingNote: the coaching note, popped when an exercise starts
    session_common.dart          # ActionTile (action-sheet row) + suggestionText
    numeric_keypad.dart          # In-app keypad sheet for weight / reps / duration
    config_stepper.dart          # ConfigStepper used when adding an exercise
    exercise_library_sheet.dart  # ExerciseLibrarySheet — searchable exercise picker
    exercise_notes_sheet.dart    # Saved notes for an exercise
    exercise_swap_sheet.dart     # Saved variations + "Other exercise…"
    rir_sheet.dart               # showRirSheet: not used by the session any more;
                                  #   session_detail_screen still edits RIR with it
```

## Responsibilities

### `active_session_controller.dart` — the session's rules
`ActiveSessionController` holds the session state that defines progress and every
rule that changes it. It has no Flutter or Riverpod dependency, so
`test/active_session_controller_test.dart` covers it directly.

- **State**: `items` (the `SessionItem`s), `setData` (logged values per slot,
  keyed by template-exercise id, #41), cursors `currentItemIdx` / `currentSetIdx`
  / `circuitExerciseIdx`, and `allExercisesDone`. `newItemId()` and
  `newSyntheticTemplateExerciseId()` hand out ids for ad-hoc and swapped items.
- **Completion**: `cardStateFor`, `standaloneSetLogged`, `circuitSlotLogged`,
  `activateItemAt`, `currentEntry` / `currentCircuit` and the circuit labels.
- **Done set**: `advanceAfterDoneSet` moves the cursor and returns a
  `DoneSetOutcome` (rest or auto-start the next exercise).
- **Mutations**: `updateSet`, `skipExercise`, `skipSet`, `reorder`, `removeItem`,
  `removeCircuitExercise`.
- **Save / resume / finish**: `toProgress` / `applyProgress` (the
  `WorkoutProgress` format, #45), `completionSummary` for the
  incomplete-workout confirmation, and `completedSetRows` for the stored
  session.

### `active_session_screen.dart` — effects and composition
`_ActiveSessionScreenState` owns one controller (`_s`) and calls it inside
`setState`. It keeps everything with side effects or UI. Its methods are grouped
by `// ──` banner comments:

- **State fields**: history/PR maps (`_lastSets`, `_prData`, `_prBestReps`,
  `_prDurationData`), the stage timers, audio, and Ready state (`_resumeForm`, `_savedAtMs`).
- **Lifecycle / Load**: init, app-lifecycle handling, loading history and PRs,
  building the initial set values, and resume restore (`_s.applyProgress`).
- **Done set / PR / RIR**: `_onDoneSet` calls `_s.advanceAfterDoneSet`, checks
  the set against the PR maps (`_detectNewBest`, no overlay), remembers it as
  `_lastLogged` and enters the next stage. RIR is picked on the Rest view's
  `RirRow` (`_setLoggedRir` writes `rir` to that set; `rpe` is derived when the
  session is stored).
- **Stages**: `_enterLift`, `_startRest` / `_adjustRest` / `_skipRest` /
  `_onRestComplete`, `_enterStageAfterRest`, `_startSetUp` / `_endSetUp` /
  `_onSetUpComplete`, `_startExerciseTimer` / `_stopExerciseTimer` (Hold), and
  `_restoreStage` after a resume. Rest and Set up share one countdown
  (`_stageTimer`, `_stageSecondsLeft`, `_stageTotalSeconds`, `_stageEndsAt`,
  ticked by `_startStageTicker`); `_adjustRest` is ±15 for both.
- **Exercise timers + Audio**: the hold ticker, the 3-2-1 countdown, sound cues.
- **Notification**: `_updateNotification` (see "The notification" below).
- **Save / restore / Finish**: autosave through `WorkoutProgressStore`, resume,
  the Finish stage (`_enterFinish`, `_finishFromPlan`, `_backToWorkout`) and
  saving the finished session in one transaction (`_finish`, #38).
- **Mutations**: thin wrappers that call the controller, then save progress; swap
  and add, which load history from the DB, stay here.
- **Action sheets**: bottom sheets that call into the mutations, opened from
  the plan's dots.
- **Plan / Finish (build)**: `_openPlan` / `_planSheet` / `_planItems` map
  the session to `PlanSheet`; `_loggedSets` / `_finishView` build `FinishView`.
- **build()**: pure composition — wraps itself in `AppThemeData.session()`, then
  the top bar and the current stage's view inside `StateFlood`; wires the
  widgets in `widgets/` to state + callbacks.

Widgets never touch the state class directly; they communicate **only via
constructor parameters and callbacks** (e.g. `LiftView.onDone`, `RestView.onAdjust`,
`PlanSheet.onReorder`). This is what makes them independently testable and movable.

### `models/session_models.dart`
- `SetData` — the editable value for one set (weight, reps, duration, optional rpe).
- `SessionItem` — wraps a `WodItem` with per-session metadata (`id`, `skipped`,
  `isAdHoc`, `skippedSets`). `id` is a stable unique key used for
  `ReorderableListView` and is preserved across swaps.
- `CardState` — `active | completed | upcoming`, derived by `ActiveSessionController.cardStateFor(i)`
  (the plan sheet's rows use it).
- `SessionStage` — `ready | lift | rest | hold | setUp | finish`, held by the controller. A new
  session begins in `ready`; `ActiveSessionController.start()` leaves it once.

## Stages and the flood

The controller owns the stage (`_s.stage`, `_s.stageEndsAtMs`, `enterStage`);
the screen moves it and runs the timers. What each stage shows:

| Stage | View | Flood | Entered | Leaves |
|---|---|---|---|---|
| Ready | `ReadyView` (no top bar), or its resume form | none | a new session opens; saved progress opens without `autoResume` | Start / Resume, or close (pops, nothing saved) |
| Lift | `LiftView` (weighted, bodyweight, timed; circuits add `CircuitStrip`) | none | Start, end of a rest | Done (or Start for a timed set) |
| Rest | `RestView` | `rest`, or `best` when the set was a new best | a set with `restStageSeconds > 0` | zero, or the primary button |
| Hold | `HoldView` | `hold`, rising to the target | Start (or the circuit autopilot) | Stop / a tap anywhere / the target |
| Set up | `SetUpView` | `setUp`, draining | after a rest that has `setupSeconds` waiting, or straight after the set when there is no rest | zero (go sound), "I'm ready", or −15 to zero |
| Finish | `FinishView` (no top bar) | none | the last set is logged, or "Finish workout" in the plan | Save workout, or "Back to the workout" |

- **The flood** is `StateFlood(flood:, level: _level, child:)`. It builds its
  child twice (ground ink and flood ink, clipped to the level), so **nothing
  inside may hold a `GlobalKey`**, and views take every colour from
  `SessionInk.of(context)`. The flood copy is out of semantics; tests that look
  for text under a flood find two widgets and tap `.first` with
  `warnIfMissed: false`.
- **One animation drives the level**: `_level` (an `AnimationController`).
  Rest and Set up first rise to `left / total` over `AppMotion.rise` and then
  drain linearly to 0, reaching it exactly at the end time (`_drainLevel` with
  a `RiseThenDrain` simulation; again after ±15, keeping what is left of a
  rise); Hold fills it from 0 to 1 over the target, and Hold → Rest rises from
  where the hold left it. The countdown
  text is ticked once a second by `_stageTimer` / `_exerciseTicker`; only the
  clip moves between ticks.
- **Rest** counts down by ticks and re-reads `_stageEndsAt` when the app comes
  back (`didChangeAppLifecycleState`). At zero it beeps and moves on by itself.
  ±15 changes the end time; when the rest outgrows its total, the total grows.
- **Set up** runs when the next set is a different exercise (spec §3):
  `_onDoneSet` passes `wodTemplate.setupSeconds` to `advanceAfterDoneSet`
  and keeps the outcome's `setupSeconds` in `_setupAfterRest`. With a rest,
  the rest shows "<time> to set up after this rest" and "Skip to set-up",
  and `_enterStageAfterRest` starts the set-up when it ends (counted from
  the rest's end, so time spent away from the app counts); without one,
  Set up follows the set at once and shows the set's RIR row
  (`_setUpFollowsSet`). Set-up time 0 turns it off; the same `exerciseId`
  twice in a row skips it. The view shows the newest note of the next
  exercise (`ExerciseNotesDao.getNotesForExercise`, loaded by
  `_loadSetUpNote`). "I'm ready" is ignored for 400 ms after Done (the
  double-tap guard), since it sits where Done was.
- **Circuits**: a station change has no rest and a set-up of
  `restBetweenExercisesSeconds`, or 15 s when that is 0 (decided by the
  controller). When that set-up ends into a timed station, the hold starts
  at once: the set-up's last ticks and go sound are the count-in, so the
  3-2-1 `CountdownOverlay` no longer runs between stations. It still runs
  before a timed station that no set-up precedes (a circuit's first station,
  a new round). A round change rests and does not set up.
- **Hold** stops itself at the target (the set's time, or `repRangeMin`), and
  logs the elapsed time 700 ms later. In a circuit, a timed station starts by
  itself (the autopilot: after its set-up, or after the 3-2-1
  `CountdownOverlay`); standalone timed sets start from the Start button.
- **New best**: detection is unchanged (`personal_record_detection.dart` and
  the PR maps). The rest's flood is `best`, the chime plays, nothing waits for
  a tap. Every new best (live, or an edit of a logged set into one) is kept
  in `_newBests` by exercise id and listed on Finish; there is no overlay.
- **The plan** (`PlanSheet`, opened by the top bar's plan button through
  `_openPlan` with the session theme). It holds every action of the old card
  list:

  | Action | Where in the plan | Screen code |
  |---|---|---|
  | Reorder | drag handle on to-do rows | `_onReorder` → `ActiveSessionController.reorder` (clamped) |
  | Jump to an exercise | tap a to-do row | `_jumpTo`: the same clamped reorder into the current slot |
  | Expand, edit a logged set or round | tap a row, then a set | `_editSet` / `_editCircuitRound` |
  | Swap, notes, add after, skip, remove | dots on an exercise | `_showExerciseActions` |
  | Skip a later set | dots on the exercise being lifted ("Skip set N") | `_skipSet` |
  | Add after, skip, remove a circuit | dots on a circuit | `_showCircuitActions` |
  | Swap, notes, remove a station | dots on a circuit's exercise | `_showCircuitExerciseActions` |
  | Add an exercise at the end | footer | `_showAddExerciseSheet(items.length)` |
  | Finish | "Finish workout" | `_finishFromPlan` |

  The sheet does not hold the plan: the screen's `setState` bumps
  `_planRevision`, and the sheet's `ValueListenableBuilder` rebuilds it with
  new items in the same frame (a reorder that waited a frame would snap
  back). Done rows have no dots and no drag handle (index-based completion);
  skipped and current rows have dots but no handle.
- **Finish** is entered after the last set (`DoneSetOutcome.workoutDone`;
  it then shows that set's RIR row) or from the plan, where the
  incomplete-workout confirmation ("Finish with unfinished work?") comes
  first. Once every set is logged the screen shows Finish whatever the saved
  stage is (`_shownStage`). It counts what `_loggedSets` yields (passed by
  the cursor, not skipped, with a value): sets, volume (weighted sets), the
  change against `SetsDao.getVolumeForPriorSession`, and per exercise the
  top set against the top set of `_lastSets` (null = "First time"). "Save
  workout" calls `_finish`, which saves `completedSetRows` and pops; the
  review sheet and the workout-complete overlay are gone. "Back to the
  workout" goes to Lift, or opens the plan when nothing is left to lift.
- **Resume**: the stage, its end time and the start time (`startedAtMs`)
  are saved with the progress. Saved progress opens on Ready's resume form
  (`_resumeForm`: "Paused N min ago", sets done / left, time so far, Resume,
  Start over, Discard); `autoResume: true` (the Resume button on a Today or
  flash card) skips it. A rest or set-up with time left resumes into that
  stage; anything else is Lift. The elapsed time counts from `startedAtMs`
  (from the resume when a blob has none).
  The set-up that follows a resumed rest is not saved: `_setupAfterResumedRest`
  reads it back from the cursor (a rest that ends at the start of a new item
  whose exercise differs from the item before it).
- **Wake lock**: held through `screenWakeLockProvider` from `initState`,
  released on pause and dispose, taken again on resume. Tests override the
  provider with `FakeScreenWakeLock`.
- **Figures**: `_figureFor(exercise)` fills the figure slot of Lift, Set up,
  Hold and the next-exercise Rest with `ExerciseMedia` (drawn motion or
  attached picture), or null when `exerciseHasMedia` is false so the view
  keeps its no-figure layout. A tap opens `showExerciseMediaSheet`, except on
  Hold (any tap there stops the set). The flood builds the view twice, so
  two figures loop; both start in the same frame and stay in step. Plan rows
  get still thumbnails (`_planThumbnail`).

## Ready

Ready (`SessionStage.ready`, `ReadyView`) is the first stage: context line,
title, exercises / sets / "Minutes, about", the focus line, one `PlanRow`
per exercise with its change marker, and Start in Done's place with
"First: …" under it. The rules are pure controller functions
(`readyFocusLine`, `markerFor`, `readySummary`, `readyFirstLine`,
`resumeLine`, `estimateMinutes`). **Before Start nothing is saved, notified
or logged and no coaching note pops** (`_onReady` gates `_saveProgress`,
`_updateNotification` and the coaching note); the wake lock is held. Edit
plan opens the plan sheet; its edits only change the plan. Start
(`_startWorkout`) calls `_s.start()`, sets the start time, plays the heavy
haptic and go sound, shows the first notification, saves, and arms the
400 ms Done guard, since Done sits where Start was.

## Motion

Timings come only from `AppMotion` (`lib/theme/app_theme.dart`): `quick`,
`rise`, `settle`, `enter`, `exit`, `count`, `stagger`, and the curves
`weight` (arriving) and `drain` (leaving); timers stay `Curves.linear`.
Every animation is a cut when `MediaQuery.disableAnimationsOf` is true
(`AppMotion.of` / `AppMotion.reduced`), and nothing delays a tap.

- **Route**: `sessionRoute(page, origin:)` (`lib/widgets/session_route.dart`)
  grows the iron ground from the pressed button's rectangle on enter and
  lets the top edge fall on leave. The four places that open the session
  use it; everything else keeps `glassRoute`.
- **Start / Resume**: `_playReveal` holds Ready (`_heldReady`) under the
  chalk (`RevealCurtain`) while it rises, swaps to the first stage at full,
  then drains. Input is absorbed during the rise only.
- **Stage views** fade in on a stage change (`_viewFade`, `quick`); a set
  change inside Lift does not fade.
- **Both flood copies must show the same frame.** Animations inside a view
  run once per copy: drive them from one controller passed in (as
  `_viewFade`) or from state created on the same frame with the same inputs
  (`CountUp`, the new-best swell, the top bar's segment fill).
- **Views**: numerals roll their changed digits (`RollingNumeral` in
  `NumeralStepper`); Finish counts up (`CountUp`); the new-best headline
  swells once (`RestView.newBestSwellDelay` = `rise`, so it waits for the
  flood); Ready's rows arrive `stagger` apart and their figures play once
  (`plays: 1`), the lead one looping.
- The debug gallery's "Session motion" page plays each item on demand.

## The notification

`_updateNotification` keeps the ongoing workout-status notification
(`NotificationService.showWorkoutStatus`, id `2001`) in step with the stage.
It is called whenever the stage, its end time or the active item changes. It
shows state only, with no action buttons (spec §9, decision 5):

| Stage | Title | Body | Timer |
|---|---|---|---|
| Lift | exercise | "Set 2 of 3 · 82.5 kg × 8" ("Round" in a circuit) | none |
| Rest | "Rest · <exercise of the next set>" | "Next · set 3 of 3 · 82.5 kg × 8" | counts down to the rest's end |
| Set up | "Set up · <next exercise>" | "Next · set 1 of 3 · 60 kg × 10" | counts down to the set-up's end |
| Hold | exercise | "Set 1 of 3 · hold" | counts up from the start |
| 3-2-1 | exercise | "Get ready · set 1 of 3" | none |
| Finish | "Finish · <workout>" | "All sets done" | none |

The values are left out when the set has none. The rest alert (id `2002`,
`scheduleRestTimerAlert` / `showRestCompleteAlert`) is scheduled for a rest
only, never for Set up. Leaving the screen cancels both.

## State management

- **Riverpod** (`ConsumerStatefulWidget`, `ref.read/watch`) for data/DI: database
  access and providers. Matches the rest of the app.
- **`setState`** for local, per-session UI state inside `_ActiveSessionScreenState`.

The controller is a plain object owned by the screen, not a Riverpod provider:
the session lives exactly as long as the screen. Moving the swap/add flows
(which also read the DB) into it is a possible next step.

## Key invariants (read before editing reorder / completion logic)

- **Completion is index-based**: `cardStateFor(i)` = `completed` if
  `items[i].skipped` **or** `i < currentItemIdx`; `active` if
  `i == currentItemIdx`; else `upcoming`.
- **Reorder is drag-and-drop only** (there is no Move Up/Down), in the plan
  sheet. Completed/skipped items and the current item are offered **no drag
  handle**, so a done exercise cannot be dragged. "Jump" is a reorder into
  the current slot. `ActiveSessionController.reorder` keeps `currentItemIdx` fixed
  and clamps drops so the completed region (indices `< currentItemIdx`) never
  changes — this prevents an exercise from being falsely marked done during a
  reorder.
- **Reorder is in-memory**: the reordered order is not restored after an app-kill
  resume (resume reapplies skip state by position). Changing this requires
  persisting item identity/order in `toProgress` / `applyProgress`.

## Conventions for extending this feature

- Add new presentational pieces as their own file under `widgets/`, with a **public**
  class (matches `screens/home/widgets/`). Keep single-use sub-widgets private in the
  same file. A stage view sits inside `StateFlood`: no `GlobalKey`, colours from
  `SessionInk`.
- Widgets stay logic-free: pass data in, emit events via callbacks.
- New session rules go into `ActiveSessionController`, with a unit test. Side
  effects (timers, sound, notifications, sheets, DB) go into
  `_ActiveSessionScreenState`, which exposes them to widgets through callbacks in
  `build()`.
- Reuse `session_formatters.dart` for number/time formatting; don't re-implement.
