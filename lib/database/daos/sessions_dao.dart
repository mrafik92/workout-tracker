import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/sessions_table.dart';
import '../tables/wod_templates_table.dart';
import '../tables/program_phases_table.dart';
import '../../models/fasting.dart';
import '../../utils/fasting_calculations.dart' show kFastedVsFedWindowDays;

part 'sessions_dao.g.dart';

class SessionWithProgram {
  final WorkoutSession session;
  final String? programName;
  const SessionWithProgram({required this.session, this.programName});
}

@DriftAccessor(tables: [WorkoutSessions, WodTemplates, ProgramPhases])
class SessionsDao extends DatabaseAccessor<AppDatabase>
    with _$SessionsDaoMixin {
  SessionsDao(super.db);

  Stream<List<WorkoutSession>> watchRecentSessions({int limit = 20}) =>
      (select(workoutSessions)
            ..orderBy([(s) =>
                OrderingTerm(expression: s.date, mode: OrderingMode.desc)])
            ..limit(limit))
          .watch();

  Future<List<WorkoutSession>> getAllSessions() =>
      (select(workoutSessions)
            ..orderBy([
              (s) => OrderingTerm(expression: s.date, mode: OrderingMode.desc),
              (s) => OrderingTerm(expression: s.id, mode: OrderingMode.desc),
            ]))
          .get();

  Future<int> insertSession(WorkoutSessionsCompanion entry) =>
      into(workoutSessions).insert(entry);

  /// Saves a finished workout: the session row and every set from
  /// [buildSets] (given the new session id) in one transaction, so a failure
  /// part-way leaves nothing behind (#38). Returns the new session id.
  Future<int> saveCompletedSession(
    WorkoutSessionsCompanion session,
    Iterable<WorkoutSetsCompanion> Function(int sessionId) buildSets,
  ) {
    return transaction(() async {
      final sessionId = await into(workoutSessions).insert(session);
      for (final set in buildSets(sessionId)) {
        await into(attachedDatabase.workoutSets).insert(set);
      }
      return sessionId;
    });
  }

  Future<void> updateSession(WorkoutSessionsCompanion entry) =>
      (update(workoutSessions)..where((s) => s.id.equals(entry.id.value)))
          .write(entry.copyWith(updatedAt: Value(DateTime.now().toUtc())));

  Future<void> deleteSession(int sessionId) =>
      (delete(workoutSessions)..where((s) => s.id.equals(sessionId))).go();

  // ── Program-linked session queries ────────────────────────────────────────

  /// Most recent session belonging to a program (any WOD, any phase)
  Future<WorkoutSession?> getLastSessionForProgram(int programId) async {
    final query = select(workoutSessions).join([
      innerJoin(wodTemplates,
          wodTemplates.id.equalsExp(workoutSessions.wodTemplateId)),
      innerJoin(programPhases,
          programPhases.id.equalsExp(wodTemplates.phaseId)),
    ]);
    query
      ..where(programPhases.programId.equals(programId))
      ..orderBy([
        OrderingTerm(
            expression: workoutSessions.date, mode: OrderingMode.desc)
      ])
      ..limit(1);

    final result = await query.getSingleOrNull();
    return result?.readTable(workoutSessions);
  }

  /// Earliest session for a program — used to derive the program start date
  Future<WorkoutSession?> getFirstSessionForProgram(int programId) async {
    final query = select(workoutSessions).join([
      innerJoin(wodTemplates,
          wodTemplates.id.equalsExp(workoutSessions.wodTemplateId)),
      innerJoin(programPhases,
          programPhases.id.equalsExp(wodTemplates.phaseId)),
    ]);
    query
      ..where(programPhases.programId.equals(programId))
      ..orderBy([OrderingTerm(expression: workoutSessions.date)])
      ..limit(1);

    final result = await query.getSingleOrNull();
    return result?.readTable(workoutSessions);
  }

  /// All sessions for a program, oldest first — used for streak calculation
  Future<List<WorkoutSession>> getSessionsForProgram(int programId) async {
    final query = select(workoutSessions).join([
      innerJoin(wodTemplates,
          wodTemplates.id.equalsExp(workoutSessions.wodTemplateId)),
      innerJoin(programPhases,
          programPhases.id.equalsExp(wodTemplates.phaseId)),
    ]);
    query
      ..where(programPhases.programId.equals(programId))
      ..orderBy([OrderingTerm(expression: workoutSessions.date)]);

    final results = await query.get();
    return results.map((r) => r.readTable(workoutSessions)).toList();
  }

  /// Number of distinct WODs completed in a given week for a program
  Future<int> getCompletedWodCountInWeek(
      int programId, int weekNumber) async {
    final query = select(workoutSessions).join([
      innerJoin(wodTemplates,
          wodTemplates.id.equalsExp(workoutSessions.wodTemplateId)),
      innerJoin(programPhases,
          programPhases.id.equalsExp(wodTemplates.phaseId)),
    ]);
    query
      ..where(programPhases.programId.equals(programId))
      ..where(workoutSessions.weekNumber.equals(weekNumber));

    final results = await query.get();
    return results.length;
  }

  Future<void> clearAllSessions() => delete(workoutSessions).go();

  /// Total session count ever — used for points score.
  Future<int> getTotalSessionCount() =>
      select(workoutSessions).get().then((l) => l.length);

  /// Number of weeks (by weekNumber) where the user completed all [wodsPerWeek]
  /// WODs for [programId]. Used for the +10 bonus in the score.
  Future<int> getCompletedWeekCountForProgram(
      int programId, int wodsPerWeek) async {
    final query = select(workoutSessions).join([
      innerJoin(wodTemplates,
          wodTemplates.id.equalsExp(workoutSessions.wodTemplateId)),
      innerJoin(programPhases,
          programPhases.id.equalsExp(wodTemplates.phaseId)),
    ]);
    query.where(programPhases.programId.equals(programId));
    final results = await query.get();

    final Map<int, int> perWeek = {};
    for (final row in results) {
      final wn = row.readTable(workoutSessions).weekNumber;
      if (wn != null) perWeek[wn] = (perWeek[wn] ?? 0) + 1;
    }
    return perWeek.values.where((c) => c >= wodsPerWeek).length;
  }

  /// Sessions joined with their program name — used by the history screen.
  Stream<List<SessionWithProgram>> watchSessionsWithProgram({int limit = 200}) {
    final query = (select(workoutSessions)
          ..orderBy([(t) =>
              OrderingTerm(expression: t.date, mode: OrderingMode.desc)])
          ..limit(limit))
        .join([
      leftOuterJoin(
          wodTemplates, wodTemplates.id.equalsExp(workoutSessions.wodTemplateId),
          useColumns: false),
      leftOuterJoin(
          programPhases, programPhases.id.equalsExp(wodTemplates.phaseId),
          useColumns: false),
      leftOuterJoin(
          programs, programs.id.equalsExp(programPhases.programId),
          useColumns: false),
    ]);

    return query.watch().map((rows) => rows.map((row) {
          return SessionWithProgram(
            session: row.readTable(workoutSessions),
            programName: row.readTableOrNull(programs)?.name,
          );
        }).toList());
  }

  /// Fasted vs fed (fasting spec §5.4): every session of a workout template
  /// in the last [days] days before [now], with its `fastedMinutes` and its
  /// volume. Volume is the History / Finish definition, `SUM(weight_kg *
  /// reps)` over the session's sets (see `SetsDao.getAllSessionStats`).
  /// Sessions without a template are left out; a session with no sets has
  /// volume 0.
  Future<List<SessionVolumeSample>> fastedVsFedVolume({
    int days = kFastedVsFedWindowDays,
    DateTime? now,
  }) async {
    final end = now ?? DateTime.now();
    final from = DateTime(
      end.year,
      end.month,
      end.day - days,
      end.hour,
      end.minute,
      end.second,
    );
    final rows = await customSelect(
      'SELECT s.wod_template_id AS template_id, s.date AS date, '
      '  s.fasted_minutes AS fasted_minutes, '
      '  COALESCE(SUM(ws.weight_kg * ws.reps), 0.0) AS volume '
      'FROM workout_sessions s '
      'LEFT JOIN workout_sets ws ON ws.session_id = s.id '
      'WHERE s.wod_template_id IS NOT NULL AND s.date >= ? AND s.date <= ? '
      'GROUP BY s.id '
      'ORDER BY s.date',
      variables: [Variable<DateTime>(from), Variable<DateTime>(end)],
      readsFrom: {workoutSessions, attachedDatabase.workoutSets},
    ).get();
    return [
      for (final r in rows)
        SessionVolumeSample(
          templateId: r.read<int>('template_id'),
          date: r.read<DateTime>('date'),
          volume: r.read<double>('volume'),
          fastedMinutes: r.read<int?>('fasted_minutes'),
        ),
    ];
  }

  /// Most recent session that used any WOD belonging to [phaseId].
  /// Simpler join path than getLastSessionForProgram — used for WOD rotation.
  Future<WorkoutSession?> getLastSessionForPhase(int phaseId) async {
    final query = select(workoutSessions).join([
      innerJoin(
          wodTemplates, wodTemplates.id.equalsExp(workoutSessions.wodTemplateId)),
    ]);
    query
      ..where(wodTemplates.phaseId.equals(phaseId))
      ..orderBy([
        OrderingTerm(expression: workoutSessions.date, mode: OrderingMode.desc),
      ])
      ..limit(1);
    final result = await query.getSingleOrNull();
    return result?.readTable(workoutSessions);
  }

  /// Number of sessions that used any WOD belonging to [phaseId].
  /// Used for session-count-based week calculation.
  Future<int> getSessionCountForPhase(int phaseId) async {
    final query = select(workoutSessions).join([
      innerJoin(
          wodTemplates, wodTemplates.id.equalsExp(workoutSessions.wodTemplateId)),
    ]);
    query.where(wodTemplates.phaseId.equals(phaseId));
    final results = await query.get();
    return results.length;
  }

  /// Sessions for a specific WOD template (for progressive overload reference)
  Future<List<WorkoutSession>> getSessionsForWodTemplate(
          int wodTemplateId) =>
      (select(workoutSessions)
            ..where((s) => s.wodTemplateId.equals(wodTemplateId))
            ..orderBy([(s) =>
                OrderingTerm(expression: s.date, mode: OrderingMode.desc)]))
          .get();

  /// Stream of 7 booleans — one per day, index 0 = 6 days ago, index 6 = today.
  /// Reacts whenever a session for [wodTemplateId] changes.
  Stream<List<bool>> watchLast7DaysForWodTemplate(int wodTemplateId) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = today.subtract(const Duration(days: 6));
    return (select(workoutSessions)
          ..where((s) =>
              s.wodTemplateId.equals(wodTemplateId) &
              s.date.isBiggerOrEqualValue(start)))
        .watch()
        .map((sessions) {
      final completedDays = sessions
          .map((s) => DateTime(s.date.year, s.date.month, s.date.day))
          .toSet();
      return List.generate(7, (i) {
        final day = today.subtract(Duration(days: 6 - i));
        return completedDays.contains(day);
      });
    });
  }

  /// (completed, outOf) days over the last [days] calendar days for [wodTemplateId].
  Future<(int, int)> getConsistencyForWodTemplate(int wodTemplateId,
      {int days = 30}) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = today.subtract(Duration(days: days - 1));
    final sessions = await (select(workoutSessions)
          ..where((s) =>
              s.wodTemplateId.equals(wodTemplateId) &
              s.date.isBiggerOrEqualValue(start)))
        .get();
    final uniqueDays = sessions
        .map((s) => DateTime(s.date.year, s.date.month, s.date.day))
        .toSet()
        .length;
    return (uniqueDays, days);
  }
}
