import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

import 'tables/exercises_table.dart';
import 'tables/exercise_notes_table.dart';
import 'tables/exercise_variations_table.dart';
import 'tables/sessions_table.dart';
import 'tables/sets_table.dart';
import 'tables/bodyweight_table.dart';
import 'tables/programs_table.dart';
import 'tables/program_phases_table.dart';
import 'tables/wod_templates_table.dart';
import 'tables/wod_exercise_groups_table.dart';
import 'tables/wod_template_exercises_table.dart';
import 'tables/daily_tasks_table.dart';
import 'tables/daily_task_completions_table.dart';
import 'tables/user_profile_table.dart';
import 'tables/user_exercise_settings_table.dart';
import 'tables/exercise_muscles_table.dart';
import 'tables/challenges_table.dart';
import 'tables/fasts_table.dart';
import 'tables/fasting_days_table.dart';
import '../utils/sync_ids.dart';
import 'daos/exercises_dao.dart';
import 'daos/exercise_notes_dao.dart';
import 'daos/exercise_variations_dao.dart';
import 'daos/programs_dao.dart';
import 'daos/sessions_dao.dart';
import 'daos/sets_dao.dart';
import 'daos/bodyweight_dao.dart';
import 'daos/daily_tasks_dao.dart';
import 'daos/user_profile_dao.dart';
import 'daos/muscle_volume_dao.dart';
import 'daos/challenges_dao.dart';
import 'daos/fasting_dao.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Exercises,
    WorkoutSessions,
    WorkoutSets,
    BodyweightEntries,
    Programs,
    ProgramPhases,
    WodTemplates,
    WodExerciseGroups,
    WodTemplateExercises,
    DailyTasks,
    DailyTaskCompletions,
    UserProfiles,
    ExerciseMuscles,
    ExerciseNotes,
    ExerciseVariations,
    Challenges,
    ChallengeAttempts,
    ChallengeMilestones,
    UserExerciseSettings,
    Fasts,
    FastingDays,
  ],
  daos: [
    ExercisesDao,
    ProgramsDao,
    SessionsDao,
    SetsDao,
    BodyweightDao,
    DailyTasksDao,
    UserProfileDao,
    ExerciseNotesDao,
    ExerciseVariationsDao,
    MuscleVolumeDao,
    ChallengesDao,
    FastingDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  /// Test-only constructor that accepts an explicit [QueryExecutor].
  AppDatabase.forTesting(super.e);

  /// Opens the database now, running any pending migration, instead of on
  /// whatever screen touches it first. Throws if open/migration fails.
  Future<void> ensureOpen() => customSelect('SELECT 1').get();

  static const List<String> _kSyncedTables = [
    'exercises',
    'workout_sessions',
    'workout_sets',
    'bodyweight_entries',
    'programs',
    'program_phases',
    'wod_templates',
    'wod_exercise_groups',
    'wod_template_exercises',
    'daily_tasks',
    'daily_task_completions',
    'user_profiles',
    'exercise_muscles',
    'exercise_notes',
    'exercise_variations',
    'challenges',
    'challenge_attempts',
    'challenge_milestones',
    'user_exercise_settings',
    'fasts',
    'fasting_days',
  ];

  @override
  int get schemaVersion => 32;

  /// Deletions of synced rows, recorded by the `trg_sync_del_<table>`
  /// triggers (#42): `(table_name, sync_id, deleted_at)` with `deleted_at` in
  /// Unix seconds. A future sync pushes these as deletes.
  static const kSyncTombstonesTable = '_sync_tombstones';

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _ensureSyncUniqueIndexes();
          await _ensureSyncTriggers();
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
          // Rebuilding a table in a migration drops its triggers; re-create
          // any that are missing on every open so none is ever lost.
          await _ensureSyncTriggers();
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.createTable(programs);
            await m.createTable(programPhases);
            await m.createTable(wodTemplates);
            await m.createTable(wodTemplateExercises);
            await m.addColumn(workoutSessions, workoutSessions.wodTemplateId);
            await m.addColumn(workoutSessions, workoutSessions.weekNumber);
          }
          if (from < 3) {
            await m.createTable(dailyTasks);
            await m.createTable(dailyTaskCompletions);
          }
          if (from < 4) {
            await m.addColumn(exercises, exercises.isTimed);
            await m.addColumn(workoutSets, workoutSets.durationSeconds);
          }
          if (from < 5) {
            await m.addColumn(wodTemplates, wodTemplates.restSeconds);
          }
          if (from < 6) {
            await m.createTable(wodExerciseGroups);
            await m.addColumn(
                wodTemplateExercises, wodTemplateExercises.groupId);
            await m.addColumn(
                wodTemplateExercises, wodTemplateExercises.restSeconds);
          }
          if (from < 7) {
            await m.addColumn(wodExerciseGroups, wodExerciseGroups.name);
          }
          if (from < 9) {
            await m.createTable(userProfiles);
          }
          if (from < 10) {
            final cols = await customSelect(
              'PRAGMA table_info(user_profiles)',
            ).get();
            final hasWeeklyRate =
                cols.any((r) => r.read<String>('name') == 'weekly_rate_kg');
            if (!hasWeeklyRate) {
              await m.addColumn(userProfiles, userProfiles.weeklyRateKg);
            }
          }
          if (from < 11) {
            await m.addColumn(wodTemplateExercises, wodTemplateExercises.targetRpe);
            await m.addColumn(wodTemplateExercises, wodTemplateExercises.videoUrl);
          }
          if (from < 12) {
            final cols = await customSelect(
              'PRAGMA table_info(wod_template_exercises)',
            ).get();
            final hasCol = cols.any(
              (r) => r.read<String>('name') == 'rest_between_sets_seconds',
            );
            if (!hasCol) {
              await m.addColumn(
                wodTemplateExercises,
                wodTemplateExercises.restBetweenSetsSeconds,
              );
            }
          }
          if (from < 13) {
            final tables = await customSelect(
              "SELECT name FROM sqlite_master WHERE type='table'",
            ).get();
            final exists =
                tables.any((r) => r.read<String>('name') == 'exercise_muscles');
            if (!exists) {
              await m.createTable(exerciseMuscles);
            }
          }
          if (from < 14) {
            // rpe/notes have been part of the WorkoutSets class for a long time
            // but were never added via a migration, so devices whose
            // workout_sets table was created before those columns existed are
            // missing them — writing rpe/notes then crashes with "no such
            // column". Add them if absent (fresh installs already have them).
            final cols = await customSelect(
              'PRAGMA table_info(workout_sets)',
            ).get();
            final names =
                cols.map((r) => r.read<String>('name')).toSet();
            if (!names.contains('rpe')) {
              await m.addColumn(workoutSets, workoutSets.rpe);
            }
            if (!names.contains('notes')) {
              await m.addColumn(workoutSets, workoutSets.notes);
            }
          }
          if (from < 15) {
            final tables = await customSelect(
              "SELECT name FROM sqlite_master WHERE type='table'",
            ).get();
            final exists =
                tables.any((r) => r.read<String>('name') == 'exercise_notes');
            if (!exists) {
              await m.createTable(exerciseNotes);
            }
          }
          if (from < 16) {
            final tables = await customSelect(
              "SELECT name FROM sqlite_master WHERE type='table'",
            ).get();
            final names = tables.map((r) => r.read<String>('name')).toSet();
            if (!names.contains('exercise_variations')) {
              await m.createTable(exerciseVariations);
            }
          }
          if (from < 17) {
            final tables = await customSelect(
              "SELECT name FROM sqlite_master WHERE type='table'",
            ).get();
            final names = tables.map((r) => r.read<String>('name')).toSet();
            if (!names.contains('exercise_variations')) {
              await m.createTable(exerciseVariations);
            }
          }
          if (from < 18) {
            // RPE → RIR migration: additive, keeps the old rpe/targetRpe
            // columns for one release. RIR = 10 − RPE; nulls stay null.
            //
            // Guard on table/column existence (see the from<14 step above for
            // the same rationale): some devices may be missing these tables
            // or columns depending on their exact upgrade history, and tests
            // seed minimal schemas that don't always include every table.
            final tables = await customSelect(
              "SELECT name FROM sqlite_master WHERE type='table'",
            ).get();
            final tableNames = tables.map((r) => r.read<String>('name')).toSet();

            if (tableNames.contains('workout_sets')) {
              final cols = await customSelect(
                'PRAGMA table_info(workout_sets)',
              ).get();
              final colNames = cols.map((r) => r.read<String>('name')).toSet();
              if (!colNames.contains('rir')) {
                await m.addColumn(workoutSets, workoutSets.rir);
              }
              if (colNames.contains('rpe')) {
                await customStatement(
                  'UPDATE workout_sets SET rir = 10.0 - rpe WHERE rpe IS NOT NULL;',
                );
              }
            }

            if (tableNames.contains('wod_template_exercises')) {
              final cols = await customSelect(
                'PRAGMA table_info(wod_template_exercises)',
              ).get();
              final colNames = cols.map((r) => r.read<String>('name')).toSet();
              if (!colNames.contains('target_rir')) {
                await m.addColumn(
                    wodTemplateExercises, wodTemplateExercises.targetRir);
              }
              if (colNames.contains('target_rpe')) {
                await customStatement(
                  'UPDATE wod_template_exercises SET target_rir = 10.0 - target_rpe '
                  'WHERE target_rpe IS NOT NULL;',
                );
              }
            }
          }
          if (from < 19) {
            // Weight Goal Coaching Loop: additive nullable columns on
            // user_profiles. Guard on column existence (see the from<10
            // step above for the same rationale — devices may have reached
            // v18 via different upgrade paths, and tests seed minimal
            // schemas).
            final tables = await customSelect(
              "SELECT name FROM sqlite_master WHERE type='table'",
            ).get();
            final tableNames = tables.map((r) => r.read<String>('name')).toSet();

            if (tableNames.contains('user_profiles')) {
              final cols = await customSelect(
                'PRAGMA table_info(user_profiles)',
              ).get();
              final colNames = cols.map((r) => r.read<String>('name')).toSet();

              if (!colNames.contains('plan_start_date')) {
                await m.addColumn(userProfiles, userProfiles.planStartDate);
              }
              if (!colNames.contains('plan_start_weight_kg')) {
                await m.addColumn(
                    userProfiles, userProfiles.planStartWeightKg);
              }
              if (!colNames.contains('plan_target_date')) {
                await m.addColumn(userProfiles, userProfiles.planTargetDate);
              }
              if (!colNames.contains('weigh_in_interval_days')) {
                await m.addColumn(
                    userProfiles, userProfiles.weighInIntervalDays);
              }
              if (!colNames.contains('weigh_in_reminders_enabled')) {
                await m.addColumn(
                    userProfiles, userProfiles.weighInRemindersEnabled);
              }
              if (!colNames.contains('weigh_in_last_reminder_at')) {
                await m.addColumn(
                    userProfiles, userProfiles.weighInLastReminderAt);
              }
            }
          }
          if (from < 20) {
            // Muscle Taxonomy + Weekly Volume Report: additive-only,
            // non-destructive migration. Never drops tables or deletes
            // exercise_muscles rows — legacy rows are marked is_active = 0
            // instead, and ambiguous exercises are flagged for review.
            // Guarded on table/column existence (see the from<14 step above
            // for the same rationale — devices may have reached v19 via
            // different upgrade paths, and tests seed minimal schemas).
            final tables = await customSelect(
              "SELECT name FROM sqlite_master WHERE type='table'",
            ).get();
            final tableNames = tables.map((r) => r.read<String>('name')).toSet();

            // `exercises` gets its new review columns whenever the table
            // exists, regardless of whether `exercise_muscles` is present
            // (some upgrade paths/tests exercise `exercises` in isolation).
            if (tableNames.contains('exercises')) {
              final exCols =
                  await customSelect('PRAGMA table_info(exercises)').get();
              final exColNames =
                  exCols.map((r) => r.read<String>('name')).toSet();
              if (!exColNames.contains('muscle_needs_review')) {
                await m.addColumn(exercises, exercises.muscleNeedsReview);
              }
              if (!exColNames.contains('muscle_review_note')) {
                await m.addColumn(exercises, exercises.muscleReviewNote);
              }
            }

            if (tableNames.contains('exercise_muscles')) {
              final emCols = await customSelect(
                'PRAGMA table_info(exercise_muscles)',
              ).get();
              final emColNames = emCols.map((r) => r.read<String>('name')).toSet();

              final roleColumnIsNew = !emColNames.contains('role');
              if (roleColumnIsNew) {
                await m.addColumn(exerciseMuscles, exerciseMuscles.role);
              }
              if (!emColNames.contains('is_active')) {
                await m.addColumn(exerciseMuscles, exerciseMuscles.isActive);
              }

              if (roleColumnIsNew) {
                // Normalize the old sortOrder==0-is-primary convention into
                // the new explicit role column.
                await customStatement(
                  "UPDATE exercise_muscles SET role = 'primary' WHERE sort_order = 0;",
                );
                await customStatement(
                  "UPDATE exercise_muscles SET role = 'secondary' WHERE sort_order > 0;",
                );
              }

              if (tableNames.contains('exercises')) {
                // ── Legacy broad-tag mapping ────────────────────────────
                // Exact 1:1 tags (Chest, Biceps, Triceps, Quads, Hamstrings,
                // Glutes, Calves) are already valid taxonomy names — nothing
                // to migrate for them.

                // Safe renames: singular Front/Rear Delt -> plural taxonomy
                // names. No ambiguity, so no review flag.
                await _migrateLegacyMuscleTag(
                  from: 'Front Delt',
                  to: 'Front Delts',
                  needsReview: false,
                );
                await _migrateLegacyMuscleTag(
                  from: 'Rear Delt',
                  to: 'Rear Delts',
                  needsReview: false,
                );

                // Ambiguous tags: pick the single most likely muscle and
                // flag the exercise for athlete review (FR-016/FR-017).
                await _migrateLegacyMuscleTag(
                  from: 'Back',
                  to: 'Lats',
                  needsReview: true,
                  reviewNote: 'Migrated legacy "Back" to Lats — review for '
                      'Upper Back, Traps, or Spinal Erectors.',
                );
                await _migrateLegacyMuscleTag(
                  from: 'Shoulders',
                  to: 'Side Delts',
                  needsReview: true,
                  reviewNote:
                      'Migrated legacy "Shoulders" to Side Delts — review '
                      'for Front Delts or Rear Delts.',
                );
                await _migrateLegacyMuscleTag(
                  from: 'Core',
                  to: 'Abs',
                  needsReview: true,
                  reviewNote: 'Migrated legacy "Core" to Abs — review for '
                      'Obliques.',
                );

                // Full Body / Cardio: no safe single-muscle mapping exists.
                // Deactivate the legacy rows (never delete them) and flag
                // any exercise left with zero active taxonomy muscles.
                await customStatement(
                  "UPDATE exercise_muscles SET is_active = 0 WHERE muscle = 'Full Body';",
                );
                await customStatement(
                  "UPDATE exercise_muscles SET is_active = 0 WHERE muscle = 'Cardio';",
                );

                const trainableMuscleList =
                    "'Chest','Lats','Upper Back','Traps','Spinal Erectors',"
                    "'Front Delts','Side Delts','Rear Delts','Biceps',"
                    "'Triceps','Forearms','Quads','Hamstrings','Glutes',"
                    "'Adductors','Abductors','Hip Flexors','Calves','Abs',"
                    "'Obliques','Neck'";

                // Full Body: always ambiguous — flag for review whenever an
                // exercise has no other active taxonomy muscle remaining.
                await customStatement(
                  'UPDATE exercises '
                  'SET muscle_needs_review = 1, '
                  '    muscle_review_note = TRIM(COALESCE(muscle_review_note || \' \', \'\') || '
                  "      'Migrated legacy \"Full Body\" tag — assign specific muscles for this "
                  "exercise to count toward muscle volume.') "
                  'WHERE id IN (SELECT DISTINCT exercise_id FROM exercise_muscles WHERE muscle = \'Full Body\') '
                  'AND id NOT IN ('
                  '  SELECT DISTINCT exercise_id FROM exercise_muscles '
                  '  WHERE is_active = 1 AND muscle IN ($trainableMuscleList)'
                  ');',
                );

                // Cardio: default cardio exercises are intentionally
                // muscle-less and should not be flagged; anything else
                // (custom or non-cardio exercises tagged Cardio) with no
                // remaining active taxonomy muscle is flagged for review.
                await customStatement(
                  'UPDATE exercises '
                  'SET muscle_needs_review = 1, '
                  '    muscle_review_note = TRIM(COALESCE(muscle_review_note || \' \', \'\') || '
                  "      'Migrated legacy \"Cardio\" tag — assign specific muscles if this "
                  "exercise should count toward muscle volume.') "
                  'WHERE id IN (SELECT DISTINCT exercise_id FROM exercise_muscles WHERE muscle = \'Cardio\') '
                  'AND id NOT IN ('
                  '  SELECT DISTINCT exercise_id FROM exercise_muscles '
                  '  WHERE is_active = 1 AND muscle IN ($trainableMuscleList)'
                  ') '
                  "AND name NOT IN ('Treadmill Run','Rowing Machine','Jump Rope',"
                  "'Assault Bike','Stairmaster','Cycling');",
                );
              }
            }
          }
          if (from < 21) {
            // Non-destructive exercise deletion: additive `archived` column
            // on exercises. Guarded on table/column existence (see the
            // from<14 step above for the same rationale — devices may have
            // reached v20 via different upgrade paths, and tests seed
            // minimal schemas that don't always include every table).
            final tables = await customSelect(
              "SELECT name FROM sqlite_master WHERE type='table'",
            ).get();
            final tableNames = tables.map((r) => r.read<String>('name')).toSet();

            if (tableNames.contains('exercises')) {
              final exCols =
                  await customSelect('PRAGMA table_info(exercises)').get();
              final exColNames =
                  exCols.map((r) => r.read<String>('name')).toSet();
              if (!exColNames.contains('archived')) {
                await m.addColumn(exercises, exercises.archived);
              }
            }
          }
          if (from < 22) {
            // Flash workouts: wod_templates.phase_id becomes nullable (a flash
            // workout has no program phase) and gains reminder / archive /
            // ordering columns. SQLite cannot relax NOT NULL in place, so the
            // table is rebuilt by drift (ids and all rows are preserved).
            // Guarded: upgrades from < v2 create the table in its final shape.
            final tables = await customSelect(
              "SELECT name FROM sqlite_master WHERE type='table'",
            ).get();
            final tableNames = tables.map((r) => r.read<String>('name')).toSet();
            if (tableNames.contains('wod_templates')) {
              final cols =
                  await customSelect('PRAGMA table_info(wod_templates)').get();
              final colNames = cols.map((r) => r.read<String>('name')).toSet();
              if (!colNames.contains('reminder_days')) {
                await customStatement('PRAGMA foreign_keys = OFF');
                final nowEpoch =
                    DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
                if (!colNames.contains('sync_id')) {
                  await customStatement(
                    "ALTER TABLE wod_templates ADD COLUMN sync_id TEXT NOT NULL DEFAULT '';",
                  );
                }
                if (!colNames.contains('user_id')) {
                  await customStatement(
                    'ALTER TABLE wod_templates ADD COLUMN user_id TEXT NULL;',
                  );
                }
                if (!colNames.contains('updated_at')) {
                  await customStatement(
                    'ALTER TABLE wod_templates ADD COLUMN updated_at INTEGER NOT NULL DEFAULT 0;',
                  );
                  await customStatement(
                    'UPDATE wod_templates SET updated_at = ? WHERE updated_at = 0;',
                    [nowEpoch],
                  );
                }
                if (!colNames.contains('deleted_at')) {
                  await customStatement(
                    'ALTER TABLE wod_templates ADD COLUMN deleted_at INTEGER NULL;',
                  );
                }
                // TableMigration is drift's supported way to rebuild a table
                // (SQLite can't relax NOT NULL in place); it is only flagged
                // experimental. This v22 step has shipped, so don't change it.
                // ignore: experimental_member_use
                await m.alterTable(TableMigration(
                  wodTemplates,
                  newColumns: [
                    wodTemplates.reminderDays,
                    wodTemplates.reminderHour,
                    wodTemplates.reminderMinute,
                    wodTemplates.isArchived,
                    wodTemplates.sortOrder,
                    // Added in v30; the rebuild uses today's table, so a
                    // column from a later version is new here too.
                    if (!colNames.contains('setup_seconds'))
                      wodTemplates.setupSeconds,
                  ],
                ));
              }
            }
          }
          if (from < 23) {
            final tables = await customSelect(
              "SELECT name FROM sqlite_master WHERE type='table'",
            ).get();
            final tableNames = tables.map((r) => r.read<String>('name')).toSet();
            if (tableNames.contains('daily_tasks')) {
              final cols =
                  await customSelect('PRAGMA table_info(daily_tasks)').get();
              final colNames = cols.map((r) => r.read<String>('name')).toSet();
              if (!colNames.contains('reminder_days')) {
                await m.addColumn(dailyTasks, dailyTasks.reminderDays);
              }
            }
          }
          if (from < 24) {
            final tables = await customSelect(
              "SELECT name FROM sqlite_master WHERE type='table'",
            ).get();
            final tableNames = tables.map((r) => r.read<String>('name')).toSet();

            if (tableNames.contains('exercises')) {
              final cols =
                  await customSelect('PRAGMA table_info(exercises)').get();
              final colNames = cols.map((r) => r.read<String>('name')).toSet();
              if (!colNames.contains('tracking_mode')) {
                await m.addColumn(exercises, exercises.trackingMode);
              }
              // Timed exercises -> 'timed'
              await customStatement(
                "UPDATE exercises SET tracking_mode = 'timed' WHERE is_timed = 1;",
              );
              // Known bodyweight rep exercises -> 'bodyweight_reps' ONLY if
              // they have never been logged with added weight (weight_kg > 0).
              const bwNames = [
                'Pull-ups',
                'Push-ups',
                'Dips',
                'Chin-ups',
                'Hanging Leg Raise',
                'Ab Wheel Rollout',
                'Decline Sit-up',
                'Russian Twist',
                'Dead Bug',
              ];
              final placeholders = List.filled(bwNames.length, '?').join(', ');
              final hasWorkoutSets = tableNames.contains('workout_sets');
              if (hasWorkoutSets) {
                await customStatement(
                  "UPDATE exercises SET tracking_mode = 'bodyweight_reps' "
                  "WHERE is_timed = 0 AND name IN ($placeholders) "
                  "AND NOT EXISTS ("
                  "  SELECT 1 FROM workout_sets ws "
                  "  WHERE ws.exercise_id = exercises.id AND ws.weight_kg > 0"
                  ");",
                  bwNames,
                );
              } else {
                await customStatement(
                  "UPDATE exercises SET tracking_mode = 'bodyweight_reps' "
                  "WHERE is_timed = 0 AND name IN ($placeholders);",
                  bwNames,
                );
              }
            }
          }
          if (from < 25) {
            final tables = await customSelect(
              "SELECT name FROM sqlite_master WHERE type='table'",
            ).get();
            final tableNames = tables.map((r) => r.read<String>('name')).toSet();
            if (!tableNames.contains('challenges')) {
              await m.createTable(challenges);
            }
            if (!tableNames.contains('challenge_attempts')) {
              await m.createTable(challengeAttempts);
            }
            if (!tableNames.contains('challenge_milestones')) {
              await m.createTable(challengeMilestones);
            }
          }
          if (from < 26) {
            final tables = await customSelect(
              "SELECT name FROM sqlite_master WHERE type='table'",
            ).get();
            final tableNames = tables.map((r) => r.read<String>('name')).toSet();
            if (tableNames.contains('daily_tasks')) {
              final cols =
                  await customSelect('PRAGMA table_info(daily_tasks)').get();
              final colNames = cols.map((r) => r.read<String>('name')).toSet();
              if (!colNames.contains('dose')) {
                await m.addColumn(dailyTasks, dailyTasks.dose);
              }
              if (!colNames.contains('timing')) {
                await m.addColumn(dailyTasks, dailyTasks.timing);
              }
            }
          }
          if (from < 27) {
            final tables = await customSelect(
              "SELECT name FROM sqlite_master WHERE type='table'",
            ).get();
            final tableNames = tables.map((r) => r.read<String>('name')).toSet();
            if (tableNames.contains('exercises')) {
              final cols =
                  await customSelect('PRAGMA table_info(exercises)').get();
              final colNames = cols.map((r) => r.read<String>('name')).toSet();
              if (!colNames.contains('canonical_key')) {
                await m.addColumn(exercises, exercises.canonicalKey);
              }
            }
          }
          if (from < 28) {
            await _migrateToV28(m);
          }
          if (from < 29) {
            await _ensureSyncTriggers();
          }
          if (from < 30) {
            // Exercise figures: "Moves like" and an attached image/GIF.
            final tables = await customSelect(
              "SELECT name FROM sqlite_master WHERE type='table'",
            ).get();
            final tableNames =
                tables.map((r) => r.read<String>('name')).toSet();
            if (tableNames.contains('exercises')) {
              final cols =
                  await customSelect('PRAGMA table_info(exercises)').get();
              final colNames = cols.map((r) => r.read<String>('name')).toSet();
              if (!colNames.contains('motion_key')) {
                await m.addColumn(exercises, exercises.motionKey);
              }
              if (!colNames.contains('media_file')) {
                await m.addColumn(exercises, exercises.mediaFile);
              }
            }
          }
          if (from < 31) {
            // Per-workout set-up time (session loop). Two branches both
            // shipped a "v30": main's added the exercise media columns, and
            // pre-release session-loop builds added `setup_seconds` instead.
            // Ensure all three, so a device on either v30 ends up complete.
            final tables = await customSelect(
              "SELECT name FROM sqlite_master WHERE type='table'",
            ).get();
            final tableNames =
                tables.map((r) => r.read<String>('name')).toSet();
            if (tableNames.contains('exercises')) {
              final cols =
                  await customSelect('PRAGMA table_info(exercises)').get();
              final colNames = cols.map((r) => r.read<String>('name')).toSet();
              if (!colNames.contains('motion_key')) {
                await m.addColumn(exercises, exercises.motionKey);
              }
              if (!colNames.contains('media_file')) {
                await m.addColumn(exercises, exercises.mediaFile);
              }
            }
            if (tableNames.contains('wod_templates')) {
              final cols =
                  await customSelect('PRAGMA table_info(wod_templates)').get();
              final colNames = cols.map((r) => r.read<String>('name')).toSet();
              if (!colNames.contains('setup_seconds')) {
                await m.addColumn(wodTemplates, wodTemplates.setupSeconds);
              }
            }
          }
          if (from < 32) {
            await _migrateToV32(m);
          }
          if (from >= 3 && from < 8) {
            final cols = await customSelect(
              'PRAGMA table_info(daily_tasks)',
            ).get();
            final hasIconName =
                cols.any((r) => r.read<String>('name') == 'icon_name');
            if (!hasIconName) {
              await m.addColumn(dailyTasks, dailyTasks.iconName);
            }
          }
        },
      );

  Future<void> _ensureSyncUniqueIndexes([Set<String>? existingTables]) async {
    final tableNames = existingTables ??
        (await customSelect(
          "SELECT name FROM sqlite_master WHERE type='table'",
        ).get())
            .map((r) => r.read<String>('name'))
            .toSet();
    for (final table in _kSyncedTables) {
      if (!tableNames.contains(table)) continue;
      await customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_${table}_sync_id ON $table(sync_id);',
      );
    }
  }

  /// Creates [kSyncTombstonesTable] and, for every table in [_kSyncedTables],
  /// the two sync triggers (#42). Idempotent.
  ///
  /// - `trg_sync_touch_<t>`: after an UPDATE that left `updated_at` unchanged,
  ///   sets it to now, so every write path (DAOs, raw SQL) bumps it.
  /// - `trg_sync_del_<t>`: after a DELETE, records the row's `sync_id` in
  ///   [kSyncTombstonesTable], so hard deletes stay visible to sync.
  ///
  /// Same names and shape as the TEMP triggers in `feat/supabase-auth-sync`'s
  /// `SyncService.ensureLocalSyncInfrastructure`, which can drop its copies.
  Future<void> _ensureSyncTriggers() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS $kSyncTombstonesTable (
        table_name TEXT NOT NULL,
        sync_id TEXT NOT NULL,
        deleted_at INTEGER NOT NULL,
        PRIMARY KEY (table_name, sync_id)
      );
    ''');
    final tableNames = (await customSelect(
      "SELECT name FROM sqlite_master WHERE type='table'",
    ).get())
        .map((r) => r.read<String>('name'))
        .toSet();
    for (final t in _kSyncedTables) {
      if (!tableNames.contains(t)) continue;
      await customStatement('''
        CREATE TRIGGER IF NOT EXISTS trg_sync_touch_$t
        AFTER UPDATE ON $t
        WHEN NEW.updated_at = OLD.updated_at
        BEGIN
          UPDATE $t SET updated_at = CAST(strftime('%s', 'now') AS INTEGER)
          WHERE id = NEW.id;
        END;
      ''');
      await customStatement('''
        CREATE TRIGGER IF NOT EXISTS trg_sync_del_$t
        AFTER DELETE ON $t
        BEGIN
          INSERT OR REPLACE INTO $kSyncTombstonesTable
            (table_name, sync_id, deleted_at)
          VALUES ('$t', OLD.sync_id, CAST(strftime('%s', 'now') AS INTEGER));
        END;
      ''');
    }
  }

  /// Fasting (schema v32): the `fasts` and `fasting_days` tables, the live
  /// `day` unique index, and the schedule / fasted columns on
  /// `user_profiles`, `bodyweight_entries` and `workout_sessions`. Additive
  /// and guarded on existence. The sync triggers on the new tables come from
  /// `beforeOpen`.
  Future<void> _migrateToV32(Migrator m) async {
    final tableNames = (await customSelect(
      "SELECT name FROM sqlite_master WHERE type='table'",
    ).get())
        .map((r) => r.read<String>('name'))
        .toSet();
    if (!tableNames.contains('fasts')) {
      await m.createTable(fasts);
      tableNames.add('fasts');
    }
    if (!tableNames.contains('fasting_days')) {
      await m.createTable(fastingDays);
      tableNames.add('fasting_days');
    }
    final hasLiveDayIndex = (await customSelect(
      "SELECT 1 FROM sqlite_master WHERE type='index' "
      "AND name='idx_fasting_days_live_day'",
    ).get())
        .isNotEmpty;
    if (!hasLiveDayIndex) await m.createIndex(idxFastingDaysLiveDay);
    await _ensureSyncUniqueIndexes(tableNames);

    Future<Set<String>> columnsOf(String table) async =>
        (await customSelect('PRAGMA table_info($table)').get())
            .map((r) => r.read<String>('name'))
            .toSet();

    if (tableNames.contains('user_profiles')) {
      final cols = await columnsOf('user_profiles');
      for (final (name, column) in <(String, GeneratedColumn)>[
        ('fasting_protocol', userProfiles.fastingProtocol),
        ('fasting_target_minutes', userProfiles.fastingTargetMinutes),
        ('fasting_start_minute_of_day', userProfiles.fastingStartMinuteOfDay),
        ('fast_days_mask', userProfiles.fastDaysMask),
        ('fast_day_type', userProfiles.fastDayType),
        ('fast_day_kcal', userProfiles.fastDayKcal),
        ('fasting_calorie_mode', userProfiles.fastingCalorieMode),
        ('fasting_schedule_since', userProfiles.fastingScheduleSince),
        ('fasting_reminders_enabled', userProfiles.fastingRemindersEnabled),
      ]) {
        if (!cols.contains(name)) await m.addColumn(userProfiles, column);
      }
    }
    if (tableNames.contains('bodyweight_entries') &&
        !(await columnsOf('bodyweight_entries')).contains('fasted_override')) {
      await m.addColumn(bodyweightEntries, bodyweightEntries.fastedOverride);
    }
    if (tableNames.contains('workout_sessions') &&
        !(await columnsOf('workout_sessions')).contains('fasted_minutes')) {
      await m.addColumn(workoutSessions, workoutSessions.fastedMinutes);
    }
  }

  /// The synced table names, for tests.
  @visibleForTesting
  static List<String> get syncedTables => _kSyncedTables;

  Future<void> _migrateToV28(Migrator m) async {
    final tables = await customSelect(
      "SELECT name FROM sqlite_master WHERE type='table'",
    ).get();
    final tableNames = tables.map((r) => r.read<String>('name')).toSet();

    if (!tableNames.contains('user_exercise_settings')) {
      await m.createTable(userExerciseSettings);
      tableNames.add('user_exercise_settings');
    }

    if (tableNames.contains('exercises')) {
      final cols = await customSelect('PRAGMA table_info(exercises)').get();
      final colNames = cols.map((r) => r.read<String>('name')).toSet();
      if (!colNames.contains('deprecated')) {
        await customStatement(
          'ALTER TABLE exercises ADD COLUMN deprecated INTEGER NOT NULL DEFAULT 0;',
        );
      }
    }

    if (tableNames.contains('programs')) {
      final cols = await customSelect('PRAGMA table_info(programs)').get();
      final colNames = cols.map((r) => r.read<String>('name')).toSet();
      if (!colNames.contains('is_public')) {
        await customStatement(
          'ALTER TABLE programs ADD COLUMN is_public INTEGER NOT NULL DEFAULT 0;',
        );
      }
      if (!colNames.contains('source_program_sync_id')) {
        await customStatement(
          'ALTER TABLE programs ADD COLUMN source_program_sync_id TEXT NULL;',
        );
      }
    }

    for (final table in _kSyncedTables) {
      if (!tableNames.contains(table)) continue;
      final cols = await customSelect('PRAGMA table_info($table)').get();
      final colNames = cols.map((r) => r.read<String>('name')).toSet();

      if (!colNames.contains('sync_id')) {
        await customStatement(
          "ALTER TABLE $table ADD COLUMN sync_id TEXT NOT NULL DEFAULT '';",
        );
      }
      if (!colNames.contains('user_id')) {
        await customStatement(
          'ALTER TABLE $table ADD COLUMN user_id TEXT NULL;',
        );
      }
      if (!colNames.contains('updated_at')) {
        final nowEpoch = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
        await customStatement(
          'ALTER TABLE $table ADD COLUMN updated_at INTEGER NOT NULL DEFAULT 0;',
        );
        await customStatement(
          'UPDATE $table SET updated_at = ? WHERE updated_at = 0;',
          [nowEpoch],
        );
      }
      if (!colNames.contains('deleted_at')) {
        await customStatement(
          'ALTER TABLE $table ADD COLUMN deleted_at INTEGER NULL;',
        );
      }

      if (table == 'exercises' && colNames.contains('canonical_key')) {
        final emptyRows = await customSelect(
          "SELECT id, canonical_key FROM exercises WHERE sync_id = ''",
        ).get();
        for (final row in emptyRows) {
          final id = row.read<int>('id');
          final key = row.readNullable<String>('canonical_key');
          final uuid = key != null && key.isNotEmpty
              ? globalExerciseSyncId(key)
              : generateUuidV4();
          await customStatement(
            'UPDATE exercises SET sync_id = ? WHERE id = ?',
            [uuid, id],
          );
        }
      } else {
        final emptyRows = await customSelect(
          "SELECT id FROM $table WHERE sync_id = ''",
        ).get();
        for (final row in emptyRows) {
          final id = row.read<int>('id');
          await customStatement(
            'UPDATE $table SET sync_id = ? WHERE id = ?',
            [generateUuidV4(), id],
          );
        }
      }
    }

    await _ensureSyncUniqueIndexes(tableNames);

    // Mirror any personal exercise state (archived, notes, muscle review flags)
    // into user_exercise_settings so shared global exercise rows stay clean.
    if (tableNames.contains('exercises')) {
      final exCols = await customSelect('PRAGMA table_info(exercises)').get();
      final exColNames = exCols.map((r) => r.read<String>('name')).toSet();
      if (exColNames.containsAll([
        'archived',
        'notes',
        'muscle_needs_review',
        'muscle_review_note',
      ])) {
        final personalRows = await customSelect(
          'SELECT id, archived, notes, muscle_needs_review, muscle_review_note '
          'FROM exercises '
          'WHERE (archived = 1 OR (notes IS NOT NULL AND length(trim(notes)) > 0) OR muscle_needs_review = 1) '
          'AND NOT EXISTS (SELECT 1 FROM user_exercise_settings ues WHERE ues.exercise_id = exercises.id)',
        ).get();
        final nowEpoch = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
        for (final r in personalRows) {
          await customStatement(
            'INSERT INTO user_exercise_settings '
            '(exercise_id, archived, notes, muscle_needs_review, muscle_review_note, sync_id, updated_at) '
            'VALUES (?, ?, ?, ?, ?, ?, ?)',
            [
              r.read<int>('id'),
              r.read<int>('archived'),
              r.readNullable<String>('notes'),
              r.read<int>('muscle_needs_review'),
              r.readNullable<String>('muscle_review_note'),
              generateUuidV4(),
              nowEpoch,
            ],
          );
        }
      }
    }
  }

  /// Migrates one legacy broad muscle tag ([from]) to an active v20
  /// taxonomy muscle ([to]) for every exercise that has it, without
  /// deleting the legacy row: the legacy row is marked `is_active = 0` and
  /// a new active row is inserted (idempotently, via `NOT EXISTS`) that
  /// preserves the legacy row's role. When [needsReview] is true, exercises
  /// touched by this mapping are flagged `muscle_needs_review = 1` with
  /// [reviewNote] appended (FR-016/FR-017).
  Future<void> _migrateLegacyMuscleTag({
    required String from,
    required String to,
    required bool needsReview,
    String? reviewNote,
  }) async {
    await customStatement(
      'INSERT INTO exercise_muscles (exercise_id, muscle, sort_order, role, is_active) '
      'SELECT legacy.exercise_id, ?, legacy.sort_order, legacy.role, 1 '
      'FROM exercise_muscles legacy '
      'WHERE legacy.muscle = ? AND legacy.is_active = 1 '
      'AND NOT EXISTS ('
      '  SELECT 1 FROM exercise_muscles existing '
      '  WHERE existing.exercise_id = legacy.exercise_id '
      '    AND existing.muscle = ? AND existing.is_active = 1'
      ');',
      [to, from, to],
    );

    await customStatement(
      'UPDATE exercise_muscles SET is_active = 0 WHERE muscle = ?;',
      [from],
    );

    if (needsReview && reviewNote != null) {
      await customStatement(
        'UPDATE exercises '
        "SET muscle_needs_review = 1, "
        "    muscle_review_note = TRIM(COALESCE(muscle_review_note || ' ', '') || ?) "
        'WHERE id IN (SELECT DISTINCT exercise_id FROM exercise_muscles WHERE muscle = ?);',
        [reviewNote, from],
      );
    }
  }
}


LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'workout_tracker.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
