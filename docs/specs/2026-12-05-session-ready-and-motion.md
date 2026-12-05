# Session: the Ready stage and motion

**Date:** 2026-12-05
**Status:** direction approved by the owner on 2026-12-05. Nothing implemented.
**Plan:** [`docs/plans/2026-12-05-session-ready-and-motion.md`](../plans/2026-12-05-session-ready-and-motion.md)
**Extends:** [`2026-12-04-active-session-phone-stays-down.md`](2026-12-04-active-session-phone-stays-down.md)
(the session spec). Its stages, tokens and rules all hold; this adds one stage in front of them and
the way the stages move.
**Scope:** `lib/screens/log/`, a route for entering and leaving the session, motion tokens in
`lib/theme/app_theme.dart`, two kit pieces, the four places that open a session.
**Design sources:** [`assets/2026-12-05-session-ready/`](assets/2026-12-05-session-ready/README.md).

---

## 1. The problem

Tapping Start on Today pushes a 200 ms fade, shows a spinner, and puts the first set on screen. The
workout has begun before the lifter has decided to begin. There is no threshold and no overview, the
session clock runs from the moment the screen opens (`_openedAt`), and the stages cut from one to
the next with no sense that the flood is a physical thing.

## 2. Two additions

1. **Ready**, a stage before the first Lift: what today is for, the whole workout at a glance, and
   one Start button. Pressing it is the moment the workout begins.
2. **Motion**, one small vocabulary used everywhere in the session: things move the way the level
   moves, vertically and with weight.

## 3. Ready

A sixth stage, `SessionStage.ready`, on the iron ground. It is the screen's first stage; it has no
top bar and no flood.

**Layout, top to bottom** (`ready.html`):

- A close button (leaves without starting; nothing is saved, nothing to confirm) and "Edit plan".
- A context line: program phase and week ("Hypertrophy · week 3 of 8"); for a flash workout,
  "Flash workout".
- The workout name, 34 px.
- Three numerals (`sessionStat`): exercises, sets, and minutes ("Minutes, about").
- ~~The focus line~~: removed by the owner on 2026-12-05 after the first phone round; the per-row
  markers say the same thing per exercise. `readyFocusLine` stays in the controller, unused.
- One row per exercise in plan order: figure thumbnail (44 px), name, "3 × 8–12 · 82.5 kg" (sets,
  rep range or hold time, first load), and on the right what the suggestion asks for today. The
  list scrolls under a fixed button when the workout is long. A circuit is one row group with its
  name and rounds, as in the plan sheet.
- **Start**, the same 116 px button in the same place as Done, with the first set under the word:
  "First: Overhead Press · 50 kg × 8".

**The focus line** is built from the suggestions the screen already has (`SuggestionType`):

| Condition, first match wins | Line |
|---|---|
| every exercise is `noHistory` | First run. Find your working weights. |
| n ≥ 1 exercises are `increase` | Add weight on n of m lifts today |
| n ≥ 1 exercises are `increaseReps` | Add reps on n of m lifts today |
| any exercise is `decrease` | Lighter today. Own every rep. |
| otherwise | Match last time, cleaner. |

`m` counts every exercise in the workout. The per-row marker is the same idea per exercise: the
change against the last session's first set ("+2.5 kg", "+1 rep", "+5 s") in the accent colour for
an increase, "Same" in muted text for `maintain`, "New" for `noHistory`, and the negative change in
muted text for `decrease`.

**Minutes** is an estimate, because sessions do not store a duration: for every set, 45 s of work
(a timed set: its target) plus the rest that follows it, plus the set-up time at every exercise
change; rounded to the nearest 5, never below 5. A pure function in the controller.

**The clock** starts when Start is pressed. The start time is saved with the progress
(`WorkoutProgress.startedAtMs`, additive), so the elapsed time survives a resume instead of
starting again. A blob without it counts from the resume, as today.

**Before Start** nothing is logged, no workout notification is shown, no coaching note pops up, and
no progress is saved. The wake lock is held, since the phone may already be on the floor.

**Edit plan** opens the existing plan sheet with all its actions. Changes show on Ready when the
sheet closes.

**Resuming** (`ready-resume.html`). A saved workout opens on Ready in its resume form, which
replaces `ResumePromptOverlay`:

- Context line "Paused 25 min ago". Numerals: sets done, sets left, time so far (blank when the blob
  has no start time).
- Rows show their state: finished exercises muted with a check and what was logged, the next one
  marked "Next". No focus line.
- **Resume**, with the set it returns to under the word ("Incline DB Bench Press · set 1 of 3").
- "Start over" (confirm, then a fresh Ready) and "Discard workout" (destructive confirm, then leave),
  which call the existing restart and discard code.

Opening with `autoResume: true` (the Resume button on a Today or flash card) skips Ready and goes
straight to the saved stage, as today: that button already was the decision.

## 4. Motion principles

1. **Everything moves like the level:** vertically, fast at the start, heavy at the end. No bounce,
   no overshoot, no confetti, no rotation.
2. **Nothing delays a tap.** Start, Done and every button work from the first frame; an animation
   in flight is completed or cut, never waited for.
3. **Timers stay honest.** A rise before a countdown is taken out of the drain, not added to the
   rest.
4. **Short.** Nothing is longer than 450 ms except the Finish count-up. Nothing loops except timers
   and the figure of the exercise you are on.
5. **Reduce motion.** When the system asks for it (`MediaQuery.disableAnimationsOf`), every item
   in §5 becomes a cut and figures hold still. No information is carried by motion alone.

**Tokens** (`AppMotion`, in `app_theme.dart`):

| Token | Value | Use |
|---|---|---|
| `quick` | 120 ms | digit roll, stage view fade, chip check |
| `rise` | 260 ms | a flood rising |
| `settle` | 360 ms | the reveal after Start, the new-best swell |
| `enter` | 420 ms | entering the session |
| `exit` | 320 ms | leaving it |
| `count` | 700 ms | Finish count-up |
| `stagger` | 60 ms | between Ready rows |
| `weight` | `Cubic(0.2, 0, 0, 1)` | everything that arrives |
| `drain` | `Curves.easeInCubic` | everything that leaves |

Timers keep `Curves.linear`.

## 5. Motion, moment by moment

| Moment | What moves |
|---|---|
| **Enter** | The iron ground grows from the rectangle of the button that was pressed to the full screen (`enter`, `weight`), its corners going from the button's radius to square. Ready's content fades in over the last 60%. Without a rectangle, the ground rises from the bottom edge. |
| **Ready arrives** | Title and numerals are there at once. Rows fade and rise 12 px, `stagger` apart, at most eight staggered. As each row lands its figure starts moving and keeps moving (owner, 2026-12-05: every exercise, not only the first); a done row on the resume form holds still. |
| **Start** | Heavy haptic and `playGoSound` on press; the clock starts. Chalk (the `setUp` flood) rises from the bottom over Ready (`rise`, `weight`), the view becomes the first Lift at full, and the chalk drains away (`settle`, `drain`). Resume does the same and lands on the saved stage. |
| **Done → Rest or Set up** | The view changes at once (fade, `quick`) and the stage's flood rises from empty to full (`rise`, `weight`), then drains linearly for the rest of the time. |
| **Hold → Rest** | The flood rises from wherever the hold left it. |
| **Rest or Set up → Lift** | The level reaches empty on its own; the view fades (`quick`). |
| **A value changes** | Only the digits that change roll, up for an increase and down for a decrease (`quick`). The countdowns do not roll. |
| **A set is logged** | Its top-bar segment fills (`rise`). |
| **New best** | When the yellow flood is full, the headline swells once to 1.06 and back (`settle`). The chime and haptic are unchanged. |
| **Finish** | Time, sets and volume count up from zero once (`count`, `weight`); the lines under them fade in after, `stagger` apart. |
| **Leave** | The session clips away downward, its top edge falling like a draining level (`exit`, `drain`), showing the screen behind. |

## 6. What changes in the code

- **Controller.** `SessionStage.ready`; the session begins in it and `start()` leaves it. Pure
  functions for the focus line, the per-exercise change and the estimate. `WorkoutProgress`
  gains optional `startedAtMs`.
- **Kit and theme.** `AppMotion`. `RollingNumeral` (a numeral whose changed digits roll), used by
  `NumeralStepper`. `CountUp`. A play-once option on `MotionFigure` and `ExerciseMedia`. A
  "Session motion" page in the debug gallery that plays every item of §5 on demand.
- **Ready view.** `ReadyView`, presentational, in `screens/log/widgets/`. The plan sheet's row
  becomes a public `PlanRow` so both use the same one.
- **Route.** `sessionRoute(page, origin: rect)` in `lib/widgets/session_route.dart` replaces
  `glassRoute` at the four places that open `ActiveSessionScreen`.
- **Screen.** Shows Ready first; `_openedAt` becomes a start time set by Start;
  `ResumePromptOverlay` goes; the flood rise and the view fade are added to the stage changes.
- **Views.** `FinishView` counts up; `SessionTopBar` animates its segments; `RestView` swells on a
  new best.

## 7. What does not change

What a finished session stores, the stage rules of the session spec §3, the timers' lengths, the
sounds, the plan sheet's actions, the progress key and its backward compatibility, `autoResume`.

## 8. How it is verified

- Each ticket: `flutter analyze` clean and `flutter test` green. Widget tests pump with reduced
  motion on and off.
- Ready: a widget test opens a session, sees Ready, checks nothing was saved or notified, presses
  Start and lands on the first Lift with the clock at zero.
- Motion: the debug gallery page, then a round on a real phone with the owner (plan ticket R8),
  where durations are tuned by changing tokens only.
