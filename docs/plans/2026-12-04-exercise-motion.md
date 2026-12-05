# Exercise Motion Figures Implementation Plan

**Goal:** Show a looping, code-drawn figure for every catalog exercise in the library, the pickers, the
editor, the exercise history screen and the active session. Let custom exercises borrow a figure or
attach their own picture or GIF. Spec: `docs/specs/2026-12-04-exercise-motion.md`.

**Architecture:** There are four layers.

- **Engine:** pure Dart models.
- **Catalog data:** one file per region.
- **Kit widget:** `MotionFigure`.
- **App glue:** the `ExerciseMedia` resolver, providers and the schema v29 columns.

Screens only use `ExerciseMedia` / `showExerciseMediaSheet`.

**Tech stack:** Flutter `CustomPainter`, Drift (schema v29), Riverpod, and `image_picker`.

---

## File map

| File | Action | Responsibility |
|------|--------|----------------|
| `lib/models/exercise_motion.dart` | New | Skeleton, poses, anchors, IK, props, `ExerciseMotion` |
| `lib/data/motions/*.dart` | New | Shared equipment helpers (`common.dart`) and per-region motion maps |
| `lib/data/exercise_motions.dart` | New | `exerciseMotions`, `motionForKey`, muscle → body-part targets |
| `lib/widgets/ui/motion_figure.dart` | New | `MotionFigure` kit component and painter (exported from `ui.dart`, shown in the gallery) |
| `lib/theme/app_theme.dart` | Modify | `figureFar`, `figureProp`, `figurePropFill` tokens |
| `lib/database/tables/exercises_table.dart`, `app_database.dart` | Modify | v29: `motion_key`, `media_file` (guarded `addColumn`) |
| `lib/database/daos/exercises_dao.dart` | Modify | `getExercise`, `watchExercise`, `setExerciseMedia` |
| `lib/services/exercise_media_store.dart` | New | Copy, resolve and delete attached files |
| `lib/providers/exercise_media_provider.dart`, `exercise_providers.dart` | New / Modify | `exerciseMediaStoreProvider`, `exerciseProvider(id)` |
| `lib/widgets/exercise_media.dart` | New | `ExerciseMedia` (picture → figure → placeholder), `showExerciseMediaSheet` |
| `lib/screens/settings/widgets/exercise_figure_field.dart` | New | Editor's "How it moves" block |
| Library row, picker sheets, editor, history screen, `ExerciseCard` | Modify | Placements |
| `pubspec.yaml`, `ios/Runner/Info.plist` | Modify | `image_picker`, photo-library usage string |
| `tool/motion_preview_test.dart`, `tool/debug_motion_test.dart` | New | Render PNG frames and dump skeletons for visual review (not run by CI) |

## Tasks

- [x] 1. Engine: skeleton, poses, lerp/loops, anchors, IK, props, camera and painter.
- [x] 2. Author all 201 catalog motions by region. Review the contact sheets and fix bad figures.
- [x] 3. `test/exercise_motions_test.dart`: full coverage, finite values, constant bone lengths, nothing
  below the floor, sane layout, and reps return to start.
- [x] 4. Schema v29, DAO and `test/migration_v29_exercise_media_test.dart`.
- [x] 5. Media store, providers, `ExerciseMedia` resolver and big sheet.
- [x] 6. Placements: library row, in-session picker, lift picker, editor field (Moves like / attach /
  remove), history card, active-session card.
- [x] 7. Kit export, debug gallery section, and `test/exercise_media_widget_test.dart`.
- [x] 9. Mannequin style, muscle highlights and the room (see the spec), rope and curve props,
  balance and hinge, and the overlap-based draw order with `test/motion_draw_order_test.dart`.
- [ ] 8. Check on a device: thumbnails scroll smoothly in the library, and the GIF picker works on Android 14+
  and iOS (the photo picker doesn't need a permission prompt on Android 13+).

## Reviewing figures

```sh
MOTION_PREVIEW_DIR=/tmp/motion MOTION_KEYS=bench_press,back_squats MOTION_FRAMES=8 MOTION_STYLE=mannequin \
  flutter test tool/motion_preview_test.dart
KEY=back_squats T=0.5 flutter test tool/debug_motion_test.dart
```

## Testing notes

Figures loop forever, so `pumpAndSettle` never settles while one is animating. Widget tests that show
a figure should wrap the app in `MediaQuery(disableAnimations: true)`, which holds figures still, or
pump fixed durations.
