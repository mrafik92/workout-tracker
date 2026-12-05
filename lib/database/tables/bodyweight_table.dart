import 'package:drift/drift.dart';
import 'sync_columns_mixin.dart';

class BodyweightEntries extends Table with SyncColumnsMixin {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get date => dateTime()();
  RealColumn get weightKg => real()();
  TextColumn get notes => text().nullable()();

  /// Fasted weigh-in override (schema v32): null = decide by the fasting
  /// rule (spec §5.2), true/false = the user's call.
  BoolColumn get fastedOverride => boolean().nullable()();
}
