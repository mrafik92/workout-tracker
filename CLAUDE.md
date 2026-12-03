# CLAUDE.md — Workout Tracker (Flutter)

Offline-first Flutter app for structured, progressive-overload training: programs → phases → WODs,
live set logging with rest timers, PRs, muscle-volume reports, bodyweight goals, daily tasks/supplements,
flash workouts and challenges. Android is the shipping target (CI builds a release APK); iOS also builds.

Package name: `workout_tracker`. Read [`PROJECT.md`](PROJECT.md) for the product tour. Its schema tables
predate schema v20 and are partly stale. **The code is the source of truth.**

## Toolchain & commands

- Flutter **3.41.5 stable** (pinned in `.github/workflows/build-apk.yml`), Dart 3.11.3. Use exactly this
  version so the regenerated `*.g.dart` files match.
- Run these in this order after any change to a table, DAO, or `@DriftDatabase`:

```sh
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # regenerates *.g.dart
flutter analyze                                            # flutter_lints, no NEW issues (see baseline)
flutter test                                               # all tests
flutter test test/migration_v28_sync_uuids_test.dart       # single file
flutter test --plain-name 'substring of test name'         # single test
flutter run                                                 # device/emulator
```

- Baseline (2026-12-03): all 142 tests pass. `flutter analyze` reports 3 known issues: the drift
  `TableMigration` experimental warning in the v22 migration, plus two style infos in
  `active_session_screen.dart` and `profile_screen.dart`.
- Generated `*.g.dart` files **are committed**. Regenerate and commit them with any schema/DAO change.
  Never hand-edit them.
- CI (`build-apk.yml`) runs only on push to `main`: pub get → build_runner → signed `flutter build apk --release`
  → GitHub release `build-N`. CI does **not** run analyze or tests, so run them locally before pushing.

## Architecture

```
lib/
  main.dart            runAppStartup(): audio ctx → notifications → DB open/migrate (only fatal step)
                       → first-launch catalog seed + dedup (SharedPreferences flags) → reminder resync
  database/
    app_database.dart  @DriftDatabase, schemaVersion, ALL migrations (onUpgrade)
    tables/            one file per table; every table mixes in SyncColumnsMixin
    daos/              all SQL lives here (ExercisesDao, ProgramsDao, SessionsDao, SetsDao, …)
  data/global_exercise_catalog.dart   181-exercise canonical catalog (canonicalKey, muscles, variations)
  models/              plain Dart models / enums (ExerciseTrackingMode, WodItem, NextWodResult, …)
  providers/           Riverpod (hand-written, NOT riverpod_generator): StreamProvider/FutureProvider/.family
  services/            NotificationService (static), personal_record_detection
  screens/<feature>/   screens + screens/<feature>/widgets/
  widgets/             shared UI (LiquidGlassContainer, GlassBackground, GlassRoute, CelebrationOverlay, …)
  theme/app_theme.dart AppPalette / AppThemeData (light + dark); ThemeNotifier in providers/theme_provider.dart
  utils/constants.dart muscle taxonomy (kMusclesByRegion), volume landmarks, prefs-key prefixes; re-exports catalog + sync_ids
```

- **Shell**: `ShellScreen` uses a floating pill bottom bar with three tabs: **Today** (`HomeScreen`),
  **Progress** (`PersonalRecordsScreen`, the Progress & Goals hub), and **Hub** (`SettingsScreen`).
- **DB access**: `ref.read(databaseProvider)` returns a single `AppDatabase`, then `db.<x>Dao.method()`.
  Widgets/screens must not write raw SQL. Put queries in a DAO.
- **State**: Riverpod for data and DI. `setState` for local UI state. Reactive lists should come from DAO
  `watch…()` streams exposed as `StreamProvider`s.
- **Active session** (`lib/screens/log/`) is the most complex area: a 2.8k-line
  `active_session_screen.dart` state class owns all logic, and the widgets are logic-free. **Read
  [`lib/screens/log/ARCHITECTURE.md`](lib/screens/log/ARCHITECTURE.md) before touching it.** That file covers
  index-based completion, reorder clamping, and the resume rules.

## Domain rules that bite

- **Tracking mode**: `exercises.trackingMode` (`weighted_reps` | `bodyweight_reps` | `timed`, schema v24)
  replaces the legacy `isTimed` bool. Always use the `ExerciseTrackingModeX` extension (`e.mode`,
  `e.isTimedMode`, …), never `isTimed` directly.
- Timed exercises: `repRangeMin/Max` store **seconds**. Sets store `durationSeconds`, with `reps = 0` and
  `weightKg = 0`.
- **Effort is RIR** (0–5, lower = harder), not RPE (schema v18). `rpe` is still dual-written (`RPE = 10 − RIR`,
  see `utils/rir_conversion.dart`) for compatibility.
- Weights are stored in **kg**.
- **Exercise deletion is non-destructive**: use `ExercisesDao.deleteOrArchiveExercise`. It archives if the
  exercise has history. Global-catalog rows (`canonicalKey != null`) are never hard-deleted; they get
  `deprecated = true`. Use `mergeExerciseInto` for merging duplicates (atomic).
- **Sync columns** (schema v28, preparation for Supabase): every table has `syncId` (UUID v4 for user rows,
  **deterministic UUID v5** for global catalog/muscles/variations; see `utils/sync_ids.dart`), `userId`,
  `updatedAt` (UTC), and `deletedAt`. New tables must use `SyncColumnsMixin` and be added to
  `AppDatabase._kSyncedTables`. Bump `updatedAt` on updates.
- **In-progress workouts** live in SharedPreferences under `workout_progress_<wodTemplateId>` (JSON). Home
  cards, the flash screen, week view, and the session screen all read or clear this key. Keep the format
  backward-compatible.
- **Flash workouts** are `wod_templates` rows with `phaseId == null` (schema v22).
- **Notifications** (`NotificationService`): reminders are rescheduled from DB on every startup. Notification
  IDs are partitioned: flash reminders use base `10000` + weekday stride, the weigh-in reminder uses `3001`,
  and the workout/rest notifications use `2001`/`2002`. Avoid collisions when adding new reminders.
- **Startup must never hang.** Every non-DB step in `runAppStartup` is wrapped in try/catch with a timeout
  (fix for the "infinite spinner" bug, covered by `app_startup_resilience_test.dart` /
  `startup_migration_regression_test.dart`). Keep any new startup work inside that pattern.

## Schema changes (checklist)

1. Edit or add the table in `database/tables/` (with `SyncColumnsMixin` for new tables, and register it in
   `@DriftDatabase` and `_kSyncedTables`).
2. Bump `schemaVersion` in `app_database.dart` and add an `if (from < N)` block at the end of `onUpgrade`.
3. Migrations must be **additive and lossless**: never drop user data. Guard `addColumn`/`createTable`
   on existence (`PRAGMA table_info(...)` / `sqlite_master`), because devices reached older versions via
   different paths. Copy the pattern from the v12 and v21–v27 blocks.
4. Run `build_runner`, then add `test/migration_vN_<topic>_test.dart`: seed the **pre-migration** schema
   with raw SQL via `package:sqlite3`, open with `AppDatabase.forTesting(NativeDatabase.opened(...))`, then
   assert the new columns/defaults, that no rows were lost, and idempotency. Use
   `migration_v21_archived_exercises_test.dart` as the template.

## Testing conventions

- In-memory DB: `AppDatabase.forTesting(NativeDatabase.memory())` with `addTearDown(db.close)`.
- Widget tests: wrap in `ProviderScope(overrides: [databaseProvider.overrideWithValue(db)])`, call
  `SharedPreferences.setMockInitialValues({})` in `setUp`, and stub notifications with a fake
  `FlutterLocalNotificationsPlatform` (see `active_session_finish_flow_test.dart`).
- Bug fixes should come with a regression test that reproduces the bug.

## UI conventions

- **The design system is [`docs/specs/2026-12-03-ui-rework-design.md`](docs/specs/2026-12-03-ui-rework-design.md).
  Read it before any UI work.** It replaces the older "Liquid Glass" language: flat charcoal background,
  flat borderless cards, insets as the only fill inside a card, plain-text metadata instead of pills,
  one white primary button per screen, blue for data, green/red/gold only for meaning. The
  `LiquidGlassContainer` / `GlassCard` / `GlassBackground` widgets are legacy and are being replaced by
  the kit in `lib/widgets/ui/`; `GlassRoute` transitions stay.
- Take colors from `context.colors` (the `AppColors` tokens in `theme/app_theme.dart`) or
  `Theme.of(context).colorScheme`. `theme/app_theme.dart` is the single theme file: colour, type, spacing
  and radius tokens all live there. Never hard-code hex, `Colors.white54` or an ad-hoc alpha text colour
  in a screen; add a token instead. Both themes must work.
- New screen widgets go in `screens/<feature>/widgets/` as public classes. Keep them presentational, with
  data in and callbacks out.

## Process & repo conventions

- **Remotes**: work happens only on the fork, `origin` = `mrafik92/workout-tracker`. `upstream`
  (`tarek-kandil/workout-tracker`) is fetch-only, with its push URL deliberately disabled. **Never push,
  open PRs, or file issues against upstream.** PRs go from feature branches into the fork's `main`
  (`gh repo set-default` is set to the fork).
- Commit messages: short imperative summary, usually `feat:` / `fix:` / `feat(scope):` prefixes.
- Design history: `docs/specs/` + `docs/plans/` (dated design docs and implementation plans) and
  `specs/NNN-*` (spec-kit feature specs). Check for an existing spec before redesigning a feature, and add
  a dated spec/plan for non-trivial features.
- `.squad/`, `.specify/`, `.github/agents|skills`, and `.github/copilot-instructions.md` belong to the
  GitHub Copilot "Squad" and spec-kit workflows. They do not constrain Claude sessions, but
  `.squad/decisions.md` records real product decisions (RIR over RPE, weight-goal defaults, circuit
  behavior), so read it when working in those areas.
- `.superpowers/` is gitignored scratch space from the removed superpowers plugin. Never commit it.
