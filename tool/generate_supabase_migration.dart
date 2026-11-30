import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker/data/global_exercise_catalog.dart';
import 'package:workout_tracker/models/exercise_muscle_seed.dart';
import 'package:workout_tracker/models/exercise_tracking_mode.dart';
import 'package:workout_tracker/utils/sync_ids.dart';

String _esc(String s) => "'${s.replaceAll("'", "''")}'";

void main() {
  test('generate supabase/migrations/0001_initial_schema.sql', () {
    _generate();
  });
}

void _generate() {
  final b = StringBuffer();

  b.writeln('''
-- ============================================================================
-- StrengthMaxxing — Supabase Postgres Schema v1 + RLS + Global Exercise Seed
-- Generated deterministically from lib/data/global_exercise_catalog.dart
-- ============================================================================

BEGIN;

-- ── 1. Core Exercise Library (Global + User Custom) ─────────────────────────
CREATE TABLE IF NOT EXISTS public.exercises (
  sync_id UUID PRIMARY KEY,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  category TEXT NOT NULL DEFAULT 'Other',
  notes TEXT,
  is_timed BOOLEAN NOT NULL DEFAULT FALSE,
  tracking_mode TEXT NOT NULL DEFAULT 'weighted_reps',
  muscle_needs_review BOOLEAN NOT NULL DEFAULT FALSE,
  muscle_review_note TEXT,
  archived BOOLEAN NOT NULL DEFAULT FALSE,
  canonical_key TEXT,
  deprecated BOOLEAN NOT NULL DEFAULT FALSE,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_exercises_user_updated ON public.exercises(user_id, updated_at);
CREATE UNIQUE INDEX IF NOT EXISTS idx_exercises_global_canonical_key
  ON public.exercises(canonical_key) WHERE user_id IS NULL AND canonical_key IS NOT NULL;

CREATE TABLE IF NOT EXISTS public.exercise_muscles (
  sync_id UUID PRIMARY KEY,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  exercise_sync_id UUID NOT NULL REFERENCES public.exercises(sync_id) ON DELETE CASCADE,
  muscle TEXT NOT NULL,
  sort_order INTEGER NOT NULL DEFAULT 0,
  role TEXT NOT NULL DEFAULT 'primary',
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_exercise_muscles_user_updated ON public.exercise_muscles(user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_exercise_muscles_ex ON public.exercise_muscles(exercise_sync_id);

CREATE TABLE IF NOT EXISTS public.exercise_variations (
  sync_id UUID PRIMARY KEY,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  exercise_sync_id UUID NOT NULL REFERENCES public.exercises(sync_id) ON DELETE CASCADE,
  variation_exercise_sync_id UUID NOT NULL REFERENCES public.exercises(sync_id) ON DELETE CASCADE,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_exercise_variations_user_updated ON public.exercise_variations(user_id, updated_at);

CREATE TABLE IF NOT EXISTS public.user_exercise_settings (
  sync_id UUID PRIMARY KEY,
  user_id UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  exercise_sync_id UUID NOT NULL REFERENCES public.exercises(sync_id) ON DELETE CASCADE,
  archived BOOLEAN NOT NULL DEFAULT FALSE,
  notes TEXT,
  muscle_needs_review BOOLEAN NOT NULL DEFAULT FALSE,
  muscle_review_note TEXT,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (user_id, exercise_sync_id)
);
CREATE INDEX IF NOT EXISTS idx_user_ex_settings_user_updated ON public.user_exercise_settings(user_id, updated_at);

CREATE TABLE IF NOT EXISTS public.exercise_notes (
  sync_id UUID PRIMARY KEY,
  user_id UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  exercise_sync_id UUID NOT NULL REFERENCES public.exercises(sync_id) ON DELETE CASCADE,
  note TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_exercise_notes_user_updated ON public.exercise_notes(user_id, updated_at);

-- ── 2. Programs, Phases, WOD Templates & Flash Workouts ─────────────────────
CREATE TABLE IF NOT EXISTS public.programs (
  sync_id UUID PRIMARY KEY,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  status INTEGER NOT NULL DEFAULT 2,
  notes TEXT,
  is_public BOOLEAN NOT NULL DEFAULT FALSE,
  source_program_sync_id TEXT,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_programs_user_updated ON public.programs(user_id, updated_at);

CREATE TABLE IF NOT EXISTS public.program_phases (
  sync_id UUID PRIMARY KEY,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  program_sync_id UUID NOT NULL REFERENCES public.programs(sync_id) ON DELETE CASCADE,
  phase_number INTEGER NOT NULL,
  name TEXT NOT NULL,
  duration_weeks INTEGER NOT NULL,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_program_phases_user_updated ON public.program_phases(user_id, updated_at);

CREATE TABLE IF NOT EXISTS public.wod_templates (
  sync_id UUID PRIMARY KEY,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  phase_sync_id UUID REFERENCES public.program_phases(sync_id) ON DELETE CASCADE,
  wod_number INTEGER NOT NULL DEFAULT 0,
  name TEXT NOT NULL,
  notes TEXT,
  rest_seconds INTEGER NOT NULL DEFAULT 90,
  reminder_days INTEGER,
  reminder_hour INTEGER,
  reminder_minute INTEGER,
  is_archived BOOLEAN NOT NULL DEFAULT FALSE,
  sort_order INTEGER NOT NULL DEFAULT 0,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_wod_templates_user_updated ON public.wod_templates(user_id, updated_at);

CREATE TABLE IF NOT EXISTS public.wod_exercise_groups (
  sync_id UUID PRIMARY KEY,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  wod_template_sync_id UUID NOT NULL REFERENCES public.wod_templates(sync_id) ON DELETE CASCADE,
  sort_order INTEGER NOT NULL,
  name TEXT,
  rounds INTEGER NOT NULL DEFAULT 3,
  rest_between_exercises_seconds INTEGER NOT NULL DEFAULT 0,
  rest_between_rounds_seconds INTEGER NOT NULL DEFAULT 90,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_wod_groups_user_updated ON public.wod_exercise_groups(user_id, updated_at);

CREATE TABLE IF NOT EXISTS public.wod_template_exercises (
  sync_id UUID PRIMARY KEY,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  wod_template_sync_id UUID NOT NULL REFERENCES public.wod_templates(sync_id) ON DELETE CASCADE,
  exercise_sync_id UUID NOT NULL REFERENCES public.exercises(sync_id) ON DELETE CASCADE,
  sort_order INTEGER NOT NULL,
  group_sync_id UUID REFERENCES public.wod_exercise_groups(sync_id) ON DELETE SET NULL,
  target_sets INTEGER NOT NULL DEFAULT 3,
  rep_range_min INTEGER NOT NULL DEFAULT 6,
  rep_range_max INTEGER NOT NULL DEFAULT 12,
  notes TEXT,
  rest_seconds INTEGER,
  rest_between_sets_seconds INTEGER,
  target_rpe DOUBLE PRECISION,
  target_rir DOUBLE PRECISION,
  video_url TEXT,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_wod_template_ex_user_updated ON public.wod_template_exercises(user_id, updated_at);

-- ── 3. Workout Sessions & Logged Sets ───────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.workout_sessions (
  sync_id UUID PRIMARY KEY,
  user_id UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  date TIMESTAMPTZ NOT NULL,
  workout_name TEXT NOT NULL,
  wod_template_sync_id UUID REFERENCES public.wod_templates(sync_id) ON DELETE SET NULL,
  week_number INTEGER,
  notes TEXT,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_workout_sessions_user_updated ON public.workout_sessions(user_id, updated_at);

CREATE TABLE IF NOT EXISTS public.workout_sets (
  sync_id UUID PRIMARY KEY,
  user_id UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  session_sync_id UUID NOT NULL REFERENCES public.workout_sessions(sync_id) ON DELETE CASCADE,
  exercise_sync_id UUID NOT NULL REFERENCES public.exercises(sync_id) ON DELETE CASCADE,
  set_number INTEGER NOT NULL,
  reps INTEGER NOT NULL,
  weight_kg DOUBLE PRECISION NOT NULL,
  duration_seconds INTEGER,
  rpe DOUBLE PRECISION,
  rir DOUBLE PRECISION,
  notes TEXT,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_workout_sets_user_updated ON public.workout_sets(user_id, updated_at);

-- ── 4. Bodyweight, Supplements, Profile & Challenges ────────────────────────
CREATE TABLE IF NOT EXISTS public.bodyweight_entries (
  sync_id UUID PRIMARY KEY,
  user_id UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  date TIMESTAMPTZ NOT NULL,
  weight_kg DOUBLE PRECISION NOT NULL,
  notes TEXT,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_bodyweight_user_updated ON public.bodyweight_entries(user_id, updated_at);

CREATE TABLE IF NOT EXISTS public.daily_tasks (
  sync_id UUID PRIMARY KEY,
  user_id UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  icon_name TEXT,
  dose TEXT,
  timing TEXT,
  reminder_hour INTEGER,
  reminder_minute INTEGER,
  reminder_days INTEGER,
  is_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  sort_order INTEGER NOT NULL DEFAULT 0,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_daily_tasks_user_updated ON public.daily_tasks(user_id, updated_at);

CREATE TABLE IF NOT EXISTS public.daily_task_completions (
  sync_id UUID PRIMARY KEY,
  user_id UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  task_sync_id UUID NOT NULL REFERENCES public.daily_tasks(sync_id) ON DELETE CASCADE,
  completed_date TIMESTAMPTZ NOT NULL,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_daily_task_comp_user_updated ON public.daily_task_completions(user_id, updated_at);

CREATE TABLE IF NOT EXISTS public.user_profiles (
  sync_id UUID PRIMARY KEY,
  user_id UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  name TEXT NOT NULL DEFAULT '',
  gender TEXT NOT NULL DEFAULT 'male',
  age INTEGER,
  height_cm DOUBLE PRECISION,
  weight_kg DOUBLE PRECISION,
  target_weight_kg DOUBLE PRECISION,
  fitness_goal TEXT NOT NULL DEFAULT 'maintain',
  activity_level TEXT NOT NULL DEFAULT 'moderate',
  weekly_rate_kg DOUBLE PRECISION,
  plan_start_date TIMESTAMPTZ,
  plan_start_weight_kg DOUBLE PRECISION,
  plan_target_date TIMESTAMPTZ,
  weigh_in_interval_days INTEGER,
  weigh_in_reminders_enabled BOOLEAN DEFAULT TRUE,
  weigh_in_last_reminder_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (user_id)
);

CREATE TABLE IF NOT EXISTS public.challenges (
  sync_id UUID PRIMARY KEY,
  user_id UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  exercise_sync_id UUID NOT NULL REFERENCES public.exercises(sync_id) ON DELETE CASCADE,
  target_weight_kg DOUBLE PRECISION,
  target_reps INTEGER,
  target_duration_seconds INTEGER,
  is_completed BOOLEAN NOT NULL DEFAULT FALSE,
  completed_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_challenges_user_updated ON public.challenges(user_id, updated_at);

CREATE TABLE IF NOT EXISTS public.challenge_attempts (
  sync_id UUID PRIMARY KEY,
  user_id UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  challenge_sync_id UUID NOT NULL REFERENCES public.challenges(sync_id) ON DELETE CASCADE,
  weight_kg DOUBLE PRECISION NOT NULL DEFAULT 0,
  reps INTEGER NOT NULL DEFAULT 0,
  duration_seconds INTEGER,
  date TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_challenge_attempts_user_updated ON public.challenge_attempts(user_id, updated_at);

CREATE TABLE IF NOT EXISTS public.challenge_milestones (
  sync_id UUID PRIMARY KEY,
  user_id UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  challenge_sync_id UUID NOT NULL REFERENCES public.challenges(sync_id) ON DELETE CASCADE,
  target_weight_kg DOUBLE PRECISION,
  target_reps INTEGER,
  target_duration_seconds INTEGER,
  achieved_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_challenge_milestones_user_updated ON public.challenge_milestones(user_id, updated_at);

-- ── 5. Row-Level Security (RLS) Policies ────────────────────────────────────
ALTER TABLE public.exercises ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.exercise_muscles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.exercise_variations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_exercise_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.exercise_notes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.programs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.program_phases ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.wod_templates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.wod_exercise_groups ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.wod_template_exercises ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.workout_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.workout_sets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.bodyweight_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.daily_tasks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.daily_task_completions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.challenges ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.challenge_attempts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.challenge_milestones ENABLE ROW LEVEL SECURITY;

-- Hybrid Global + User tables (global rows have user_id IS NULL, readable by all authenticated users, writable only by owner)
DO \$\$
DECLARE
  t TEXT;
BEGIN
  FOREACH t IN ARRAY ARRAY['exercises', 'exercise_muscles', 'exercise_variations'] LOOP
    EXECUTE format('DROP POLICY IF EXISTS "%s_select_global_or_own" ON public.%I', t, t);
    EXECUTE format('CREATE POLICY "%s_select_global_or_own" ON public.%I FOR SELECT TO authenticated USING (user_id IS NULL OR user_id = auth.uid())', t, t);

    EXECUTE format('DROP POLICY IF EXISTS "%s_insert_own" ON public.%I', t, t);
    EXECUTE format('CREATE POLICY "%s_insert_own" ON public.%I FOR INSERT TO authenticated WITH CHECK (user_id = auth.uid())', t, t);

    EXECUTE format('DROP POLICY IF EXISTS "%s_update_own" ON public.%I', t, t);
    EXECUTE format('CREATE POLICY "%s_update_own" ON public.%I FOR UPDATE TO authenticated USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid())', t, t);

    EXECUTE format('DROP POLICY IF EXISTS "%s_delete_own" ON public.%I', t, t);
    EXECUTE format('CREATE POLICY "%s_delete_own" ON public.%I FOR DELETE TO authenticated USING (user_id = auth.uid())', t, t);
  END LOOP;
END \$\$;

-- Programs (supports future public templates where user_id IS NULL AND is_public = TRUE)
DROP POLICY IF EXISTS "programs_select_public_or_own" ON public.programs;
CREATE POLICY "programs_select_public_or_own" ON public.programs
  FOR SELECT TO authenticated USING (user_id = auth.uid() OR (user_id IS NULL AND is_public = TRUE));
DROP POLICY IF EXISTS "programs_insert_own" ON public.programs;
CREATE POLICY "programs_insert_own" ON public.programs
  FOR INSERT TO authenticated WITH CHECK (user_id = auth.uid());
DROP POLICY IF EXISTS "programs_update_own" ON public.programs;
CREATE POLICY "programs_update_own" ON public.programs
  FOR UPDATE TO authenticated USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());
DROP POLICY IF EXISTS "programs_delete_own" ON public.programs;
CREATE POLICY "programs_delete_own" ON public.programs
  FOR DELETE TO authenticated USING (user_id = auth.uid());

-- Strictly user-owned tables
DO \$\$
DECLARE
  t TEXT;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'user_exercise_settings',
    'exercise_notes',
    'program_phases',
    'wod_templates',
    'wod_exercise_groups',
    'wod_template_exercises',
    'workout_sessions',
    'workout_sets',
    'bodyweight_entries',
    'daily_tasks',
    'daily_task_completions',
    'user_profiles',
    'challenges',
    'challenge_attempts',
    'challenge_milestones'
  ] LOOP
    EXECUTE format('DROP POLICY IF EXISTS "%s_own_all" ON public.%I', t, t);
    EXECUTE format(
      'CREATE POLICY "%s_own_all" ON public.%I FOR ALL TO authenticated USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid())',
      t, t
    );
  END LOOP;
END \$\$;

-- ── 6. Self-Service Account Deletion RPC (Store-Compliant) ──────────────────
CREATE OR REPLACE FUNCTION public.delete_my_account()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS \$\$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;
  DELETE FROM auth.users WHERE id = auth.uid();
END;
\$\$;

REVOKE ALL ON FUNCTION public.delete_my_account() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.delete_my_account() TO authenticated;
''');

  // ── 7. Seed Global Exercise Catalog (201 exercises + muscles + variations) ──
  b.writeln(
    '-- ── 7. Seed Global Exercise Catalog (${kGlobalExerciseCatalog.length} exercises) ──',
  );
  b.writeln(
    'INSERT INTO public.exercises (sync_id, user_id, name, category, is_timed, tracking_mode, canonical_key) VALUES',
  );

  final keyByName = <String, String>{};
  for (int i = 0; i < kGlobalExerciseCatalog.length; i++) {
    final seed = kGlobalExerciseCatalog[i];
    keyByName[seed.name] = seed.key;
    final syncId = globalExerciseSyncId(seed.key);
    final category = seed.isCardio ? 'Cardio' : 'Other';
    final isTimed = seed.mode == ExerciseTrackingMode.timed ? 'TRUE' : 'FALSE';
    final comma = i < kGlobalExerciseCatalog.length - 1 ? ',' : '';
    b.writeln(
      '  (${_esc(syncId)}, NULL, ${_esc(seed.name)}, ${_esc(category)}, $isTimed, ${_esc(seed.mode.dbValue)}, ${_esc(seed.key)})$comma',
    );
  }
  b.writeln('''
ON CONFLICT (sync_id) DO UPDATE SET
  name = EXCLUDED.name,
  category = EXCLUDED.category,
  is_timed = EXCLUDED.is_timed,
  tracking_mode = EXCLUDED.tracking_mode,
  canonical_key = EXCLUDED.canonical_key,
  updated_at = NOW();
''');

  final muscleRows = <String>[];
  for (final seed in kGlobalExerciseCatalog) {
    if (seed.isCardio || seed.muscles.isEmpty) continue;
    final exSyncId = globalExerciseSyncId(seed.key);
    for (int i = 0; i < seed.muscles.length; i++) {
      final m = seed.muscles[i];
      final roleStr =
          m.role == ExerciseMuscleRole.primary ? 'primary' : 'secondary';
      final mSyncId = globalExerciseMuscleSyncId(seed.key, roleStr, m.muscle);
      muscleRows.add(
        '  (${_esc(mSyncId)}, NULL, ${_esc(exSyncId)}, ${_esc(m.muscle)}, $i, ${_esc(roleStr)}, TRUE)',
      );
    }
  }
  b.writeln(
    'INSERT INTO public.exercise_muscles (sync_id, user_id, exercise_sync_id, muscle, sort_order, role, is_active) VALUES',
  );
  b.writeln(muscleRows.join(',\n'));
  b.writeln('''
ON CONFLICT (sync_id) DO UPDATE SET
  muscle = EXCLUDED.muscle,
  sort_order = EXCLUDED.sort_order,
  role = EXCLUDED.role,
  is_active = EXCLUDED.is_active,
  updated_at = NOW();
''');

  final seenVarPairs = <String>{};
  final varRows = <String>[];
  for (final group in kDefaultExerciseVariationGroups) {
    for (int i = 0; i < group.length; i++) {
      for (int j = i + 1; j < group.length; j++) {
        final keyA = keyByName[group[i]];
        final keyB = keyByName[group[j]];
        if (keyA == null || keyB == null || keyA == keyB) continue;
        final minKey = keyA.compareTo(keyB) <= 0 ? keyA : keyB;
        final maxKey = keyA.compareTo(keyB) <= 0 ? keyB : keyA;
        if (!seenVarPairs.add('$minKey:$maxKey')) continue;
        final vSyncId = globalExerciseVariationSyncId(minKey, maxKey);
        final exASyncId = globalExerciseSyncId(minKey);
        final exBSyncId = globalExerciseSyncId(maxKey);
        varRows.add(
          '  (${_esc(vSyncId)}, NULL, ${_esc(exASyncId)}, ${_esc(exBSyncId)})',
        );
      }
    }
  }
  b.writeln(
    'INSERT INTO public.exercise_variations (sync_id, user_id, exercise_sync_id, variation_exercise_sync_id) VALUES',
  );
  b.writeln(varRows.join(',\n'));
  b.writeln('''
ON CONFLICT (sync_id) DO NOTHING;

COMMIT;
''');

  final outFile = File('supabase/migrations/0001_initial_schema.sql');
  outFile.parent.createSync(recursive: true);
  outFile.writeAsStringSync(b.toString());
  stdout.writeln(
    'Generated ${outFile.path}: ${kGlobalExerciseCatalog.length} exercises, '
    '${muscleRows.length} muscle rows, ${varRows.length} variation links.',
  );
}
