import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/fasting.dart';
import '../services/feature_flags.dart';
import '../utils/fasting_calculations.dart';
import 'data_changes_provider.dart';
import 'database_provider.dart';

/// Fasting in the training record (fasting spec §5.4, ticket F7): the
/// fasted-vs-fed comparison and the "Fasted 16 h" wording shared by the
/// Ready stage, History rows and the session detail.

/// Fasted vs fed over the last [kFastedVsFedWindowDays] days: per workout
/// template with at least two fasted and two fed sessions, the ratio of
/// average volume, averaged. Null while the fasting flag is off.
final fastedVsFedProvider = FutureProvider<FastedVsFed?>((ref) async {
  if (!ref.watch(featureEnabledProvider(AppFeature.fasting))) return null;
  ref.refreshOn(const [DataScope.sessions]);
  final now = DateTime.now();
  final samples = await ref
      .watch(databaseProvider)
      .sessionsDao
      .fastedVsFedVolume(now: now);
  return FastingCalculations.fastedVsFed(samples, now);
});

/// How long a session's fast had run: "16 h" (whole hours, rounded down),
/// or "45 min" under an hour.
String fastedDurationText(int minutes) {
  final m = minutes < 0 ? 0 : minutes;
  return m < 60 ? '$m min' : '${m ~/ 60} h';
}

/// The metadata item for a fasted session: "Fasted 16 h".
String fastedLabel(int minutes) => 'Fasted ${fastedDurationText(minutes)}';

/// The fasted-vs-fed change as a signed whole percentage: "−4 %", "+3 %",
/// "0 %" (a true minus sign, a space before the percent sign).
String fastedVolumeChangeText(double change) {
  final pct = (change * 100).round();
  if (pct == 0) return '0 %';
  return pct < 0 ? '−${-pct} %' : '+$pct %';
}
