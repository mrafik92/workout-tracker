# Exercise motion figures

**Date:** 2026-12-04 · **Branch:** `feat/exercise-motion` · **Schema:** v29

## Problem

The user asked for an animated picture for every exercise, so it's clear how each lift is done. Stock GIF
libraries come with licences, a download size and a look that clashes with the flat UI (see
`docs/specs/2026-12-03-ui-rework-design.md`). Of the three options we compared (stock GIFs, a hosted
media service, and figures we draw ourselves), the user chose to **draw our own figures in code**
(option C).

## Decisions

- **Drawn, not bundled media.** Each catalog exercise gets an `ExerciseMotion`: two or more key
  poses of a 3D stick skeleton plus its equipment, played on a loop by a `CustomPainter`. That adds
  no assets, keeps the APK small, works offline and in both themes, and scales to any size.
- **Every catalog key has a figure.** `lib/data/exercise_motions.dart` maps all 201 canonical keys,
  and `test/exercise_motions_test.dart` enforces this.
- **Colour has a meaning.** Near-side limbs use `text`, far-side limbs `figureFar`, and the limbs
  driving the target muscles `accent` (or `accentDim` on the far side). The target is derived from the
  catalog's primary muscles (`kMuscleBodyPart`), so it never drifts from the muscle data.
  Equipment uses `figureProp` / `figurePropFill`. There are no other colours, glows or gradients.
- **Reduced motion is respected.** With `MediaQuery.disableAnimations`, or `animate: false`, the
  figure holds a still at the hardest point of the rep (`stillPhase`).
- **Custom exercises** choose what they show (schema v29, two nullable columns on `exercises`):
  - `motion_key`: "Moves like", which borrows a catalog exercise's figure.
  - `media_file`: a picture or GIF the user attached. Only the file name is stored. The file lives in
    `<app documents>/exercise_media/` and is device-local (not synced). It's named
    `<syncId>-<millis><ext>`, so a replacement never shows a cached copy.
- **Resolution order** (`ExerciseMedia`): attached picture, then the drawn figure for
  `motion_key ?? canonical_key`, then a quiet placeholder icon. A missing or broken file falls back
  to the figure.

## Placements

| Where | What |
|-------|------|
| Exercise library rows (Hub → Exercise library) | 44 px still thumbnail in the `ListRow` leading slot |
| In-session exercise picker, lift picker | Same still thumbnail |
| Library editor sheet | "How it moves" field: a 168 px looping preview. Custom exercises also get "Moves like", "Attach picture or GIF" / "Replace picture", and "Remove picture" (asks first) |
| Exercise history screen (Progress → a lift) | A card with a 200 px looping figure. Tap opens the full-width sheet |
| Active-session `ExerciseCard` | A 44 px figure beside the title. It animates only on the current exercise. Tap opens the full-width sheet |

Circuit cards don't show a figure yet.

## Engine (summary)

`lib/models/exercise_motion.dart`:

- **Skeleton.** Segments are set by a sagittal angle `a` (0 forward, 90 down) and a splay `s`
  toward the limb's own side. World axes are x forward, y up, z right.
- **Pose.** A pose sets torso, lean, twist, neck, shrug, four limbs, feet, yaw and roll.
  `Pose.lerp` blends between poses.
- **Anchors** pin a joint (feet, pelvis, hands, toes, …) to a world point, so the figure moves
  around a fixed contact.
- **Two-bone IK** (`Reach`) puts hands or feet on a bar, the floor or a handle.
- **Loops.** `rep` goes out and back with an ease and a hold, `cycle` goes round, and `hold` is
  static.
- **Props** are floor, box, beam, barbell, dumbbell, disc, cable, line, wheel, rope (a cable
  rope through both fists) and curve (a time-aware polyline: a jump rope, battle ropes).
- **Balance** shifts the body so its centre of mass, or the load, sits over midfoot; a shin-locked
  hinge keeps the knees fixed for good mornings.

`lib/widgets/ui/motion_figure.dart` holds the kit component (`MotionFigure`). It projects with an
orthographic camera (`view` yaw, `tilt`) and fits the bounds of the whole loop into the square.

## Mannequin style (added during review)

On-device review found the stick figure too crude, so `FigureStyle.mannequin` is the default and
the stick figure remains as `FigureStyle.stick`.

- **Body.** Tapered capsules for the limbs, a pelvis block and a rib cage built from elliptical
  rings, deltoid caps, hand paddles and feet. The far side uses `figureFar`.
- **Muscles.** The catalog's primary muscles show in the accent and secondary ones dimmer, clipped
  to the part they sit on and only on the faces turned to the camera.
- **Room.** At 96 px and up, a wall with panel joints, a floor band with seams, a skirting strip
  and a contact shadow, all from `figure*` theme tokens. List thumbnails stay plain.
- **Draw order.** Parts are not sorted by the depth of their middles. That made a near arm raised
  forward, or a near thigh in a squat, drop behind the chest mid-rep. Each pair that overlaps on
  screen is compared where it overlaps instead. A limb against the torso is judged by which side
  of the body it is on. Parts along one arm or leg keep a fixed order. A gripped bar sits under
  the near hand and over the far one. Contradictions are settled by keeping the surest
  constraints. The near side is fixed per exercise, so colours never swap.
  `test/motion_draw_order_test.dart` guards this.

## Out of scope

- Syncing attached pictures (they're device-local, like the rest of the app before Supabase).
- Figures for circuit cards and the flash-workout list.
- Letting catalog exercises override their figure.
