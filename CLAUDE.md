# CLAUDE.md — Workout Tracker (Flutter)

Offline-first Flutter app for structured, progressive-overload training: programs → phases → WODs,
live set logging with rest timers, PRs, muscle-volume reports, bodyweight goals, daily tasks/supplements,
flash workouts and challenges. Android is the shipping target (CI builds a release APK); iOS also builds.

Package name: `workout_tracker`. Read [`PROJECT.md`](PROJECT.md) for the product tour. Its schema tables
predate schema v20 and are partly stale. **The code is the source of truth.**

## Toolchain & commands

- Flutter **3.41.5 stable** (pinned in `.github/actions/setup-flutter/action.yml`), Dart 3.11.3. Use exactly
  this version so the regenerated `*.g.dart` files match. Android builds need **JDK 17 or 21** (CI uses 17).
  Gradle 8.14 can't run on JDK 27+, so set `JAVA_HOME` explicitly if the default JDK is newer.
- Run these in this order after any change to a table, DAO, or `@DriftDatabase`:

```sh
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # regenerates *.g.dart
flutter analyze                                            # must report "No issues found!" (CI-enforced)
flutter test                                               # all tests
flutter test test/migration_v28_sync_uuids_test.dart       # single file
flutter test --plain-name 'substring of test name'         # single test
flutter run                                                 # device/emulator
```

- Generated `*.g.dart` files **are committed**. Regenerate and commit them with any schema/DAO change.
  Never hand-edit them.
- **CI** (`.github/workflows/`):
  - `ci.yml` runs on every PR and as a reusable gate. It fails if the committed `*.g.dart` files are stale,
    if `flutter analyze` reports anything (infos included), or if any test fails.
  - `build-apk.yml` runs on push to `main`: it runs `ci.yml`, then builds a release APK with
    `versionCode = run_number` and publishes a GitHub release tagged `apk-<version>-<run>`. Never reuse
    the `build-N` tags; they were inherited from upstream.
  - Signing uses the fork's `ANDROID_KEYSTORE_BASE64` / `ANDROID_KEYSTORE_PASSWORD` / `ANDROID_KEY_ALIAS` /
    `ANDROID_KEY_PASSWORD` secrets. If they're missing, the build falls back to the debug key and is
    published as a "debug-signed" prerelease. Locally, a gitignored `android/key.properties` enables
    release signing.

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
  widgets/ui/          the component kit (import ui.dart): AppCard, buttons, fields, selection, ListRow,
                       ScreenHeader, AppTabBar, AppSheet, dialogs, EmptyState, charts
  widgets/             other shared UI (GlassRoute and sessionRoute transitions, CelebrationOverlay, body map,
                       reminder picker)
  theme/app_theme.dart the single theme file: AppColors (dark + light), AppTypography, AppSpace, AppRadius,
                       AppMotion, AppThemeData; ThemeNotifier (brightness only) in providers/theme_provider.dart
  utils/constants.dart muscle taxonomy (kMusclesByRegion), volume landmarks, prefs-key prefixes; re-exports catalog + sync_ids
```

- **Shell**: `ShellScreen` uses a floating pill bottom bar with three tabs: **Today** (`HomeScreen`),
  **Progress** (`PersonalRecordsScreen`, the Progress & Goals hub), and **Hub** (`SettingsScreen`).
- **DB access**: `ref.read(databaseProvider)` returns a single `AppDatabase`, then `db.<x>Dao.method()`.
  Widgets/screens must not write raw SQL. Put queries in a DAO.
- **State**: Riverpod for data and DI. `setState` for local UI state. Reactive lists should come from DAO
  `watch…()` streams exposed as `StreamProvider`s. A derived `FutureProvider` that reads the DB calls
  `ref.refreshOn(const [DataScope.sessions, …])` (`providers/data_changes_provider.dart`) for the tables
  it reads, so it refreshes after any write. Screens don't `ref.invalidate` DB-backed providers after
  writing; only providers backed by SharedPreferences still need that.
- **Active session** (`lib/screens/log/`) is the most complex area. It shows one stage at a time (Ready,
  Lift, Rest, Hold, Set up, Finish) on the always-dark session theme, inside a `StateFlood`, with the whole
  workout in a pull-up plan sheet. `ActiveSessionController` (~830 lines) holds the session's rules
  (cursors, stage, completion, advance, skip/reorder/remove, save/resume, finish rows) as plain,
  unit-tested Dart; the ~3.2k-line `active_session_screen.dart` state class keeps timers, audio, the
  workout-status notification, sheets and DB work; the stage views in `screens/log/widgets/` are
  logic-free. **Read [`lib/screens/log/ARCHITECTURE.md`](lib/screens/log/ARCHITECTURE.md) before touching
  it.** That file covers the stages and the flood, Ready, the motion rules, index-based completion,
  reorder clamping, and the resume rules.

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
  `AppDatabase._kSyncedTables`. Since schema v29, SQLite triggers on every table in that list keep sync
  state for every write path: an UPDATE that leaves `updated_at` unchanged sets it to now
  (`trg_sync_touch_<t>`), and every DELETE records `(table_name, sync_id, deleted_at)` in
  `_sync_tombstones` (`trg_sync_del_<t>`). `beforeOpen` re-creates missing triggers, so a migration that
  rebuilds a table doesn't lose them. Hard deletes are fine; don't hand-roll `updatedAt` bumps or tombstones.
- **In-progress workouts** live in SharedPreferences under `workout_progress_<wodTemplateId>` as
  `WorkoutProgress` JSON (`models/workout_progress.dart`). Only `WorkoutProgressStore`
  (`services/workout_progress_store.dart`) touches the key; use its `has` / `load` / `save` / `clear`. Keep
  the format backward-compatible: add fields, bump `WorkoutProgress.currentVersion` when the meaning
  changes, and keep decoding older versions.
- **Flash workouts** are `wod_templates` rows with `phaseId == null` (schema v22).
- **Notifications** (`NotificationService`): reminders are rescheduled from DB on every startup. Notification
  IDs are partitioned: each recurring reminder owns a block of 8 IDs (`base + 0` daily, `base + 1..7` per
  weekday) in its kind's range: supplements `1,000,000 + taskId * 8`, flash workouts
  `100,000,000 + wodId * 8`. The fixed IDs are `2001` (workout), `2002` (rest), `3001` (weigh-in), `3002`
  (fast goal reached) and `3003` (fast starts). A new reminder kind gets its own range;
  `notification_service_test.dart` checks that nothing collides. The two fasting IDs aren't scheduled from
  screens: `fastingNotificationsProvider` watches the flag, schedule and open fast and re-syncs on any change.
- **Feature flags** (`services/feature_flags.dart`): `AppFeature` values, stored in SharedPreferences as
  `feature_flag_<name>`, off by default, switched in Hub → Labs (release builds too). Check one only through
  `ref.watch(featureEnabledProvider(AppFeature.x))`. With a flag off, the app must behave exactly as it did
  without the feature, including calculations; each flagged ticket has a test for that. Data and migrations
  are not gated.
- **Fasting** (schema v32, behind `AppFeature.fasting`, spec `docs/specs/2026-12-05-fasting.md`): timed fasts
  live in `fasts` (one open fast at most, enforced in `FastingDao.startFast`), logged fast days in
  `fasting_days` (one live row per local day), and the schedule in `user_profiles.fasting*` columns. All rules
  are in the pure `utils/fasting_calculations.dart` over plain models (`models/fasting.dart`; rows map through
  `daos/fasting_mappers.dart`). Don't re-derive them in screens. It feeds the weight-goal coach via an optional
  `FastingContext` (null = identical to no fasting): fasted weigh-ins (a fast of 20 h or more, or a fast day)
  drop out of the trend, fast days move calories inside a weekly budget (`rebank`) or add deficit (`extra`,
  lose plans only), and sessions store `fastedMinutes` at their start. Live state reads the time through
  `watchFastingNow`, not the minute clock's value.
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
  Read it before any UI work.** Flat background with nothing painted on it, flat borderless cards,
  insets as the only fill inside a card, plain-text metadata instead of pills, one primary button per
  screen (white in dark, near-black in light), one blue accent for data and links, green/red/gold only
  for meaning, Inter, no emoji, no glows or gradients (except the hero card's corner glow and the tab
  bar's shadow and fade). Sentence case everywhere.
- Build every screen and sheet from the kit in `lib/widgets/ui/` (import `widgets/ui/ui.dart`): `AppCard`,
  `CardHeader`, `ListRow`, `PrimaryButton` / `SecondaryButton` / `TextAction` / `IconAction`, `ValueField`,
  `LabeledField`, `Segmented`, `Choice`, `ScreenHeader`, `AppSheet` + `showAppSheet`, `showAppConfirm`,
  `EmptyState`, … If a component is missing, add it to the kit and to the debug gallery
  (`lib/screens/debug/ui_gallery_screen.dart`, Hub → Developer in debug builds) instead of a one-off.
  The old glass widgets are gone; only the `GlassRoute` transition remains.
- Take colours from `context.colors` (`AppColors`) and text styles from `context.type` (`AppTypography`);
  spacing and radii from `AppSpace` / `AppRadius`. `theme/app_theme.dart` is the single theme file. Never
  hard-code hex, `Colors.*`, an ad-hoc alpha colour, a `fontSize` or an off-scale padding in a screen; add
  a token instead. Both themes must work: `test/theme_contrast_test.dart` holds text and meaning colours
  at WCAG AA (4.5:1) on `surface` and `background` in dark and light.
- Motion: durations and curves come only from `AppMotion`, and every animation is a cut when
  `MediaQuery.disableAnimationsOf(context)` is true (`AppMotion.of`). Test animated widgets with
  reduced motion on.
- Destructive actions ask first with `showAppConfirm(..., destructive: true)`.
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
