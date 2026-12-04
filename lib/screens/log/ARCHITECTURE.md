# Active Session (Log) — Feature Architecture

This folder implements the **live workout logging screen** (`ActiveSessionScreen`) —
the screen the user drives while performing a workout: logging sets, resting,
reordering exercises, swapping/adding exercises, and finishing the session.

It was refactored from a single 3,000-line file into a feature-first structure so
the UI (widgets) is cleanly separated from the screen's logic. The session's rules
live in a plain-Dart controller (#44) that is unit-tested without a widget tree.

## Layout

```
lib/screens/log/
  active_session_controller.dart # ActiveSessionController: session items, set values, cursors
                                  #   and every rule that moves them (no Flutter, no Riverpod)
  active_session_screen.dart     # ConsumerStatefulWidget: timers, audio, notifications, sheets,
                                  #   DB loads/saves, build() composition
  session_formatters.dart        # fmtW / fmtSec / fmtRpe — pure display formatters
  models/
    session_models.dart          # SetData, SessionItem, CardState (in-memory session state)
  audio/
    session_sounds.dart          # WAV tone generators for beeps/ticks/done cues
    session_sound_player.dart    # SessionSoundPlayer service (players + haptics + play* cues)
  widgets/                        # Presentational widgets (no business logic)
    session_common.dart          # Shared leaves: ActionTile, TimedSetInput,
                                  #   SuggestionLine (+ suggestionText)
    history_chip_row.dart        # Tappable "Last: … · PR …" line + expandable last-session table
    set_row.dart                 # SetRowItem (per-set row: number, ValueFields, done toggle)
                                  #   + SetRow (editable fields of the current set)
    check_circle_button.dart     # 44 DoneToggle that marks the current set done
    rir_sheet.dart               # Optional RIR (reps in reserve) picker sheet (showRirSheet)
    numeric_keypad.dart          # In-app keypad sheet for weight / reps / duration
    exercise_notes_sheet.dart    # Saved notes for an exercise
    exercise_swap_sheet.dart     # Saved variations + "Other exercise…"
    exercise_card.dart           # ExerciseCard — a single standalone exercise
    circuit_card.dart            # CircuitCard + CircuitExerciseSection + RoundRowItem
    config_stepper.dart          # ConfigStepper used when adding an exercise
    exercise_library_sheet.dart  # ExerciseLibrarySheet — searchable exercise picker
    rest_pill.dart               # Rest timer card (RingTimer + Skip) above the list
    resume_prompt_overlay.dart   # ResumePromptOverlay: resume / restart / discard panel
    countdown_overlay.dart       # CountdownOverlay for circuit autopilot ("3…2…1")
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
  `WorkoutProgress` format, #45), `completionSummary` for Review & finish, and
  `completedSetRows` for the stored session.

### `active_session_screen.dart` — effects and composition
`_ActiveSessionScreenState` owns one controller (`_s`) and calls it inside
`setState`. It keeps everything with side effects or UI. Its methods are grouped
by `// ──` banner comments:

- **State fields**: history/PR maps (`_lastSets`, `_prData`, `_historyExpanded`, …),
  rest/exercise timers, audio, circuit autopilot, and resume-prompt state.
- **Lifecycle / Load**: init, app-lifecycle handling, loading history and PRs,
  building the initial set values, and resume restore (`_s.applyProgress`).
- **Done set / PR / RIR**: `_onDoneSet` calls `_s.advanceAfterDoneSet`, then
  detects PRs, opens the RIR sheet, and starts rest or the countdown.
- **Rest / Exercise timers + Audio + Notification**: countdowns and sound cues.
- **Save / restore / Finish**: autosave through `WorkoutProgressStore`, resume,
  and saving the finished session in one transaction (#38).
- **Mutations**: thin wrappers that call the controller, then save progress; swap
  and add, which load history from the DB, stay here.
- **Action sheets**: bottom sheets that call into the mutations.
- **build()**: pure composition — wires the widgets in `widgets/` to state + callbacks.

Widgets never touch the state class directly; they communicate **only via
constructor parameters and callbacks** (e.g. `onDoneSet`, `onReorder`,
`onSetDataChanged`). This is what makes them independently testable and movable.

### `models/session_models.dart`
- `SetData` — the editable value for one set (weight, reps, duration, optional rpe).
- `SessionItem` — wraps a `WodItem` with per-session metadata (`id`, `skipped`,
  `isAdHoc`, `skippedSets`). `id` is a stable unique key used for
  `ReorderableListView` and is preserved across swaps.
- `CardState` — `active | completed | upcoming`, derived by `ActiveSessionController.cardStateFor(i)`.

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
- **Reorder is drag-and-drop only** (there is no Move Up/Down). Completed/skipped
  cards render **without a drag handle** (`dragIndex: null`), so a done exercise
  cannot be dragged. `ActiveSessionController.reorder` keeps `currentItemIdx` fixed
  and clamps drops so the completed region (indices `< currentItemIdx`) never
  changes — this prevents an exercise from being falsely marked done during a
  reorder.
- **Reorder is in-memory**: the reordered order is not restored after an app-kill
  resume (resume reapplies skip state by position). Changing this requires
  persisting item identity/order in `toProgress` / `applyProgress`.

## Conventions for extending this feature

- Add new presentational pieces as their own file under `widgets/`, with a **public**
  class (matches `screens/home/widgets/`). Keep single-use sub-widgets private in the
  same file.
- Widgets stay logic-free: pass data in, emit events via callbacks.
- New session rules go into `ActiveSessionController`, with a unit test. Side
  effects (timers, sound, notifications, sheets, DB) go into
  `_ActiveSessionScreenState`, which exposes them to widgets through callbacks in
  `build()`.
- Reuse `session_formatters.dart` for number/time formatting; don't re-implement.
