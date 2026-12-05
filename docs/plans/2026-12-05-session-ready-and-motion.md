# Session Ready stage and motion: implementation plan

**Goal:** build [`docs/specs/2026-12-05-session-ready-and-motion.md`](../specs/2026-12-05-session-ready-and-motion.md).
Read that spec and the session spec it extends
([`2026-12-04-active-session-phone-stays-down.md`](../specs/2026-12-04-active-session-phone-stays-down.md))
first; this plan only says who builds what, in which order.
**Design sources:** `docs/specs/assets/2026-12-05-session-ready/`.
**Shape:** eight tickets, R1 to R8. Two run in parallel at the start, three in parallel in the
middle, then a serial lane of two on `active_session_screen.dart`, then a tuning round on a phone.

---

## 1. How to run it

- **Repo.** Only the fork, `mrafik92/workout-tracker`. Never push, open PRs or file issues upstream.
- **Integration branch.** `feat/session-intro`, created from the fork's `main`. Every ticket
  branches from it as `intro/NN-<slug>` and opens its PR **into `feat/session-intro`**. A push to
  `main` publishes a release APK, so nothing goes to `main` until the owner has done R8.
- **First commit.** This plan, the spec and `docs/specs/assets/2026-12-05-session-ready/` are
  untracked in the root checkout. Commit exactly those paths as the first commit of
  `feat/session-intro`; worktrees do not see uncommitted files.
- **Tracking.** One tracking issue and one issue per ticket on the fork, label `session-intro`. An
  issue closes when its PR is merged into `feat/session-intro` (close it by hand; a PR into a
  non-default branch does not).
- **Each ticket ends with** `flutter analyze` reporting "No issues found!" and `flutter test` green.
- **File ownership.** A ticket edits only the files it owns (§4). If it needs a change in another
  ticket's file it says so on its issue. Stage explicit paths only; never `git add -A`.
- **House rules** are in `CLAUDE.md` and `lib/screens/log/ARCHITECTURE.md`. Two that matter here:
  everything under a `StateFlood` is built twice, so no `GlobalKey` and no state that the two
  copies could disagree on; and every colour comes from `SessionInk` or the theme.
- **Motion rule for every ticket:** durations and curves come from `AppMotion` only, and every
  animation is a cut when `MediaQuery.disableAnimationsOf(context)` is true. Each animated widget
  has a test with reduced motion on.

## 2. Dependency graph

```mermaid
graph LR
  R1[R1 Motion foundation] --> R3[R3 Ready view]
  R1 --> R4[R4 Session route]
  R1 --> R5[R5 View motion]
  R2[R2 Ready rules] --> R6[R6 Ready wiring]
  R3 --> R6
  R1 --> R7[R7 Stage motion]
  R6 --> R7
  R4 --> R8[R8 Docs and tuning round]
  R5 --> R8
  R7 --> R8
```

| Ticket | Depends on | Can run alongside |
|---|---|---|
| R1 Motion foundation | nothing | R2 |
| R2 Ready rules | nothing | R1, R3, R4, R5 |
| R3 Ready view | R1 | R2, R4, R5 |
| R4 Session route | R1 | R2, R3, R5, R6, R7 |
| R5 View motion | R1 | R2, R3, R4, R6, R7 |
| R6 Ready wiring | R2, R3 | R4, R5 |
| R7 Stage motion | R1, R6 | R4, R5 |
| R8 Docs and tuning round | R4, R5, R7 | nothing |

## 3. Waves

1. **Wave 1, two in parallel:** R1, R2.
2. **Wave 2, three in parallel, starts when R1 is merged:** R3, R4, R5.
3. **Wave 3, one at a time:** R6 (as soon as R2 and R3 are merged), then R7. Both rewrite
   `active_session_screen.dart`. R4 and R5 may still be running beside them.
4. **Wave 4:** R8, with the owner.

The critical path is R1 → R3 → R6 → R7 → R8. Review R1 first.

## 4. File ownership

| Ticket | Owns |
|---|---|
| R1 | `lib/theme/app_theme.dart`, `lib/widgets/ui/rolling_numeral.dart` (new), `lib/widgets/ui/count_up.dart` (new), `lib/widgets/ui/numeral_stepper.dart`, `lib/widgets/ui/ui.dart`, `lib/widgets/ui/motion_figure.dart`, `lib/widgets/exercise_media.dart`, `lib/screens/debug/ui_gallery_screen.dart`, `test/numeral_stepper_test.dart`, new tests |
| R2 | `lib/screens/log/active_session_controller.dart`, `lib/screens/log/models/session_models.dart`, `lib/models/workout_progress.dart`, `lib/services/workout_progress_store.dart`, `test/active_session_controller_test.dart`, `test/workout_progress_store_test.dart` |
| R3 | `lib/screens/log/widgets/ready_view.dart` (new), `lib/screens/log/widgets/plan_sheet.dart` (only to make the row public), `test/ready_view_test.dart` (new), `test/plan_sheet_test.dart` |
| R4 | `lib/widgets/session_route.dart` (new), `lib/screens/home/widgets/next_workout_card.dart`, `lib/screens/home/widgets/flash_workout_home_card.dart`, `lib/screens/home/week_wods_screen.dart`, `lib/screens/flash/flash_workouts_screen.dart`, new test |
| R5 | `lib/screens/log/widgets/finish_view.dart`, `session_top_bar.dart`, `rest_view.dart`, their tests |
| R6, R7 | `lib/screens/log/active_session_screen.dart`, `lib/screens/log/widgets/resume_prompt_overlay.dart` (deleted in R6), `test/active_session_finish_flow_test.dart`, `test/ui_gallery_session_test.dart`. After R1 is merged the gallery file passes to R7. |
| R8 | `lib/screens/log/ARCHITECTURE.md`, `CLAUDE.md`, `PROJECT.md`, token values in `app_theme.dart` |

---

## 5. Tickets

### R1. Motion foundation

Spec §4 "Tokens", §6 "Kit and theme".

- `AppMotion` in `app_theme.dart`: the durations and curves of spec §4, plus one helper that
  returns `Duration.zero` when the context asks for reduced motion.
- `RollingNumeral`: shows a string of digits in a given style; when the value changes, only the
  changed digits slide vertically (`quick`), up when the new value is larger and down when it is
  smaller (the caller passes the direction or a comparable value). Tabular widths, no layout jump.
  `NumeralStepper` uses it for its numeral.
- `CountUp`: counts a number from zero to its value once (`count`, `weight`) and formats it through
  a callback, so it can show `52:40`, `15` and `4.9 t`.
- A play-once option on `MotionFigure` and `ExerciseMedia` (for example `plays: 1`): the figure
  performs that many reps and then holds its still pose. Default behaviour is unchanged.
- A "Session motion" page in the debug gallery with one button per item that exists so far
  (digit roll, count-up, figure plays once). R7 adds the stage items to the same page.

**Done when:** widget tests cover a roll up, a roll down, an unchanged digit that does not move, the
count-up's end value, play-once ending on the still pose, and all of them under reduced motion.

### R2. Ready rules

Spec §3 and §6 "Controller". Logic only.

- `SessionStage.ready`. A new session begins in it; `start()` moves it to Lift. A session restored
  from progress does not pass through `ready` in the controller (the screen decides whether to show
  the resume form).
- Pure functions, unit-tested: the focus line (spec §3 table), the per-exercise change marker, the
  minutes estimate, the "First: …" line for Start and the "… · set N of M" line for Resume.
- `WorkoutProgress.startedAtMs`, optional and additive; written by `toProgress`, kept across saves.
- The screen is not yours. If adding the enum value makes a `switch` in
  `active_session_screen.dart` non-exhaustive, add the smallest case that treats `ready` like
  `lift`, say so in the PR, and change nothing else there. Until R6, the screen must behave as
  today (it calls `start()` right after load, or the controller keeps a way to begin in Lift).

**Done when:** `active_session_controller_test.dart` covers every row of the focus table, the
markers for the three tracking modes, the estimate for a plain workout, a circuit and a timed
exercise, and `start()`; `workout_progress_store_test.dart` proves an old blob loads and a new one
keeps `startedAtMs`.

### R3. Ready view

Design: `ready.html`, `ready-resume.html`. Spec §3 and the "Ready arrives" row of §5.

- Make the plan sheet's row a public `PlanRow` (same look, same tests) and use it in both.
- `ReadyView`: context line, title, three stats (label and value each), optional focus line, rows
  (thumbnail widget, name, summary, marker text and its tone, state: to do, done, next), the
  primary button's word and sub-label, and for the resume form the two text actions. Callbacks:
  close, edit plan, primary, start over, discard. No logic.
- Arrival motion inside the view: rows `stagger` in (at most eight staggered); each row's figure
  plays once as it lands, the first keeps moving. The primary button is live from the first frame.
- The list scrolls; the button stays fixed.

**Done when:** widget tests cover both forms, a twelve-exercise workout (scrolls, button still
visible), a circuit group, 390 × 844 and 360 × 640 without overflow, every callback, and reduced
motion (rows present at once).

### R4. Session route

Spec §5 "Enter" and "Leave", §6 "Route".

- `sessionRoute<T>(Widget page, {Rect? origin})`: enter by growing a clip from `origin` to the full
  screen (`enter`, `weight`), with the session ground painted under the page so the first frame is
  iron; leave by a clip whose top edge falls (`exit`, `drain`). No origin: rise from the bottom.
  Reduced motion: a plain cut.
- Use it at the four places that push `ActiveSessionScreen`, passing the pressed button's global
  rectangle where there is one. `glassRoute` stays for everything else.

**Done when:** a widget test pushes and pops the route with and without an origin and under reduced
motion, and the four entry points still open the session (their existing tests pass).

### R5. View motion

Spec §5 "A set is logged", "New best", "Finish".

- `FinishView`: time, sets and volume through `CountUp`; the lines under them fade in after,
  `stagger` apart. It must end on exactly the values it shows today.
- `SessionTopBar`: a segment animates to its new fill (`rise`).
- `RestView`: the new-best headline swells once to 1.06 and back (`settle`) when it first appears.
  Both `StateFlood` copies must show the same frame: drive it from one implicit animation with the
  same key in both, or from an animation passed in.

**Done when:** the existing tests of the three views still pass after pumping to the end, and new
tests cover the end state and reduced motion.

### R6. Ready wiring (first ticket of the serial lane)

Spec §3. Behaviour only; stage changes may still cut.

- After load the screen shows `ReadyView` for a new session; for a saved one without `autoResume`
  it shows the resume form; with `autoResume` it goes straight to the saved stage as today.
- Start: `start()`, set the start time, heavy haptic and `playGoSound`, first notification, first
  save. Before Start: no notification, no save, no coaching note.
- The elapsed time everywhere (top bar, plan, Finish) runs from the start time, restored from
  `startedAtMs` on a resume.
- Edit plan opens the plan sheet from Ready; close pops the route.
- Start over and Discard reuse the existing restart and discard code, with `showAppConfirm`
  (`destructive: true` for discard). Delete `resume_prompt_overlay.dart`.
- Rewrite the affected widget tests.

**Done when:** widget tests cover: open → Ready → nothing saved or notified → Start → first Lift
with the clock at 0:00; saved progress → resume form → Resume lands on the saved stage with the
elapsed time carried over; Start over; Discard; `autoResume` skipping Ready; and a finished session
storing the same rows as before.

### R7. Stage motion

Spec §5 "Start", "Done → Rest or Set up", "Hold → Rest", "Rest or Set up → Lift".

- Start and Resume: the chalk flood rises over Ready, the view swaps at full, the flood drains to
  show the stage. Input during it is ignored for the length of the rise only.
- Entering Rest or Set up: the flood rises (`rise`) and then drains linearly for the remaining
  time, so the countdown ends when it always did.
- Stage views fade through (`quick`) on a change; a set change inside Lift does not fade.
- Add the stage items to the gallery's "Session motion" page.

**Done when:** widget tests show the rest still ends at the same second with and without the rise,
±15 s during a rise behaves, a double tap on Start starts once, and everything cuts under reduced
motion.

### R8. Docs and tuning round

- Update `lib/screens/log/ARCHITECTURE.md` (Ready, the route, the motion rules), `CLAUDE.md` and
  `PROJECT.md`.
- **Stop here for the owner.** Build `feat/session-intro` for the phone. The owner runs a workout
  and judges each row of spec §5; tuning is changing `AppMotion` values only. The PR into `main` is
  the owner's call.

---

## 6. Risks

- **Two copies under the flood.** Any animation inside a stage view runs twice. Keep both copies
  on the same clock (R5's swell, R7's fade), or the level will show a seam.
- **One ticker.** The screen state uses `SingleTickerProviderStateMixin` for the level. R7 needs
  more controllers and switches the mixin.
- **The entry files move.** The Today and flash screens are being reworked elsewhere. R4 rebases
  on `main` through the integration branch before it is reviewed, and touches only the push call.
- **The estimate is rough.** "Minutes, about" is arithmetic, not history. If it reads wrong in the
  gym, R8 changes the 45 s constant.
- **Not felt yet.** There is no motion prototype. The gallery page from R1 and R7 is where the
  motion is first seen, and R8 exists to tune it.
