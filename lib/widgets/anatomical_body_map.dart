import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../models/weekly_muscle_volume.dart';
import '../theme/app_theme.dart';
import 'anatomical_body_map_data.dart';
import 'volume_status_pill.dart';

/// Parses an SVG path string containing `M`, `C`, and `Z` commands into a [ui.Path].
ui.Path parseAnatomicalSvgPath(String d) {
  final path = ui.Path();
  final tokens = RegExp(r'[MCZ]|[-+]?\d*\.?\d+').allMatches(d);
  String cmd = '';
  final nums = <double>[];

  void flush() {
    if (cmd == 'M' && nums.length >= 2) {
      path.moveTo(nums[0], nums[1]);
    } else if (cmd == 'C') {
      for (int i = 0; i + 5 < nums.length; i += 6) {
        path.cubicTo(
          nums[i],
          nums[i + 1],
          nums[i + 2],
          nums[i + 3],
          nums[i + 4],
          nums[i + 5],
        );
      }
    }
    nums.clear();
  }

  for (final m in tokens) {
    final t = m.group(0)!;
    if (t == 'M' || t == 'C') {
      flush();
      cmd = t;
    } else if (t == 'Z') {
      flush();
      path.close();
      cmd = '';
    } else {
      final v = double.tryParse(t);
      if (v != null) nums.add(v);
    }
  }
  flush();
  return path;
}

class _ParsedMuscleShape {
  final String id;
  final String muscle;
  final ui.Path path;
  const _ParsedMuscleShape({
    required this.id,
    required this.muscle,
    required this.path,
  });
}

class _CachedAnatomicalGeometry {
  static final ui.Path frontOutline = parseAnatomicalSvgPath(
    kAnatomicalFrontOutline,
  );
  static final ui.Path backOutline = parseAnatomicalSvgPath(
    kAnatomicalBackOutline,
  );

  static final List<_ParsedMuscleShape> frontMuscles = [
    for (final r in kAnatomicalFrontMuscles)
      _ParsedMuscleShape(
        id: r.id,
        muscle: r.muscle,
        path: parseAnatomicalSvgPath(r.d),
      ),
  ];

  static final List<_ParsedMuscleShape> backMuscles = [
    for (final r in kAnatomicalBackMuscles)
      _ParsedMuscleShape(
        id: r.id,
        muscle: r.muscle,
        path: parseAnatomicalSvgPath(r.d),
      ),
  ];
}

/// How one muscle is painted on the map.
enum BodyMapFill {
  /// No sets: the bare `surfaceHigh` figure.
  none,

  /// In range, in the lower, middle or upper third of it: the accent ramp.
  low,
  mid,
  high,

  /// Flagged below its landmark (some sets, fewer than MEV): `volumeUnder`.
  under,

  /// Flagged above its landmark (more than MRV): `volumeOver`.
  over,
}

/// The fill for one report row. Volume is a single-hue ramp of the accent,
/// placed by where the sets fall inside the muscle's own MEV–MRV range; the
/// meaning colours appear only on a muscle flagged under or over. A muscle
/// with no sets stays bare rather than gold, so muscles a program skips on
/// purpose do not shout; the report list still marks them Undertrained.
BodyMapFill bodyMapFillFor(WeeklyMuscleVolume? row) {
  if (row == null || row.effectiveSets <= 0) return BodyMapFill.none;
  switch (row.status) {
    case MuscleVolumeStatus.undertrained:
      return BodyMapFill.under;
    case MuscleVolumeStatus.overtrained:
      return BodyMapFill.over;
    case MuscleVolumeStatus.optimal:
      final lo = row.landmark.mev;
      final span = row.landmark.mrv - lo;
      final t = span <= 0 ? 1.0 : (row.effectiveSets - lo) / span;
      if (t < 1 / 3) return BodyMapFill.low;
      if (t < 2 / 3) return BodyMapFill.mid;
      return BodyMapFill.high;
  }
}

/// The colour for a [BodyMapFill] in the current theme.
Color bodyMapColor(BodyMapFill fill, AppColors c) => switch (fill) {
  BodyMapFill.none => c.surfaceHigh,
  BodyMapFill.low => c.volumeRamp[0],
  BodyMapFill.mid => c.volumeRamp[1],
  BodyMapFill.high => c.volumeRamp[2],
  BodyMapFill.under => c.volumeUnder,
  BodyMapFill.over => c.volumeOver,
};

/// The muscle-volume body map: front and back figures, each muscle filled
/// by [bodyMapFillFor], a readout of the tapped muscle and a plain legend.
/// Sits in its own [AppCard] on the report.
class AnatomicalBodyMap extends StatefulWidget {
  final List<WeeklyMuscleVolume> report;
  final String? selectedMuscle;
  final ValueChanged<String>? onMuscleSelected;

  /// What one count of sets covers ("per rotation", "this week"); shown
  /// after the count in the readout.
  final String period;

  const AnatomicalBodyMap({
    super.key,
    required this.report,
    this.selectedMuscle,
    this.onMuscleSelected,
    this.period = 'this week',
  });

  @override
  State<AnatomicalBodyMap> createState() => _AnatomicalBodyMapState();
}

class _AnatomicalBodyMapState extends State<AnatomicalBodyMap> {
  String? _internalSelected;

  String? get _activeSelection => widget.selectedMuscle ?? _internalSelected;

  void _handleSelect(String muscle) {
    setState(() => _internalSelected = muscle);
    widget.onMuscleSelected?.call(muscle);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final byMuscle = {for (final r in widget.report) r.muscle: r};
    final selectedRow = _activeSelection != null
        ? byMuscle[_activeSelection]
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Readout: the tapped muscle, or how to get one.
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Align(
            alignment: Alignment.centerLeft,
            child: selectedRow != null
                ? Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(selectedRow.muscle, style: t.body),
                            Text(
                              '${_fmtSets(selectedRow.effectiveSets)} sets '
                              '${widget.period} · '
                              'MEV ${selectedRow.landmark.mev.toInt()} · '
                              'MRV ${selectedRow.landmark.mrv.toInt()}',
                              style: t.meta,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpace.sm),
                      VolumeStatusText(status: selectedRow.status),
                    ],
                  )
                : Text(
                    'Tap a muscle to see its sets against MEV and MRV',
                    style: t.meta,
                  ),
          ),
        ),
        const SizedBox(height: AppSpace.md),
        SizedBox(
          height: 300,
          child: Row(
            children: [
              Expanded(
                child: _FigurePane(
                  label: 'Front',
                  outline: _CachedAnatomicalGeometry.frontOutline,
                  muscles: _CachedAnatomicalGeometry.frontMuscles,
                  byMuscle: byMuscle,
                  selectedMuscle: _activeSelection,
                  onMuscleTap: _handleSelect,
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: _FigurePane(
                  label: 'Back',
                  outline: _CachedAnatomicalGeometry.backOutline,
                  muscles: _CachedAnatomicalGeometry.backMuscles,
                  byMuscle: byMuscle,
                  selectedMuscle: _activeSelection,
                  onMuscleTap: _handleSelect,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.md),
        const BodyMapLegend(),
      ],
    );
  }

  static String _fmtSets(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);
}

/// The map's key, in `meta` text: the three ramp steps for volume in range,
/// then the two flags and the bare figure.
class BodyMapLegend extends StatelessWidget {
  const BodyMapLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    Widget swatch(BodyMapFill f) => Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: bodyMapColor(f, c),
        borderRadius: BorderRadius.circular(3),
      ),
    );
    Widget item(List<BodyMapFill> fills, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final f in fills) ...[swatch(f), const SizedBox(width: 2)],
        const SizedBox(width: AppSpace.xs),
        Text(label, style: t.meta),
      ],
    );
    return Wrap(
      spacing: AppSpace.md,
      runSpacing: AppSpace.xs,
      children: [
        item(const [
          BodyMapFill.low,
          BodyMapFill.mid,
          BodyMapFill.high,
        ], 'Low to high'),
        item(const [BodyMapFill.under], 'Under'),
        item(const [BodyMapFill.over], 'Over'),
        item(const [BodyMapFill.none], 'No sets'),
      ],
    );
  }
}

class _FigurePane extends StatelessWidget {
  final String label;
  final ui.Path outline;
  final List<_ParsedMuscleShape> muscles;
  final Map<String, WeeklyMuscleVolume> byMuscle;
  final String? selectedMuscle;
  final ValueChanged<String> onMuscleTap;

  const _FigurePane({
    required this.label,
    required this.outline,
    required this.muscles,
    required this.byMuscle,
    required this.selectedMuscle,
    required this.onMuscleTap,
  });

  // Model A coordinate bounding box: x in [170, 854] (width 684), y in [55, 1485] (height 1430)
  static const double _minX = 170;
  static const double _minY = 55;
  static const double _srcW = 684;
  static const double _srcH = 1430;

  Offset _toSourceCoords(Offset local, Size size) {
    final scale = (size.width / _srcW < size.height / _srcH)
        ? size.width / _srcW
        : size.height / _srcH;
    final dx = (size.width - _srcW * scale) / 2;
    final dy = (size.height - _srcH * scale) / 2;
    return Offset(
      (local.dx - dx) / scale + _minX,
      (local.dy - dy) / scale + _minY,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(label, style: context.type.meta),
        const SizedBox(height: AppSpace.xs),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = Size(constraints.maxWidth, constraints.maxHeight);
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (details) {
                  final pt = _toSourceCoords(details.localPosition, size);
                  for (final m in muscles.reversed) {
                    if (m.path.contains(pt)) {
                      onMuscleTap(m.muscle);
                      break;
                    }
                  }
                },
                child: CustomPaint(
                  size: size,
                  painter: _BodyFigurePainter(
                    outline: outline,
                    muscles: muscles,
                    byMuscle: byMuscle,
                    selectedMuscle: selectedMuscle,
                    colors: context.colors,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Paints one figure flat: the silhouette in `surfaceHigh`, each muscle in
/// its [bodyMapColor], and the seams between muscles in the card's
/// `surface` so the bellies read apart without an outline colour. The
/// selected muscle gets a `text` seam.
class _BodyFigurePainter extends CustomPainter {
  final ui.Path outline;
  final List<_ParsedMuscleShape> muscles;
  final Map<String, WeeklyMuscleVolume> byMuscle;
  final String? selectedMuscle;
  final AppColors colors;

  const _BodyFigurePainter({
    required this.outline,
    required this.muscles,
    required this.byMuscle,
    required this.selectedMuscle,
    required this.colors,
  });

  static const double _minX = 170;
  static const double _minY = 55;
  static const double _srcW = 684;
  static const double _srcH = 1430;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = (size.width / _srcW < size.height / _srcH)
        ? size.width / _srcW
        : size.height / _srcH;
    final dx = (size.width - _srcW * scale) / 2;
    final dy = (size.height - _srcH * scale) / 2;

    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(scale, scale);
    canvas.translate(-_minX, -_minY);

    // 1. Silhouette.
    canvas.drawPath(
      outline,
      Paint()
        ..style = PaintingStyle.fill
        ..color = colors.surfaceHigh,
    );

    // 2. Muscle bellies, with surface-coloured seams.
    final fill = Paint()..style = PaintingStyle.fill;
    final seam = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 5
      ..color = colors.surface;

    for (final m in muscles) {
      fill.color = bodyMapColor(bodyMapFillFor(byMuscle[m.muscle]), colors);
      canvas.drawPath(m.path, fill);
      canvas.drawPath(m.path, seam);
    }

    // 3. The selected muscle on top, so its edge is not cut by neighbours.
    if (selectedMuscle != null) {
      final sel = Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 8
        ..color = colors.text;
      for (final m in muscles) {
        if (m.muscle == selectedMuscle) canvas.drawPath(m.path, sel);
      }
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BodyFigurePainter oldDelegate) =>
      oldDelegate.byMuscle != byMuscle ||
      oldDelegate.selectedMuscle != selectedMuscle ||
      oldDelegate.colors != colors;
}
