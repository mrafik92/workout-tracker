import 'package:flutter/material.dart';

/// A task icon: the glyph and a short label. Icons are neutral; an
/// [IconTile] draws them in `textMuted` (accent only when active), so there
/// is no per-task colour.
typedef TaskIconDef = ({IconData icon, String label});

const Map<String, TaskIconDef> kTaskIcons = {
  'sun': (icon: Icons.wb_sunny_rounded, label: 'Morning'),
  'moon': (icon: Icons.bedtime_rounded, label: 'Night'),
  'fire': (icon: Icons.local_fire_department_rounded, label: 'Energy'),
  'dumbbell': (icon: Icons.fitness_center, label: 'Workout'),
  'run': (icon: Icons.directions_run, label: 'Cardio'),
  'walk': (icon: Icons.directions_walk_rounded, label: 'Walk'),
  'water': (icon: Icons.water_drop_rounded, label: 'Hydration'),
  'pill': (icon: Icons.medication_rounded, label: 'Medication'),
  'science': (icon: Icons.science_rounded, label: 'Supplement'),
  'food': (icon: Icons.restaurant_rounded, label: 'Nutrition'),
  'scale': (icon: Icons.monitor_weight_rounded, label: 'Weight'),
  'yoga': (icon: Icons.self_improvement, label: 'Yoga'),
  'heart': (icon: Icons.favorite_rounded, label: 'Health'),
  'brain': (icon: Icons.psychology_rounded, label: 'Mental'),
  'spa': (icon: Icons.spa_rounded, label: 'Recovery'),
  'coffee': (icon: Icons.coffee_rounded, label: 'Coffee'),
  'book': (icon: Icons.menu_book_rounded, label: 'Reading'),
  'sleep': (icon: Icons.king_bed_rounded, label: 'Sleep'),
  'timer': (icon: Icons.timer_rounded, label: 'Timer'),
  'star': (icon: Icons.star_rounded, label: 'Goal'),
};

/// Returns the [TaskIconDef] for [key], falling back to a neutral default.
TaskIconDef resolveTaskIcon(String? key) =>
    kTaskIcons[key] ??
    (icon: Icons.check_circle_outline_rounded, label: 'Default');
