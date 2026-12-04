# Active session "the phone stays down": implementation plan

**Goal:** build the session loop in
[`docs/specs/2026-12-04-active-session-phone-stays-down.md`](../specs/2026-12-04-active-session-phone-stays-down.md).
Read the spec first; this plan only says who builds what, in which order.
**Design sources:** `docs/specs/assets/2026-12-04-active-session/` (one measured HTML file per screen).
**Shape:** thirteen tickets, S1 to S13. Three run in parallel at the start, five in parallel in the
middle, then one serial lane of four on `active_session_screen.dart`, then a gym round.

---

## 1. How to run it

- **Repo.** Only the fork, `mrafik92/workout-tracker`. Never push, open PRs or file issues upstream.
- **Integration branch.** `feat/session-loop`, created from the fork's `main` once the prerequisites
  in §2 are merged. Every ticket branches from it as `session/NN-<slug>` and opens its PR **into
  `feat/session-loop`**, not into `main`. A push to `main` publishes a release APK, and the screen is
  not usable between S9 and S11. One final PR takes `feat/session-loop` into `main` (S13).
- **Tracking.** One tracking issue and one issue per ticket on the fork, label `session-loop`. An
  issue closes when its PR is merged into `feat/session-loop`.
- **Each ticket ends with** `flutter analyze` reporting "No issues found!" and `flutter test` green
  (both CI-enforced). Schema or DAO changes regenerate and commit `*.g.dart`.
- **File ownership.** A ticket edits only the files it owns (§5). If it needs a change in another
  ticket's file, it says so on its issue instead of editing. This is what keeps the parallel tickets
  free of conflicts. Stage explicit paths only; never `git add -A`.
- **House rules** are in `CLAUDE.md`: kit components from `widgets/ui/ui.dart`, no hex or `Colors.*`
  in a screen, sentence case, no emoji, presentational widgets with data in and callbacks out, bug
  fixes with a regression test. `lib/screens/log/ARCHITECTURE.md` is required reading for S2 and
  S9 to S12.

## 2. Prerequisites

These are not part of this work, but it cannot start cleanly without them.

| | What | Blocks |
|---|---|---|
| P0 | Commit this plan, the spec and `docs/specs/assets/2026-12-04-active-session/` to `main`. Worktrees do not see uncommitted files. | everything |
| P1 | Merge PRs #48 → #51 → #52 → #53 in that order (they are stacked). They add `ActiveSessionController` and `WorkoutProgressStore`. | S2, S3, S9 to S12 |
| P2 | Merge PR #50 (schema v29). | S3 |
| P3 | Merge or close PR #37 (more themes). It edits the same theme and appearance files as S1. | S1 |
| P4 | Merge PR #49 (notification ids). It edits `NotificationService`. | S12 only |
| P5 | Land `feat/exercise-motion` (the figures; today uncommitted in `.claude/worktrees/exercise-motion`, schema v29, so it renumbers after #50). **Owner's call, not the orchestrator's.** | nothing (soft) |

P5 is soft: every view takes its figure as an optional `Widget`. If the figures have not landed when
S9 starts, S9 passes none and a follow-up issue wires `ExerciseMedia` in later.

## 3. Dependency graph

```mermaid
graph LR
  P[Prerequisites P0 to P3] --> S1[S1 Foundation]
  P --> S2[S2 Stage machine]
  P --> S3[S3 Set-up time data]
  S1 --> S4[S4 Top bar and Lift view]
  S1 --> S5[S5 Rest view]
  S1 --> S6[S6 Set-up and Hold views]
  S1 --> S7[S7 Plan sheet]
  S1 --> S8[S8 Finish view]
  S2 --> S9[S9 Stage host]
  S4 --> S9
  S5 --> S9
  S6 --> S9
  S9 --> S10[S10 Set-up stage]
  S3 --> S10
  S9 --> S11[S11 Plan and Finish]
  S7 --> S11
  S8 --> S11
  S10 --> S12[S12 Notification and cleanup]
  S11 --> S12
  S12 --> S13[S13 Gym round and release]
```

| Ticket | Depends on | Can run alongside |
|---|---|---|
| S1 Foundation | P0, P3 | S2, S3 |
| S2 Stage machine | P0, P1 | S1, S3, S4 to S8 |
| S3 Set-up time data | P0, P1, P2 | S1, S2, S4 to S9, S11 |
| S4 Top bar and Lift view | S1 | S2, S3, S5 to S8 |
| S5 Rest view | S1 | S2, S3, S4, S6 to S8 |
| S6 Set-up and Hold views | S1 | S2, S3, S4, S5, S7, S8 |
| S7 Plan sheet | S1 | S2 to S6, S8, S9, S10 |
| S8 Finish view | S1 | S2 to S7, S9, S10 |
| S9 Stage host | S1, S2, S4, S5, S6 | S3, S7, S8 |
| S10 Set-up stage | S9, S3, S6 | S7, S8 |
| S11 Plan and Finish | S9, S7, S8 | S3 |
| S12 Notification and cleanup | S10, S11, P4 | nothing |
| S13 Gym round and release | S12 | nothing |

## 4. Waves

1. **Wave 1, three in parallel:** S1, S2, S3.
2. **Wave 2, five in parallel, starts when S1 is merged:** S4, S5, S6, S7, S8. S2 and S3 may still be
   running.
3. **Wave 3, one at a time:** S9, then S10 and S11 in either order, then S12. All four rewrite
   `active_session_screen.dart`, so they never overlap. S9 can start as soon as S1, S2, S4, S5 and S6
   are merged; it does not wait for S7, S8 or S3.
4. **Wave 4:** S13, with the owner.

The critical path is S1 → S4/S5/S6 → S9 → S10 → S11 → S12 → S13. S1 is the only ticket that holds
up five others, so it goes first and gets reviewed first.

## 5. File ownership

| Ticket | Owns |
|---|---|
| S1 | `lib/theme/app_theme.dart`, `pubspec.yaml`, `pubspec.lock`, `assets/fonts/`, `lib/services/screen_wake_lock.dart`, `lib/widgets/ui/state_flood.dart`, `lib/widgets/ui/numeral_stepper.dart`, `lib/widgets/ui/ui.dart`, `lib/screens/debug/ui_gallery_screen.dart`, `lib/screens/settings/widgets/appearance_sheets.dart`, `lib/providers/theme_provider.dart`, `test/theme_contrast_test.dart`, `test/hub_profile_screen_test.dart`, new tests for the kit pieces |
| S2 | `lib/screens/log/active_session_controller.dart`, `lib/screens/log/models/session_models.dart`, `lib/models/workout_progress.dart`, `lib/services/workout_progress_store.dart`, `test/active_session_controller_test.dart`, `test/workout_progress_store_test.dart` |
| S3 | `lib/database/` (table, `app_database.dart`, DAOs, `*.g.dart`), the workout editor screens under `lib/screens/settings/` and `lib/screens/flash/` that edit a workout's rest time, the new migration test |
| S4 | new: `lib/screens/log/widgets/session_top_bar.dart`, `lift_view.dart`, `circuit_strip.dart`, their tests |
| S5 | new: `lib/screens/log/widgets/rest_view.dart`, `rir_row.dart`, their tests |
| S6 | new: `lib/screens/log/widgets/set_up_view.dart`, `hold_view.dart`, their tests |
| S7 | new: `lib/screens/log/widgets/plan_sheet.dart`, its test |
| S8 | new: `lib/screens/log/widgets/finish_view.dart`, its test |
| S9 to S12 | `lib/screens/log/active_session_screen.dart`, `test/active_session_finish_flow_test.dart`, the old widgets in `lib/screens/log/widgets/`, `lib/services/notification_service.dart` (S12), `lib/screens/log/ARCHITECTURE.md`, `CLAUDE.md`, `PROJECT.md` (S12). After S1 is merged the gallery file passes to S9. |

Wave 2 tickets add **no** gallery entries; S9 adds one "Session stages" gallery page for all of them.

---

## 6. Tickets

### S1. Foundation: tokens, type, flood, stepper, wake lock

Spec §6 and the first three bullets of §7.

- `AppColors.session`: the Iron and chalk set of §6.1, fixed (it ignores accent scheme and
  brightness). `AppThemeData.session()` builds a `ThemeData` from it.
- Flood tokens for `rest`, `best`, `setUp`, `hold`, each with flood, text, muted, inset, primary
  and on-primary. A `ThemeExtension` registered in every theme with the same values.
- `BackgroundStyle.iron` ("Iron", "Warm cast-iron black") using the same ground, listed in
  Hub → Appearance. The default stays `slate`.
- Font: add `assets/fonts/BarlowCondensed-Bold.ttf` and its `OFL.txt` (from the `google/fonts`
  repository, `ofl/barlowcondensed`), family `BarlowCondensed`, weight 700.
- `AppTypography`: `sessionTimer`, `sessionSetUp`, `sessionValue`, `sessionStat`, `sessionNext` with
  tabular figures.
- `StateFlood` and `SessionInk` (spec §7 "The flood"). The level is a `ValueListenable<double>` or
  `Animation<double>` so only the clip repaints. The flood copy is excluded from semantics. Document
  on the class that children must not hold a `GlobalKey`.
- `NumeralStepper`: a numeral with a label, minus and plus (48 px targets), vertical drag to step,
  tap on the numeral for a callback. The numeral shrinks to fit (`FittedBox`), never overflows.
- `wakelock_plus` and `ScreenWakeLock` (interface, real implementation that swallows platform
  errors, Riverpod provider so tests can override it).
- Gallery entries for `StateFlood` (all four floods, draining) and `NumeralStepper`.

**Done when:** contrast tests cover the Iron ground and every text-on-flood pair at 4.5:1; a widget
test shows `StateFlood` at level 0, 0.5 and 1 building both copies with the right ink; Appearance
offers Iron and it survives a restart.

### S2. Stage machine

Spec §3 and §5 "Resume". Logic only; no visible change.

- `SessionStage { lift, rest, setUp, hold, finish }`.
- `DoneSetOutcome.setupSeconds`. `advanceAfterDoneSet` takes the workout's set-up time as an
  optional parameter (default 0, so the current screen keeps compiling and behaving as today).
- Rules: a different next exercise gets the workout's set-up time; the same `exerciseId` next gets
  none; a circuit station change gets no rest and a set-up of `restBetweenExercisesSeconds`, or 15
  when that is zero; a round change gets `restBetweenRoundsSeconds` and no set-up; the last set of
  the workout gets neither.
- A getter that describes the set that comes next (exercise, set number of total, prefilled
  values), for the Rest and Set up screens.
- `WorkoutProgress`: optional `stage` and `stageEndsAtMs`, written by `toProgress`, read back with
  the rule "expired or missing means Lift".

**Done when:** `active_session_controller_test.dart` covers every rule above including the last
set, a skipped next exercise and the same exercise twice; `workout_progress_store_test.dart` proves
an old blob still loads and a new one round-trips.

### S3. Set-up time data

Spec §5 "Set-up time" and §7 "Schema". Follow the schema checklist in `CLAUDE.md`.

- `wod_templates.setupSeconds`, integer, default 60. Next free `schemaVersion`; guarded
  `addColumn`; `test/migration_vN_setup_seconds_test.dart` from the v21 template.
- Every place that copies or creates a workout template carries the value (search for
  `restSeconds: Value(`).
- A "Set-up time" field next to the workout's rest time wherever that is edited, with 0 allowed
  and shown as "Off".

**Done when:** the migration test passes from the previous schema, a duplicated workout keeps its
set-up time, and the field saves.

### S4. Top bar and Lift view

Design: `lift.html`, `circuit.html`. Spec §4 "Top bar", "Lift", "Circuit". New files only.

- `SessionTopBar`: segment fractions, workout name, elapsed text, `onOpenPlan`.
- `LiftView`: optional figure, title, subtitle, mode (weighted, bodyweight, timed), the values,
  history line, advice line, set chips (done, current, to do, skipped), optional `CircuitStrip`,
  the Done button's label and sub-label. Callbacks: value changed, numeral tapped (keypad), chip
  tapped, done.
- All colours from `SessionInk` and the theme. Uses `NumeralStepper`.

**Done when:** widget tests render the three modes and the circuit variant at 390 × 844 and
360 × 640 without overflow, and every callback fires.

### S5. Rest view

Design: `rest.html`, `rest-new-best.html`, `rest-next-exercise.html`. Spec §4. New files only.

- `RestView`: logged line, new-best line (title and "beats" text) or none, countdown text, optional
  `RirRow`, the next block (label, value, optional figure, optional set-up hint), −15 / +15 and the
  primary button's label. Callbacks: adjust, start next, RIR picked.
- `RirRow`: 0 to 5+, selected value, target hint. Reused on Set up and Finish.
- Built to sit inside `StateFlood`: it never paints its own background.

**Done when:** widget tests cover the three variants under both inks (ground and flood) and both
sizes, and the callbacks fire.

### S6. Set-up and Hold views

Design: `set-up.html`, `hold.html`. Spec §4. New files only.

- `SetUpView`: figure, name, plan line, countdown text, load for set 1, optional note, optional
  `RirRow` slot (a `Widget?`, filled by the host), −15 / +15, "I'm ready".
- `HoldView`: figure, name, elapsed text, target and best line, Stop; the whole surface calls
  `onStop`.

**Done when:** widget tests as in S5.

### S7. Plan sheet

Design: `plan.html`. Spec §4 "The plan". New file only.

- `PlanSheet` for `showAppSheet`: one row per plan item (figure thumbnail, name, sets summary,
  state: done, current, to do, skipped), circuits as a group with their exercises. Rows after the
  current one can be dragged; done rows cannot (the rule in `ARCHITECTURE.md`).
- Callbacks only: reorder, open actions for an item, open actions for a circuit exercise, edit a
  logged set, add exercise, finish. The existing action sheets stay in the screen.

**Done when:** widget tests cover a mixed plan (done, current, to do, a circuit, a skipped item),
drag is offered only on rows after the current one, and callbacks fire.

### S8. Finish view

Design: `finish.html`. Spec §4 "Finish". New file only.

- `FinishView`: time, sets, volume; volume change line; new-best lines; one row per exercise with
  its top set and change; optional `RirRow` slot for the last set; "Back to the workout";
  "Save workout" with a saving state.

**Done when:** widget tests cover a workout with and without a new best and with a missing
previous session.

### S9. Stage host (first ticket of the serial lane)

Spec §3, §4, §5, §7 "Screen". This is where the screen changes.

- Wrap the screen in `AppThemeData.session()`. Hold the wake lock while it is in the foreground.
- `build()` becomes: top bar, then the view for the current stage inside `StateFlood`. Keep
  `ResumePromptOverlay` and `CountdownOverlay` (the latter only before a timed hold).
- Lift for all three tracking modes and for circuits; Hold for a running timed set; Rest with its
  new-best and next-exercise variants. Steppers call `_onSetChanged`; numerals open the keypad;
  chips open the edit sheet.
- `_onDoneSet`: no PR overlay and no RIR sheet. A PR sets the rest's flood to `best` and plays the
  chime; the RIR row writes `rir` to the set just logged.
- Rest: one animation drives the level; ±15 s; moves on at zero.
- Until S11, keep a Finish action in the top bar so a session can still be saved.
- Rewrite `active_session_finish_flow_test.dart` for the new flow. Add the "Session stages" page
  to the debug gallery.

**Done when:** a weighted workout, a timed set and a circuit can each be logged end to end in a
widget test with one tap per set; a PR produces the `best` rest and no overlay; the stored session
is identical to what the old flow stored (assert on the DAO rows).

### S10. Set-up stage

Spec §3 rules, §4 "Set up", §5 "Set-up time" and "Resume".

- Pass `wodTemplate.setupSeconds` to the controller; run the Set up stage after a rest, or directly
  after the set when there is no rest; "Skip to set-up" on the rest before a new exercise.
- Load the newest note of the next exercise (`ExerciseNotesDao.getNotesForExercise`).
- Circuits: Set up between stations; the countdown overlay no longer runs there.
- Save and restore the stage and its end time.

**Done when:** widget tests cover exercise change with and without rest, set-up time 0, a circuit
station change, the same exercise twice, and a resume in the middle of a set-up.

### S11. Plan and Finish

Spec §4 "The plan", "Finish".

- The plan button opens `PlanSheet`, wired to the existing reorder, skip, swap, add, notes and
  edit code. Remove the temporary Finish action from S9.
- Finish stage: reached after the last set, or from the plan (the incomplete-workout confirmation
  stays). Compute time, sets, volume, the change against `getVolumeForPriorSession`, the
  per-exercise change from the last-session data the screen already loads, and the new bests.
  "Save workout" calls the existing `_finish`; the review sheet and the workout-complete overlay
  go.

**Done when:** every action reachable on the old list is reachable from the plan and has a widget
test (reorder clamping included); finishing early and finishing complete both save the same rows as
before.

### S12. Notification and cleanup

- `_updateNotification`: titles and countdowns for Rest ("Rest · <exercise>", next set in the
  body) and Set up ("Set up · <next exercise>"). No actions.
- Delete the widgets nothing imports any more (spec §7 "Retired"). Update
  `lib/screens/log/ARCHITECTURE.md` (stages, the flood, the new widget list), the session lines in
  `CLAUDE.md`, and `PROJECT.md`.

**Done when:** `flutter analyze` is clean with the files removed and the docs describe the screen
as built.

### S13. Gym round and release

With the owner. Install a build of `feat/session-loop` on the phone, run two full workouts with the
phone on the floor (one with a circuit and a timed hold), and apply the two tests in spec §10. Fix
what the gym shows as small tickets on the same branch. Then open the PR from `feat/session-loop`
into `main`.

---

## 7. Risks

- **Two copies of every stage view.** `StateFlood` builds its child twice. No `GlobalKey` inside,
  identical layout in both copies, and the flood copy out of the semantics tree. The motion figure
  runs twice; if the two drift visibly at the level, give both the same animation.
- **Wake lock in tests.** Always through the provider; widget tests override it.
- **Schema version race.** S3 takes the next free version when it is written. If #50 or the
  exercise-motion branch lands after it, the later one renumbers.
- **Circuits change behaviour.** A zero rest between stations used to mean a 3-2-1 countdown and
  now means a 15 s set-up that "I'm ready" skips. This is decision 4 in the spec; S13 checks how it
  feels.
- **Small phones.** The design is 390 × 844. Every view is tested at 360 × 640, and numerals
  shrink to fit.
