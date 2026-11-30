import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide TableUpdate;

import '../data/global_exercise_catalog.dart';
import '../database/app_database.dart';
import '../utils/sync_ids.dart';
import 'notification_service.dart';
import 'supabase_config.dart';

enum SyncPhase { idle, syncing, synced, pendingOffline, error }

@immutable
class SyncState {
  final SyncPhase phase;
  final DateTime? lastSyncedAt;
  final String? errorMessage;

  const SyncState({
    this.phase = SyncPhase.idle,
    this.lastSyncedAt,
    this.errorMessage,
  });

  SyncState copyWith({
    SyncPhase? phase,
    DateTime? lastSyncedAt,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SyncState(
      phase: phase ?? this.phase,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Abstract remote transport so [SyncService] can be exercised deterministically
/// in unit tests without live network traffic.
abstract class RemoteSyncTransport {
  String? get currentUserId;

  Future<void> upsertRows(
    String table,
    List<Map<String, dynamic>> rows, {
    String onConflict = 'sync_id',
  });

  Future<void> deleteBySyncIds(String table, List<String> syncIds);

  Future<List<Map<String, dynamic>>> fetchUpdatedSince(
    String table,
    DateTime? sinceUtc,
  );
}

class SupabaseSyncTransport implements RemoteSyncTransport {
  const SupabaseSyncTransport();

  SupabaseClient? get _client => SupabaseConfig.clientOrNull;

  @override
  String? get currentUserId => _client?.auth.currentUser?.id;

  @override
  Future<void> upsertRows(
    String table,
    List<Map<String, dynamic>> rows, {
    String onConflict = 'sync_id',
  }) async {
    if (rows.isEmpty) return;
    final client = _client;
    if (client == null) return;
    const chunkSize = 250;
    for (var i = 0; i < rows.length; i += chunkSize) {
      final end = (i + chunkSize < rows.length) ? i + chunkSize : rows.length;
      await client
          .from(table)
          .upsert(rows.sublist(i, end), onConflict: onConflict);
    }
  }

  @override
  Future<void> deleteBySyncIds(String table, List<String> syncIds) async {
    if (syncIds.isEmpty) return;
    final client = _client;
    final uid = currentUserId;
    if (client == null || uid == null) return;
    await client
        .from(table)
        .delete()
        .eq('user_id', uid)
        .inFilter('sync_id', syncIds);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchUpdatedSince(
    String table,
    DateTime? sinceUtc,
  ) async {
    final client = _client;
    if (client == null) return const [];
    var query = client.from(table).select();
    if (sinceUtc != null) {
      query = query.gt('updated_at', sinceUtc.toUtc().toIso8601String());
    }
    final rows = await query.order('updated_at', ascending: true).limit(5000);
    return List<Map<String, dynamic>>.from(rows);
  }
}

/// Foreign-key descriptor mapping a local integer FK column (`exercise_id`)
/// to its remote UUID FK column (`exercise_sync_id`).
class _FkSpec {
  final String localCol;
  final String remoteCol;
  final String parentTable;
  final bool nullable;

  const _FkSpec({
    required this.localCol,
    required this.remoteCol,
    required this.parentTable,
    this.nullable = false,
  });
}

class _TableSyncSpec {
  final String name;
  final List<String> scalarCols;
  final Set<String> boolCols;
  final Set<String> dateCols;
  final List<_FkSpec> fks;
  final String onConflict;

  const _TableSyncSpec({
    required this.name,
    required this.scalarCols,
    this.boolCols = const {},
    this.dateCols = const {},
    this.fks = const [],
    this.onConflict = 'sync_id',
  });
}

/// Parent → child topological order across all 19 synced tables.
const List<_TableSyncSpec> _kTableSpecs = [
  _TableSyncSpec(
    name: 'exercises',
    scalarCols: [
      'name',
      'category',
      'notes',
      'is_timed',
      'tracking_mode',
      'muscle_needs_review',
      'muscle_review_note',
      'archived',
      'canonical_key',
      'deprecated',
    ],
    boolCols: {
      'is_timed',
      'muscle_needs_review',
      'archived',
      'deprecated',
    },
  ),
  _TableSyncSpec(
    name: 'exercise_muscles',
    scalarCols: ['muscle', 'sort_order', 'role', 'is_active'],
    boolCols: {'is_active'},
    fks: [
      _FkSpec(
        localCol: 'exercise_id',
        remoteCol: 'exercise_sync_id',
        parentTable: 'exercises',
      ),
    ],
  ),
  _TableSyncSpec(
    name: 'exercise_variations',
    scalarCols: [],
    fks: [
      _FkSpec(
        localCol: 'exercise_id',
        remoteCol: 'exercise_sync_id',
        parentTable: 'exercises',
      ),
      _FkSpec(
        localCol: 'variation_exercise_id',
        remoteCol: 'variation_exercise_sync_id',
        parentTable: 'exercises',
      ),
    ],
  ),
  _TableSyncSpec(
    name: 'user_exercise_settings',
    scalarCols: ['archived', 'notes', 'muscle_needs_review', 'muscle_review_note'],
    boolCols: {'archived', 'muscle_needs_review'},
    onConflict: 'user_id,exercise_sync_id',
    fks: [
      _FkSpec(
        localCol: 'exercise_id',
        remoteCol: 'exercise_sync_id',
        parentTable: 'exercises',
      ),
    ],
  ),
  _TableSyncSpec(
    name: 'exercise_notes',
    scalarCols: ['note', 'created_at'],
    dateCols: {'created_at'},
    fks: [
      _FkSpec(
        localCol: 'exercise_id',
        remoteCol: 'exercise_sync_id',
        parentTable: 'exercises',
      ),
    ],
  ),
  _TableSyncSpec(
    name: 'programs',
    scalarCols: ['name', 'status', 'notes', 'is_public', 'source_program_sync_id'],
    boolCols: {'is_public'},
  ),
  _TableSyncSpec(
    name: 'program_phases',
    scalarCols: ['phase_number', 'name', 'duration_weeks'],
    fks: [
      _FkSpec(
        localCol: 'program_id',
        remoteCol: 'program_sync_id',
        parentTable: 'programs',
      ),
    ],
  ),
  _TableSyncSpec(
    name: 'wod_templates',
    scalarCols: [
      'wod_number',
      'name',
      'notes',
      'rest_seconds',
      'reminder_days',
      'reminder_hour',
      'reminder_minute',
      'is_archived',
      'sort_order',
    ],
    boolCols: {'is_archived'},
    fks: [
      _FkSpec(
        localCol: 'phase_id',
        remoteCol: 'phase_sync_id',
        parentTable: 'program_phases',
        nullable: true,
      ),
    ],
  ),
  _TableSyncSpec(
    name: 'wod_exercise_groups',
    scalarCols: [
      'sort_order',
      'name',
      'rounds',
      'rest_between_exercises_seconds',
      'rest_between_rounds_seconds',
    ],
    fks: [
      _FkSpec(
        localCol: 'wod_template_id',
        remoteCol: 'wod_template_sync_id',
        parentTable: 'wod_templates',
      ),
    ],
  ),
  _TableSyncSpec(
    name: 'wod_template_exercises',
    scalarCols: [
      'sort_order',
      'target_sets',
      'rep_range_min',
      'rep_range_max',
      'notes',
      'rest_seconds',
      'rest_between_sets_seconds',
      'target_rpe',
      'target_rir',
      'video_url',
    ],
    fks: [
      _FkSpec(
        localCol: 'wod_template_id',
        remoteCol: 'wod_template_sync_id',
        parentTable: 'wod_templates',
      ),
      _FkSpec(
        localCol: 'exercise_id',
        remoteCol: 'exercise_sync_id',
        parentTable: 'exercises',
      ),
      _FkSpec(
        localCol: 'group_id',
        remoteCol: 'group_sync_id',
        parentTable: 'wod_exercise_groups',
        nullable: true,
      ),
    ],
  ),
  _TableSyncSpec(
    name: 'workout_sessions',
    scalarCols: ['date', 'workout_name', 'week_number', 'notes'],
    dateCols: {'date'},
    fks: [
      _FkSpec(
        localCol: 'wod_template_id',
        remoteCol: 'wod_template_sync_id',
        parentTable: 'wod_templates',
        nullable: true,
      ),
    ],
  ),
  _TableSyncSpec(
    name: 'workout_sets',
    scalarCols: [
      'set_number',
      'reps',
      'weight_kg',
      'duration_seconds',
      'rpe',
      'rir',
      'notes',
    ],
    fks: [
      _FkSpec(
        localCol: 'session_id',
        remoteCol: 'session_sync_id',
        parentTable: 'workout_sessions',
      ),
      _FkSpec(
        localCol: 'exercise_id',
        remoteCol: 'exercise_sync_id',
        parentTable: 'exercises',
      ),
    ],
  ),
  _TableSyncSpec(
    name: 'bodyweight_entries',
    scalarCols: ['date', 'weight_kg', 'notes'],
    dateCols: {'date'},
  ),
  _TableSyncSpec(
    name: 'daily_tasks',
    scalarCols: [
      'name',
      'icon_name',
      'dose',
      'timing',
      'reminder_hour',
      'reminder_minute',
      'reminder_days',
      'is_enabled',
      'sort_order',
    ],
    boolCols: {'is_enabled'},
  ),
  _TableSyncSpec(
    name: 'daily_task_completions',
    scalarCols: ['completed_date'],
    dateCols: {'completed_date'},
    fks: [
      _FkSpec(
        localCol: 'task_id',
        remoteCol: 'task_sync_id',
        parentTable: 'daily_tasks',
      ),
    ],
  ),
  _TableSyncSpec(
    name: 'user_profiles',
    scalarCols: [
      'name',
      'gender',
      'age',
      'height_cm',
      'weight_kg',
      'target_weight_kg',
      'fitness_goal',
      'activity_level',
      'weekly_rate_kg',
      'plan_start_date',
      'plan_start_weight_kg',
      'plan_target_date',
      'weigh_in_interval_days',
      'weigh_in_reminders_enabled',
      'weigh_in_last_reminder_at',
    ],
    boolCols: {'weigh_in_reminders_enabled'},
    dateCols: {
      'plan_start_date',
      'plan_target_date',
      'weigh_in_last_reminder_at',
    },
    onConflict: 'user_id',
  ),
  _TableSyncSpec(
    name: 'challenges',
    scalarCols: [
      'target_weight_kg',
      'target_reps',
      'target_duration_seconds',
      'is_completed',
      'completed_at',
      'created_at',
    ],
    boolCols: {'is_completed'},
    dateCols: {'completed_at', 'created_at'},
    fks: [
      _FkSpec(
        localCol: 'exercise_id',
        remoteCol: 'exercise_sync_id',
        parentTable: 'exercises',
      ),
    ],
  ),
  _TableSyncSpec(
    name: 'challenge_attempts',
    scalarCols: ['weight_kg', 'reps', 'duration_seconds', 'date'],
    dateCols: {'date'},
    fks: [
      _FkSpec(
        localCol: 'challenge_id',
        remoteCol: 'challenge_sync_id',
        parentTable: 'challenges',
      ),
    ],
  ),
  _TableSyncSpec(
    name: 'challenge_milestones',
    scalarCols: [
      'target_weight_kg',
      'target_reps',
      'target_duration_seconds',
      'achieved_at',
    ],
    dateCols: {'achieved_at'},
    fks: [
      _FkSpec(
        localCol: 'challenge_id',
        remoteCol: 'challenge_sync_id',
        parentTable: 'challenges',
      ),
    ],
  ),
];

/// Offline-first bidirectional delta sync between local Drift SQLite and
/// Supabase Postgres.
///
/// All app screens and DAOs read/write local SQLite exclusively (`<2 ms`).
/// [SyncService] observes `db.tableUpdates()`, tracks SQLite updates/deletes
/// via lightweight `TEMP TRIGGER`s, and synchronizes in the background only
/// when a user session is active.
class SyncService {
  final AppDatabase db;
  final RemoteSyncTransport transport;
  final void Function(SyncState)? onStateChanged;

  StreamSubscription<Set<TableUpdate>>? _dbSub;
  Timer? _debounceTimer;
  bool _triggersInstalled = false;
  bool _syncing = false;
  bool _applyingRemotePull = false;
  DateTime? _lastAttemptAt;
  SyncState _state = const SyncState();

  SyncService({
    required this.db,
    RemoteSyncTransport? transport,
    this.onStateChanged,
  }) : transport = transport ?? const SupabaseSyncTransport();

  SyncState get state => _state;

  void _emit(SyncState next) {
    _state = next;
    onStateChanged?.call(next);
  }

  /// Installs SQLite update/delete triggers and begins debounced auto-sync on
  /// local DB writes.
  Future<void> attach() async {
    await ensureLocalSyncInfrastructure();
    final prefs = await SharedPreferences.getInstance();
    final uid = transport.currentUserId;
    if (uid != null) {
      final lastIso = prefs.getString(_lastSyncedPrefKey(uid));
      if (lastIso != null) {
        final parsed = DateTime.tryParse(lastIso);
        if (parsed != null) {
          _emit(SyncState(phase: SyncPhase.synced, lastSyncedAt: parsed));
        }
      }
    }

    _dbSub?.cancel();
    _dbSub = db.tableUpdates().listen((_) {
      if (_applyingRemotePull) return;
      if (transport.currentUserId == null) return;
      _scheduleDebouncedSync();
    });
  }

  void dispose() {
    _debounceTimer?.cancel();
    _dbSub?.cancel();
  }

  void _scheduleDebouncedSync() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 2200), () {
      unawaited(syncNow());
    });
  }

  /// Throttled foreground resume sync (runs at most once per 45 seconds).
  Future<void> syncOnResumeIfDue() async {
    if (transport.currentUserId == null) return;
    final now = DateTime.now();
    if (_lastAttemptAt != null &&
        now.difference(_lastAttemptAt!) < const Duration(seconds: 45)) {
      return;
    }
    await syncNow();
  }

  /// Creates the local `_sync_tombstones` table and `TEMP TRIGGER`s so every
  /// DAO update bumps `updated_at` and every DAO delete records a tombstone
  /// without modifying individual DAO methods.
  Future<void> ensureLocalSyncInfrastructure() async {
    if (_triggersInstalled) return;
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS _sync_tombstones (
        table_name TEXT NOT NULL,
        sync_id TEXT NOT NULL,
        deleted_at INTEGER NOT NULL,
        PRIMARY KEY (table_name, sync_id)
      );
    ''');

    for (final spec in _kTableSpecs) {
      final t = spec.name;
      await db.customStatement('''
        CREATE TEMP TRIGGER IF NOT EXISTS trg_sync_touch_$t
        AFTER UPDATE ON $t
        WHEN NEW.updated_at = OLD.updated_at
        BEGIN
          UPDATE $t SET updated_at = CAST(strftime('%s', 'now') AS INTEGER)
          WHERE id = NEW.id;
        END;
      ''');
      await db.customStatement('''
        CREATE TEMP TRIGGER IF NOT EXISTS trg_sync_del_$t
        AFTER DELETE ON $t
        WHEN OLD.user_id IS NOT NULL
        BEGIN
          INSERT OR REPLACE INTO _sync_tombstones (table_name, sync_id, deleted_at)
          VALUES ('$t', OLD.sync_id, CAST(strftime('%s', 'now') AS INTEGER));
        END;
      ''');
    }
    _triggersInstalled = true;
  }

  static String _lastPushedPrefKey(String uid) => 'sync_last_pushed_epoch_$uid';
  static String _lastPulledPrefKey(String uid) => 'sync_last_pulled_iso_$uid';
  static String _lastSyncedPrefKey(String uid) => 'sync_last_synced_iso_$uid';

  static final Set<String> _kGlobalVariationSyncIds = _computeGlobalVarIds();

  static Set<String> _computeGlobalVarIds() {
    final keyByName = {
      for (final s in kGlobalExerciseCatalog) s.name: s.key,
    };
    final ids = <String>{};
    for (final group in kDefaultExerciseVariationGroups) {
      for (var i = 0; i < group.length; i++) {
        for (var j = i + 1; j < group.length; j++) {
          final a = keyByName[group[i]];
          final b = keyByName[group[j]];
          if (a != null && b != null && a != b) {
            ids.add(globalExerciseVariationSyncId(a, b));
          }
        }
      }
    }
    return ids;
  }

  /// Claims any local pre-login user data (`user_id IS NULL`) onto [userId]
  /// while keeping the 201 global catalog rows (`canonical_key IS NOT NULL`)
  /// un-owned (`user_id IS NULL`).
  Future<void> claimLocalDataForUser(String userId) async {
    final nowSec = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;

    // 1. Custom exercises + their muscle assignments
    await db.customStatement(
      'UPDATE exercises SET user_id = ?, updated_at = ? '
      'WHERE user_id IS NULL AND canonical_key IS NULL',
      [userId, nowSec],
    );
    await db.customStatement(
      'UPDATE exercise_muscles SET user_id = ?, updated_at = ? '
      'WHERE user_id IS NULL AND exercise_id IN '
      '(SELECT id FROM exercises WHERE user_id = ?)',
      [userId, nowSec, userId],
    );

    // 2. Copy personal archive / inline-notes on global exercises into user_exercise_settings
    final modifiedGlobals = await db.customSelect(
      "SELECT id, archived, notes, muscle_needs_review, muscle_review_note "
      "FROM exercises WHERE canonical_key IS NOT NULL "
      "AND (archived = 1 OR (notes IS NOT NULL AND notes != ''))",
    ).get();
    for (final row in modifiedGlobals) {
      final exId = row.read<int>('id');
      final existing = await db.customSelect(
        'SELECT id FROM user_exercise_settings WHERE exercise_id = ? LIMIT 1',
        variables: [Variable.withInt(exId)],
      ).getSingleOrNull();
      if (existing == null) {
        await db.customStatement(
          'INSERT INTO user_exercise_settings '
          '(exercise_id, archived, notes, muscle_needs_review, muscle_review_note, sync_id, user_id, updated_at) '
          'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
          [
            exId,
            row.read<int>('archived'),
            row.read<String?>('notes'),
            row.read<int>('muscle_needs_review'),
            row.read<String?>('muscle_review_note'),
            generateUuidV4(),
            userId,
            nowSec,
          ],
        );
      }
    }

    // 3. User-created variation links (anything not in the global seeded set)
    final unownedVars = await db.customSelect(
      'SELECT id, sync_id FROM exercise_variations WHERE user_id IS NULL',
    ).get();
    for (final v in unownedVars) {
      final sid = v.read<String>('sync_id');
      if (!_kGlobalVariationSyncIds.contains(sid)) {
        await db.customStatement(
          'UPDATE exercise_variations SET user_id = ?, updated_at = ? WHERE id = ?',
          [userId, nowSec, v.read<int>('id')],
        );
      }
    }

    // 4. User programs (non-public) & all strictly user-owned tables
    await db.customStatement(
      'UPDATE programs SET user_id = ?, updated_at = ? '
      'WHERE user_id IS NULL AND is_public = 0',
      [userId, nowSec],
    );

    const strictlyOwned = [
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
      'challenge_milestones',
    ];
    for (final table in strictlyOwned) {
      await db.customStatement(
        'UPDATE $table SET user_id = ?, updated_at = ? WHERE user_id IS NULL',
        [userId, nowSec],
      );
    }
  }

  /// Returns `true` if there are unsynced local edits or tombstones waiting to
  /// be uploaded for the active user.
  Future<bool> hasPendingLocalChanges() async {
    final uid = transport.currentUserId;
    if (uid == null) return false;
    await ensureLocalSyncInfrastructure();
    final prefs = await SharedPreferences.getInstance();
    final lastPushedSec = prefs.getInt(_lastPushedPrefKey(uid)) ?? 0;

    final tombCount = await db
        .customSelect('SELECT COUNT(*) AS c FROM _sync_tombstones')
        .getSingle();
    if ((tombCount.read<int?>('c') ?? 0) > 0) return true;

    for (final spec in _kTableSpecs) {
      final row = await db.customSelect(
        'SELECT COUNT(*) AS c FROM ${spec.name} '
        'WHERE (user_id = ? OR (user_id IS NULL AND ? != "")) AND updated_at > ?',
        variables: [
          Variable.withString(uid),
          Variable.withString(spec.name == 'exercises' ||
                  spec.name == 'exercise_muscles' ||
                  spec.name == 'exercise_variations'
              ? ''
              : uid),
          Variable.withInt(lastPushedSec),
        ],
      ).getSingle();
      if ((row.read<int?>('c') ?? 0) > 0) return true;
    }
    return false;
  }

  /// Runs a full claim → push tombstones → push dirty rows → pull remote delta
  /// cycle. Safe to call concurrently (coalesces while already syncing).
  Future<bool> syncNow() async {
    final uid = transport.currentUserId;
    if (uid == null) return false;
    if (_syncing) return false;

    _syncing = true;
    _lastAttemptAt = DateTime.now();
    _emit(_state.copyWith(phase: SyncPhase.syncing, clearError: true));

    try {
      await ensureLocalSyncInfrastructure();
      await claimLocalDataForUser(uid);

      final prefs = await SharedPreferences.getInstance();
      final lastPushedSec = prefs.getInt(_lastPushedPrefKey(uid)) ?? 0;
      final pushCutoffSec =
          (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000) - 1;

      // ── Step A: Push local deletes (child → parent order) ───────────────
      for (final spec in _kTableSpecs.reversed) {
        final tombs = await db.customSelect(
          'SELECT sync_id FROM _sync_tombstones WHERE table_name = ?',
          variables: [Variable.withString(spec.name)],
        ).get();
        if (tombs.isEmpty) continue;
        final ids = tombs.map((r) => r.read<String>('sync_id')).toList();
        await transport.deleteBySyncIds(spec.name, ids);
        await db.customStatement(
          'DELETE FROM _sync_tombstones WHERE table_name = ?',
          [spec.name],
        );
      }

      // ── Step B: Push dirty local rows (parent → child order) ────────────
      final syncIdByLocalId = <String, Map<int, String>>{};
      for (final spec in _kTableSpecs) {
        final idMapRows = await db
            .customSelect('SELECT id, sync_id FROM ${spec.name}')
            .get();
        syncIdByLocalId[spec.name] = {
          for (final r in idMapRows)
            r.read<int>('id'): r.read<String>('sync_id'),
        };

        final dirtyRows = await db.customSelect(
          'SELECT * FROM ${spec.name} WHERE user_id = ? AND updated_at >= ?',
          variables: [
            Variable.withString(uid),
            Variable.withInt(lastPushedSec),
          ],
        ).get();
        if (dirtyRows.isEmpty) continue;

        final payloads = <Map<String, dynamic>>[];
        for (final row in dirtyRows) {
          final data = row.data;
          final map = <String, dynamic>{
            'sync_id': data['sync_id'] as String,
            'user_id': uid,
            'updated_at': _epochToIso(data['updated_at']) ??
                DateTime.now().toUtc().toIso8601String(),
            'deleted_at': _epochToIso(data['deleted_at']),
          };

          var missingParent = false;
          for (final fk in spec.fks) {
            final localFkId = data[fk.localCol] as int?;
            if (localFkId == null) {
              if (!fk.nullable) {
                missingParent = true;
                break;
              }
              map[fk.remoteCol] = null;
            } else {
              final parentSyncId = syncIdByLocalId[fk.parentTable]?[localFkId];
              if (parentSyncId == null) {
                if (!fk.nullable) {
                  missingParent = true;
                  break;
                }
                map[fk.remoteCol] = null;
              } else {
                map[fk.remoteCol] = parentSyncId;
              }
            }
          }
          if (missingParent) continue;

          for (final col in spec.scalarCols) {
            final raw = data[col];
            if (spec.boolCols.contains(col)) {
              map[col] = raw == null ? null : (raw == 1 || raw == true);
            } else if (spec.dateCols.contains(col)) {
              map[col] = _epochToIso(raw);
            } else {
              map[col] = raw;
            }
          }
          payloads.add(map);
        }

        if (payloads.isNotEmpty) {
          await transport.upsertRows(
            spec.name,
            payloads,
            onConflict: spec.onConflict,
          );
        }
      }
      await prefs.setInt(_lastPushedPrefKey(uid), pushCutoffSec);

      // ── Step C: Pull remote delta (parent → child order) ────────────────
      final lastPulledStr = prefs.getString(_lastPulledPrefKey(uid));
      final lastPulledUtc =
          lastPulledStr != null ? DateTime.tryParse(lastPulledStr) : null;
      var maxPulledUtc = lastPulledUtc;
      final touchedTables = <TableInfo<Table, Object?>>{};

      _applyingRemotePull = true;
      try {
        final localIdBySyncId = <String, Map<String, int>>{};
        for (final spec in _kTableSpecs) {
          final existing = await db
              .customSelect('SELECT id, sync_id FROM ${spec.name}')
              .get();
          localIdBySyncId[spec.name] = {
            for (final r in existing)
              r.read<String>('sync_id'): r.read<int>('id'),
          };

          final remoteRows =
              await transport.fetchUpdatedSince(spec.name, lastPulledUtc);
          if (remoteRows.isEmpty) continue;

          for (final r in remoteRows) {
            final syncId = r['sync_id'] as String?;
            if (syncId == null) continue;

            final remoteUpdatedIso = r['updated_at'] as String?;
            final remoteUpdatedUtc = remoteUpdatedIso != null
                ? DateTime.tryParse(remoteUpdatedIso)?.toUtc()
                : null;
            if (remoteUpdatedUtc != null &&
                (maxPulledUtc == null ||
                    remoteUpdatedUtc.isAfter(maxPulledUtc))) {
              maxPulledUtc = remoteUpdatedUtc;
            }

            // Soft-deleted remotely → delete locally
            if (r['deleted_at'] != null) {
              final existingId = localIdBySyncId[spec.name]?[syncId];
              if (existingId != null) {
                await db.customStatement(
                  'DELETE FROM ${spec.name} WHERE id = ?',
                  [existingId],
                );
                await db.customStatement(
                  'DELETE FROM _sync_tombstones WHERE table_name = ? AND sync_id = ?',
                  [spec.name, syncId],
                );
                localIdBySyncId[spec.name]?.remove(syncId);
                _markTableTouched(spec.name, touchedTables);
              }
              continue;
            }

            // Resolve parent FKs
            final fkValues = <String, int?>{};
            var skipMissingFk = false;
            for (final fk in spec.fks) {
              final remoteFkUuid = r[fk.remoteCol] as String?;
              if (remoteFkUuid == null) {
                if (!fk.nullable) {
                  skipMissingFk = true;
                  break;
                }
                fkValues[fk.localCol] = null;
              } else {
                final parentLocalId =
                    localIdBySyncId[fk.parentTable]?[remoteFkUuid];
                if (parentLocalId == null) {
                  if (!fk.nullable) {
                    skipMissingFk = true;
                    break;
                  }
                  fkValues[fk.localCol] = null;
                } else {
                  fkValues[fk.localCol] = parentLocalId;
                }
              }
            }
            if (skipMissingFk) continue;

            // Special handling for single-row user_profiles table
            int? targetLocalId = localIdBySyncId[spec.name]?[syncId];
            if (targetLocalId == null && spec.name == 'user_profiles') {
              final singleProfile = await db
                  .customSelect('SELECT id FROM user_profiles LIMIT 1')
                  .getSingleOrNull();
              targetLocalId = singleProfile?.read<int>('id');
            }
            // Match global catalog exercise by canonical_key if present locally
            if (targetLocalId == null &&
                spec.name == 'exercises' &&
                r['canonical_key'] != null) {
              final byKey = await db.customSelect(
                'SELECT id FROM exercises WHERE canonical_key = ? LIMIT 1',
                variables: [Variable.withString(r['canonical_key'] as String)],
              ).getSingleOrNull();
              targetLocalId = byKey?.read<int>('id');
            }

            final cols = <String>[
              'sync_id',
              'user_id',
              'updated_at',
              'deleted_at',
              ...fkValues.keys,
              ...spec.scalarCols,
            ];
            final vals = <Object?>[
              syncId,
              r['user_id'],
              _isoToEpoch(remoteUpdatedIso) ??
                  (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000),
              null,
              ...fkValues.values,
              for (final col in spec.scalarCols)
                _remoteScalarToSqlite(col, r[col], spec),
            ];

            if (targetLocalId != null) {
              // Last-Write-Wins check: only overwrite if remote >= local updated_at
              final cur = await db.customSelect(
                'SELECT updated_at FROM ${spec.name} WHERE id = ?',
                variables: [Variable.withInt(targetLocalId)],
              ).getSingleOrNull();
              final localUpdatedSec = cur?.read<int?>('updated_at') ?? 0;
              final remoteSec = (vals[2] as int?) ?? 0;
              if (remoteSec >= localUpdatedSec) {
                final assignments = cols.map((c) => '$c = ?').join(', ');
                await db.customStatement(
                  'UPDATE ${spec.name} SET $assignments WHERE id = ?',
                  [...vals, targetLocalId],
                );
                localIdBySyncId[spec.name]![syncId] = targetLocalId;
                _markTableTouched(spec.name, touchedTables);
              }
            } else {
              final placeholders = List.filled(cols.length, '?').join(', ');
              await db.customStatement(
                'INSERT OR IGNORE INTO ${spec.name} (${cols.join(', ')}) '
                'VALUES ($placeholders)',
                vals,
              );
              final inserted = await db.customSelect(
                'SELECT id FROM ${spec.name} WHERE sync_id = ? LIMIT 1',
                variables: [Variable.withString(syncId)],
              ).getSingleOrNull();
              if (inserted != null) {
                localIdBySyncId[spec.name]![syncId] = inserted.read<int>('id');
              }
              _markTableTouched(spec.name, touchedTables);
            }

            // Apply personal user_exercise_settings onto local exercises row for seamless UI reads
            if (spec.name == 'user_exercise_settings') {
              final exId = fkValues['exercise_id'];
              if (exId != null) {
                await db.customStatement(
                  'UPDATE exercises SET archived = ?, notes = ? WHERE id = ?',
                  [
                    _remoteScalarToSqlite('archived', r['archived'], spec),
                    r['notes'],
                    exId,
                  ],
                );
                touchedTables.add(db.exercises);
              }
            }
          }
        }
      } finally {
        _applyingRemotePull = false;
      }

      if (touchedTables.isNotEmpty) {
        db.notifyUpdates({
          for (final t in touchedTables)
            TableUpdate.onTable(t, kind: UpdateKind.update),
        });
        if (touchedTables.contains(db.dailyTasks) ||
            touchedTables.contains(db.wodTemplates)) {
          try {
            final tasks = await db.dailyTasksDao.getAllTasks();
            final flash = await db.programsDao.getFlashWorkouts();
            await NotificationService.rescheduleAllSavedReminders(
              tasks: tasks,
              flashWorkouts: flash,
            );
          } catch (_) {}
        }
      }

      final syncedAt = DateTime.now().toUtc();
      if (maxPulledUtc != null) {
        await prefs.setString(
          _lastPulledPrefKey(uid),
          maxPulledUtc.toIso8601String(),
        );
      }
      await prefs.setString(_lastSyncedPrefKey(uid), syncedAt.toIso8601String());
      _emit(SyncState(phase: SyncPhase.synced, lastSyncedAt: syncedAt));
      return true;
    } catch (e) {
      debugPrint('SyncService.syncNow error (will retry when online): $e');
      _emit(
        _state.copyWith(
          phase: SyncPhase.pendingOffline,
          errorMessage: e.toString(),
        ),
      );
      return false;
    } finally {
      _syncing = false;
    }
  }

  /// Wipes user-owned local rows on sign-out so another user signing in on the
  /// same device never sees previous user data, while preserving the 201 global
  /// catalog exercises.
  Future<void> clearLocalUserDataOnSignOut() async {
    await ensureLocalSyncInfrastructure();
    _applyingRemotePull = true;
    try {
      // Cancel all scheduled reminders before wiping local user rows
      final tasks = await db.dailyTasksDao.getAllTasks();
      for (final t in tasks) {
        await NotificationService.cancelRecurringReminder(t.id);
      }
      final flash = await db.programsDao.getFlashWorkouts();
      for (final w in flash) {
        await NotificationService.cancelFlashWorkoutReminder(w.id);
      }
      await NotificationService.cancelWeighInReminder();

      for (final spec in _kTableSpecs.reversed) {
        final t = spec.name;
        if (t == 'exercises') {
          await db.customStatement(
            'DELETE FROM exercises WHERE canonical_key IS NULL',
          );
          await db.customStatement(
            'UPDATE exercises SET archived = 0, notes = NULL '
            'WHERE canonical_key IS NOT NULL',
          );
        } else if (t == 'exercise_muscles' || t == 'exercise_variations') {
          await db.customStatement('DELETE FROM $t WHERE user_id IS NOT NULL');
        } else if (t == 'programs') {
          await db.customStatement('DELETE FROM programs WHERE is_public = 0');
        } else {
          await db.customStatement('DELETE FROM $t');
        }
      }
      await db.customStatement('DELETE FROM _sync_tombstones');
    } finally {
      _applyingRemotePull = false;
    }

    db.notifyUpdates({
      for (final t in db.allTables)
        TableUpdate.onTable(t, kind: UpdateKind.delete),
    });
    _emit(const SyncState(phase: SyncPhase.idle));
  }

  void _markTableTouched(
    String name,
    Set<TableInfo<Table, Object?>> touchedTables,
  ) {
    for (final t in db.allTables) {
      if (t.actualTableName == name) {
        touchedTables.add(t);
        break;
      }
    }
  }

  static String? _epochToIso(Object? raw) {
    if (raw == null) return null;
    if (raw is int) {
      return DateTime.fromMillisecondsSinceEpoch(raw * 1000, isUtc: true)
          .toIso8601String();
    }
    if (raw is String) return raw;
    return null;
  }

  static int? _isoToEpoch(String? iso) {
    if (iso == null || iso.isEmpty) return null;
    final parsed = DateTime.tryParse(iso)?.toUtc();
    if (parsed == null) return null;
    return parsed.millisecondsSinceEpoch ~/ 1000;
  }

  static Object? _remoteScalarToSqlite(
    String col,
    Object? val,
    _TableSyncSpec spec,
  ) {
    if (val == null) return null;
    if (spec.boolCols.contains(col)) {
      if (val is bool) return val ? 1 : 0;
      if (val is int) return val;
    }
    if (spec.dateCols.contains(col)) {
      if (val is String) return _isoToEpoch(val);
      if (val is int) return val;
    }
    return val;
  }
}
