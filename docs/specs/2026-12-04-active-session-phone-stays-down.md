# Active session: the phone stays down

**Date:** 2026-12-04
**Status:** design and decisions approved by the owner on 2026-12-04. Nothing implemented.
**Plan:** [`docs/plans/2026-12-04-active-session-phone-stays-down.md`](../plans/2026-12-04-active-session-phone-stays-down.md)
(tickets, dependencies, what can run in parallel).
**Scope:** `lib/screens/log/` (screen, controller, widgets), the session part of
`lib/theme/app_theme.dart`, `NotificationService.showWorkoutStatus`, one new column on `wod_templates`.
**Supersedes:** the session layout in `2026-05-05-active-session-ux-redesign.md`,
`2026-05-05-rest-timer-pill.md`, and the PR overlay and RIR sheet flow in
`2026-05-16-pr-celebration-coaching-rpe.md`. `2026-12-03-ui-rework-design.md` still holds everywhere
outside the session screen.
**Design sources:** [`assets/2026-12-04-active-session/`](assets/2026-12-04-active-session/README.md)
(one measured HTML file per screen, plus the working prototype). Canvas, private to the owner:
<https://claude.ai/artifact/Mucq7sVKaY6Dc1ZRByMWjj>.
**Builds on:** PR #52 (`ActiveSessionController`), PR #48 (`WorkoutProgressStore`), and the
exercise-motion figures (`docs/specs/2026-12-04-exercise-motion.md`).

---

## 1. The idea

A workout is used in ninety-second windows. Between them the phone lies on the floor or a bench, two
metres from the eyes, and the hands are busy or chalked. So the session screen has two jobs only:

1. **Read from two metres.** The screen colour says which stage you are in; one number says the rest.
2. **Log a set in one tap.** Values arrive filled in. If you hit them, you press Done.

Everything that does not serve those two jobs leaves the screen and moves into a sheet.

## 2. What is wrong today

1. The screen is a scrolling list of every exercise. The current set is one 44 px toggle in one row of
   one card.
2. Rest is a small pill above the list. From the floor you cannot tell rest from lifting.
3. After a set, the RIR sheet opens and must be dismissed before anything else happens.
4. A new best covers the screen with an overlay that has to be closed.
5. There is no time to move to the next machine: the rest timer ends and the next exercise is simply
   "active".
6. The screen dims and locks during a set. The app holds no wake lock.

## 3. The loop

One set per screen. The session is a small state machine:

| Stage | Screen colour | Entered when | Leaves when |
|---|---|---|---|
| **Lift** | iron (the ground) | session start, rest or set-up ends | Done is pressed |
| **Rest** | blue level, draining | a set is logged and rest > 0 | timer ends, or "Start set N" |
| **Rest, new best** | yellow level, draining | the logged set is a PR | same as Rest |
| **Set up** | chalk-white level, draining | the next set is a **different exercise** | timer ends, or "I'm ready" |
| **Hold** | green level, rising | a timed set is started | Stop, tap anywhere, or target reached |
| **Finish** | iron | the last set is logged, or Finish in the plan | Save workout |

Rules:

- The level is the timer: full height at the start, empty at zero. Text is chalk on iron above the
  level and the on-flood colour below it, so it flips where the level crosses it.
- When a timer ends the screen moves on by itself, with the existing cue (`playGoSound`).
- Sets of the same exercise go Lift → Rest → Lift.
- Between different exercises the order is Lift → Rest → Set up → Lift. Set-up time is **added to**
  the rest, never taken from it. If the rest is zero, Set up follows the set directly.
- The same exercise twice in a row (two plan items with the same `exerciseId`) skips Set up.
- **Circuits.** Between stations of a round there is no blue rest: the white Set up stage runs for
  the circuit's `restBetweenExercisesSeconds`, or 15 s when that is zero. Between rounds the blue
  Rest runs for `restBetweenRoundsSeconds` and no Set up follows it. The 3-2-1 `CountdownOverlay` no
  longer runs between stations; it stays in front of a timed hold.

## 4. Screens

**Top bar (every stage).** Progress segments, one per plan item, filled by logged sets. Below them
the workout name and elapsed time on the left and the plan button on the right.

**Lift.** The motion figure (96 px), the exercise name, "Set 3 of 3 · target RIR 2". Then the two
values as numerals: weight and reps, each with a minus and a plus under it. One line of history
("Last time 80 kg × 8 · RIR 2"), one line of advice in the accent colour (the suggestion's message),
one chip per set, and a 116 px high **Done** button with the exact values under the word
("Log 82.5 kg × 8"). Bodyweight exercises show one numeral (reps). Timed exercises show the target
time and a **Start** button. Tapping the chip of a logged set edits it.

**Rest.** "Set 2 logged · 82.5 kg × 7", the countdown at 190 px, the RIR row, "Next · set 3 of 3 /
82.5 kg × 8", and three buttons: −15, +15, "Start set 3".

**Rest, new best.** The same screen in yellow with iron text: "New best · 82.5 kg × 8", "Beats
80 kg × 8 from 20 Nov". No overlay, nothing to dismiss. `playMilestoneChime` still plays. It applies
to all three tracking modes ("New best · 14 reps", "New best · 0:52").

**Rest before the next exercise.** The rest screen names what comes next: the next figure, its first
load, and "1:00 to set up after this rest". The button reads "Skip to set-up".

**Set up.** The next exercise's figure at 168 px, its name, the countdown at 170 px, "Load for set 1",
and the newest note for that exercise from `exercise_notes` (seat, pin, bench angle). Buttons: −15,
+15, "I'm ready".

**Hold.** The green level rises towards the target. "Holding 0:27", "Target 0:45 · best 0:52". The
whole screen is the Stop button.

**Circuit.** Lift with a strip that shows the chain (Now / Then / Then). The Done button says what
follows: "Log 11 reps · then 0:15 to reach Push-Ups".

**The plan (sheet).** The exercise list that is the screen today becomes a pull-up sheet: every
exercise with its sets and state, and all existing actions (reorder, skip an exercise or a set, swap,
add, notes, edit a logged set). Finish workout lives here.

**Finish.** Time, sets, volume as numerals; the change in volume against the last session of the same
workout; one line per exercise with the change since last time; new bests in yellow; **Save
workout**, and "Back to the workout". It replaces the review sheet and the workout-complete overlay.
The incomplete-workout confirmation stays.

**Notification.** The existing workout-status notification, with the countdown and "Next · set 3 of
3 · 82.5 kg × 8", and a title for the Set up stage. No action buttons (decision 5).

## 5. Behaviour

- **Prefill.** Weight and reps come from the suggestion, as today. Changing the weight of the current
  set carries to the later sets (`ActiveSessionController.updateSet` already does this).
- **Steppers.** Plus and minus move one step: 2.5 kg, 1 rep, 5 s. The app has no per-exercise
  increment, so 2.5 kg is used for every exercise. A vertical drag on a numeral does the same.
  Tapping a numeral opens the existing `numeric_keypad.dart` for any other value.
- **RIR.** Asked on the screen that follows the set (Rest, or Set up when there is no rest, or Finish
  for the last set) as one row: 0, 1, 2, 3, 4, 5+. It is optional and never blocks. Picking a value
  writes it to the set just logged and it can be changed while that screen is up. Shown under the
  same condition as today (not for timed sets). Half steps are not offered; stored values stay
  doubles, "5+" stores 5, and `rpe` is still dual-written.
- **New best.** Detection is unchanged (`personal_record_detection.dart` and the session's PR maps).
  Only the presentation changes.
- **Set-up time.** `wod_templates.setupSeconds`, default 60, edited next to the workout's rest time.
  Zero turns the stage off for that workout.
- **Screen stays on.** A wake lock is held while the session screen is in the foreground and released
  on pause, finish and dispose.
- **Cues.** Unchanged: `playDoneSound` on a logged set, `playTick` each second in the last ten,
  `playBeep` / `playGoSound` at zero. Set up uses the same last-ten-seconds ticks and the go sound.
- **Resume.** The stage and its end time are saved with the progress. A saved stage whose end time
  has passed, or a blob without one, resumes into Lift.
- **Always dark.** The session screen uses its own theme whatever the app's brightness, accent or
  background setting.

## 6. Tokens

### 6.1 Iron and chalk

Every colour comes from the gym floor: cast iron, chalk, and the colours of competition plates.

| Token | Value | Use |
|---|---|---|
| `background` | `#131210` | Lift, Finish. |
| `surface` | `#1F1D1A` | Steppers, chips, secondary buttons. |
| `surfaceHigh` | `#2C2925` | Figure tile, current chip, tracks. |
| `sheet` | `#1B1917` | The plan. |
| `text` / `cta` | `#F2EEE6` | Text, numerals, Done. `onCta` is `#131210`; the Done sub-label is `#4B463D`. |
| `textMuted` | `#A9A398` | Labels and metadata. |
| `accent` | `#7DA7F5` | Advice line, links. |
| `success` | `#57C987` | A logged set, an increase. |
| `danger` | `#D64538` | Stop, delete (25 kg plate). |
| `gold` | `#EFC12E` | New-best text on the iron ground. |

State floods (new tokens, each with its text, muted text and inset):

| State | Flood | Text | Muted | Inset |
|---|---|---|---|---|
| `rest` (20 kg plate) | `#2450B8` | `#F2EEE6` | `#D6DFF6` | white 16% |
| `best` (15 kg plate) | `#EFC12E` | `#131210` | `#57450A` | iron 12% |
| `setUp` (5 kg plate) | `#E9E4DA` | `#131210` | `#57524A` | iron 10% |
| `hold` (10 kg plate) | `#1F7A49` | `#F2EEE6` | `#E6F3EA` | white 16% |

On yellow and white the primary button inverts: iron fill, chalk label. On blue and green it stays
chalk with an iron label. `test/theme_contrast_test.dart` gains every text-on-flood pair at 4.5:1.

The same ground (`background`, `surface`, `surfaceHigh`, `sheet`, warm text) is also offered to the
rest of the app as a background style, "Iron", in Hub → Appearance. The app default does not change.

### 6.2 Type

Text stays Inter. Numerals use **Barlow Condensed Bold** (SIL OFL, bundled like Inter), tabular
figures. New styles in `AppTypography`: `sessionTimer` 190, `sessionSetUp` 170, `sessionValue` 116,
`sessionStat` 56, `sessionNext` 44, line height 0.9 (1.0 for the two smallest).

## 7. What changes in the code

- **Controller.** `ActiveSessionController` gains a `SessionStage` (lift, rest, setUp, hold, finish)
  and the rules of §3. `DoneSetOutcome` gains `setupSeconds` (0 when no Set up follows). The rules are
  unit-tested without a widget.
- **Screen.** `build()` shows the top bar and one stage view instead of the reorderable list.
  Timers, audio, notifications and sheets stay in the screen, as `ARCHITECTURE.md` says. The screen
  wraps itself in the session theme.
- **The flood.** `StateFlood` (kit) takes a flood colour set and a level from 0 to 1 and builds its
  child twice: once on the ground, once on the flood colour clipped to the level. Each copy gets a
  `SessionInk` (text, muted, inset, primary button colours, `onFlood`) through an inherited widget,
  and the stage views take every colour from it. That is what flips the text at the level. The
  level is driven by an animation so only the clip repaints between seconds.
- **Widgets.** New and presentational, in `screens/log/widgets/`: `SessionTopBar`, `LiftView`,
  `CircuitStrip`, `RestView`, `RirRow`, `SetUpView`, `HoldView`, `PlanSheet`, `FinishView`. In the kit
  and the debug gallery: `StateFlood` with `SessionInk`, and `NumeralStepper`.
- **Retired from this screen:** `rest_pill.dart`, `check_circle_button.dart`, `rir_sheet.dart`, the
  PR overlay call and the review sheet. `exercise_card.dart`, `circuit_card.dart`, `set_row.dart` and
  `history_chip_row.dart` are replaced by the plan sheet's rows. A file is deleted once nothing
  imports it.
- **Progress.** `WorkoutProgress` adds optional `stage` and `stageEndsAtMs`. Additive, per its own
  versioning rule.
- **Schema.** `wod_templates.setupSeconds INTEGER NOT NULL DEFAULT 60`, guarded and additive, with a
  migration test. It takes the next free schema version after PR #50 and the exercise-motion branch,
  which both claim v29 today.
- **Dependencies.** `wakelock_plus`, behind a small service so tests can replace it. One font file.
- **Tests.** The widget tests that drive the card list (`active_session_finish_flow_test.dart`) are
  rewritten against the stage views. What a finished session stores does not change.

## 8. What does not change

What a finished session stores, PR detection, suggestions, the progress key
`workout_progress_<wodTemplateId>`, resume and discard, reorder clamping, skip, swap, add, notes,
sound files, notification ids `2001`/`2002`.

## 9. Decisions

Approved by the owner on 2026-12-04.

1. **Palette.** The session always uses Iron and chalk. The same ground is offered as a background
   style, "Iron", for the rest of the app. The app default is unchanged.
2. **Light theme.** The session is always dark.
3. **RIR half steps.** Dropped from the row. Old sets with a half step still display as logged.
4. **Set-up time.** 60 s per workout, 15 s between circuit stations, 0 allowed.
5. **Notification actions.** Not in this work. The notification shows state only.

## 10. How it is verified

- Each ticket: `flutter analyze` clean and `flutter test` green.
- The two-metre test: with the phone on the floor, the stage and the main number are readable
  standing up. A person checks this, in a gym.
- The one-tap test: a workout where every suggestion is hit is logged with one tap per set and none
  between sets.
