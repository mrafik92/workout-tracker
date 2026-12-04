/// RIR (Reps In Reserve) ↔ RPE (Rate of Perceived Exertion) conversion and
/// shared display helpers.
///
/// RIR = 10 − RPE. The two scales are exact inverses: RPE is "how hard did
/// that feel" (higher = harder, 10 = failure); RIR is "how many more reps
/// could you have done" (lower = harder, 0 = failure).
///
/// Schema v18 added nullable `rir` / `targetRir` columns alongside the
/// existing `rpe` / `targetRpe` columns (kept for one release). New writes
/// dual-write both; reads should prefer `rir` and fall back to converting
/// `rpe`, never converting both (which would be a no-op here, but keeps the
/// intent explicit and guards against future double-conversion bugs).
library;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
/// Converts an RPE value to its RIR equivalent.
double rirFromRpe(double rpe) => 10.0 - rpe;

/// Converts an RIR value to its RPE equivalent.
double rpeFromRir(double rir) => 10.0 - rir;

/// Resolves the effective RIR for a row that may only have the legacy [rpe]
/// populated (pre-v18 data, or a device that hasn't synced [rir] yet).
/// Prefers [rir]; falls back to converting [rpe]. Returns null if both are
/// null.
double? effectiveRir(double? rir, double? rpe) {
  if (rir != null) return rir;
  if (rpe != null) return rirFromRpe(rpe);
  return null;
}

/// The ordered RIR values offered by the picker, hardest → easiest.
/// `null` represents the "None" (not recorded) option.
const List<double?> rirPickerValues = [
  null,
  0.0,
  0.5,
  1.0,
  1.5,
  2.0,
  2.5,
  3.0,
  3.5,
  4.0,
  4.5,
  5.0,
];

/// Per-value microcopy shown under the picker / in tooltips.
///
/// Not `const`: double keys can't use primitive equality in constant
/// collections, so this is a runtime-initialized (but still immutable in
/// practice) map.
final Map<double, String> rirMicrocopy = {
  0.0: 'failure',
  0.5: 'near failure',
  1.0: 'one rep left',
  1.5: '1–2 reps left',
  2.0: 'two reps left',
  2.5: '2–3 reps left',
  3.0: 'moderate',
  3.5: 'comfortable',
  4.0: 'easy',
  4.5: 'very easy',
  5.0: 'very easy',
};

/// Formats an RIR value for display: whole numbers with no decimal, halves
/// with one decimal, and "5+" for values at/above 5.
String fmtRir(double rir) {
  if (rir >= 5.0) return '5+';
  return rir == rir.roundToDouble()
      ? rir.toInt().toString()
      : rir.toStringAsFixed(1);
}

/// Semantics-friendly spoken label, e.g. "1 RIR, one rep left".
String rirSemanticsLabel(double rir) {
  final micro = rirMicrocopy[rir];
  final value = fmtRir(rir);
  return micro == null ? '$value RIR' : '$value RIR, $micro';
}

/// Colour for an effort value, from [AppColors.effortRamp] (lower RIR is
/// harder and therefore "hotter"): 0–0.5 danger, 1–1.5 gold, 2–2.5 accent,
/// 3 dimmed accent, 3.5+ muted.
Color rirColor(double rir, AppColors colors) {
  final ramp = colors.effortRamp;
  if (rir <= 0.5) return ramp[0];
  if (rir <= 1.5) return ramp[1];
  if (rir <= 2.5) return ramp[2];
  if (rir <= 3.0) return ramp[3];
  return ramp[4];
}
