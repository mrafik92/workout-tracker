import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/workout_progress.dart';

/// The one owner of the saved in-progress workout (#45).
///
/// Progress lives in SharedPreferences under `workout_progress_<wodTemplateId>`
/// as [WorkoutProgress] JSON. Nothing else should read or write that key.
class WorkoutProgressStore {
  const WorkoutProgressStore._();

  static String keyFor(int wodTemplateId) => 'workout_progress_$wodTemplateId';

  /// Whether a workout has unfinished progress saved.
  static Future<bool> has(int wodTemplateId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey(keyFor(wodTemplateId));
  }

  /// The saved progress, or null when there is none or it can't be read.
  static Future<WorkoutProgress?> load(int wodTemplateId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(keyFor(wodTemplateId));
    if (raw == null) return null;
    try {
      return WorkoutProgress.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (e) {
      // Drop it so the app stops offering to resume something it can't load.
      debugPrint('WorkoutProgressStore: unreadable progress for '
          '$wodTemplateId, discarding it: $e');
      await prefs.remove(keyFor(wodTemplateId));
      return null;
    }
  }

  static Future<void> save(int wodTemplateId, WorkoutProgress progress) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      keyFor(wodTemplateId),
      jsonEncode(progress.toJson()),
    );
  }

  static Future<void> clear(int wodTemplateId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(keyFor(wodTemplateId));
  }
}
