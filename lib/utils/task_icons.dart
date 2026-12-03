import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

typedef TaskIconDef = ({IconData icon, AppHue hue, String label});

const Map<String, TaskIconDef> kTaskIcons = {
  'sun':      (icon: Icons.wb_sunny_rounded,              hue: AppHue.warning, label: 'Morning'),
  'moon':     (icon: Icons.bedtime_rounded,               hue: AppHue.accentStrong, label: 'Night'),
  'fire':     (icon: Icons.local_fire_department_rounded, hue: AppHue.warning, label: 'Energy'),
  'dumbbell': (icon: Icons.fitness_center,                hue: AppHue.success, label: 'Workout'),
  'run':      (icon: Icons.directions_run,                hue: AppHue.accent, label: 'Cardio'),
  'walk':     (icon: Icons.directions_walk_rounded,       hue: AppHue.success, label: 'Walk'),
  'water':    (icon: Icons.water_drop_rounded,            hue: AppHue.accent, label: 'Hydration'),
  'pill':     (icon: Icons.medication_rounded,            hue: AppHue.danger, label: 'Medication'),
  'science':  (icon: Icons.science_rounded,               hue: AppHue.accent, label: 'Supplement'),
  'food':     (icon: Icons.restaurant_rounded,            hue: AppHue.warning, label: 'Nutrition'),
  'scale':    (icon: Icons.monitor_weight_rounded,        hue: AppHue.success, label: 'Weight'),
  'yoga':     (icon: Icons.self_improvement,              hue: AppHue.accentStrong, label: 'Yoga'),
  'heart':    (icon: Icons.favorite_rounded,              hue: AppHue.danger, label: 'Health'),
  'brain':    (icon: Icons.psychology_rounded,            hue: AppHue.accent, label: 'Mental'),
  'spa':      (icon: Icons.spa_rounded,                   hue: AppHue.success, label: 'Recovery'),
  'coffee':   (icon: Icons.coffee_rounded,                hue: AppHue.neutral, label: 'Coffee'),
  'book':     (icon: Icons.menu_book_rounded,             hue: AppHue.warning, label: 'Reading'),
  'sleep':    (icon: Icons.king_bed_rounded,              hue: AppHue.accentStrong, label: 'Sleep'),
  'timer':    (icon: Icons.timer_rounded,                 hue: AppHue.accent, label: 'Timer'),
  'star':     (icon: Icons.star_rounded,                  hue: AppHue.gold, label: 'Goal'),
};

/// Returns the [TaskIconDef] for [key], falling back to a neutral default.
TaskIconDef resolveTaskIcon(String? key) =>
    kTaskIcons[key] ??
    (icon: Icons.check_circle_outline_rounded, hue: AppHue.neutral, label: 'Default');
