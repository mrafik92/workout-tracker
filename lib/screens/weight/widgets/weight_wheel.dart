import 'package:flutter/material.dart';

import '../../../widgets/ui/ui.dart';

/// Lowest and highest bodyweight the wheels offer, in kg.
const double kWeightWheelMinKg = 20;
const double kWeightWheelMaxKg = 300;

/// Rounds [kg] to the wheel's 0.1 kg step and keeps it inside the range.
double snapToWeightWheel(double kg) =>
    (kg.clamp(kWeightWheelMinKg, kWeightWheelMaxKg) * 10).round() / 10;

/// A bodyweight drum: whole kilos, a "." and the tenth, then "kg". Reports
/// every change through [onChanged] as kg with one decimal.
class WeightWheel extends StatefulWidget {
  const WeightWheel({
    super.key,
    required this.initialKg,
    required this.onChanged,
  });

  final double initialKg;
  final ValueChanged<double> onChanged;

  @override
  State<WeightWheel> createState() => _WeightWheelState();
}

class _WeightWheelState extends State<WeightWheel> {
  late int _whole;
  late int _tenth;

  @override
  void initState() {
    super.initState();
    final tenths = (snapToWeightWheel(widget.initialKg) * 10).round();
    _whole = tenths ~/ 10;
    _tenth = tenths % 10;
  }

  void _emit() => widget.onChanged(_whole + _tenth / 10);

  @override
  Widget build(BuildContext context) {
    final min = kWeightWheelMinKg.toInt();
    return WheelPicker(
      unit: 'kg',
      separators: const ['.'],
      columns: [
        WheelColumn(
          itemCount: kWeightWheelMaxKg.toInt() - min + 1,
          label: (i) => '${i + min}',
          initialIndex: _whole - min,
          onChanged: (i) {
            _whole = i + min;
            _emit();
          },
        ),
        WheelColumn(
          itemCount: 10,
          width: 56,
          label: (i) => '$i',
          initialIndex: _tenth,
          onChanged: (i) {
            _tenth = i;
            _emit();
          },
        ),
      ],
    );
  }
}

/// Opens a sheet with a [WeightWheel] and a Done button. Returns the picked
/// weight, or null when the sheet is dismissed.
Future<double?> showWeightWheelSheet(
  BuildContext context, {
  required String title,
  required double initialKg,
}) {
  var picked = snapToWeightWheel(initialKg);
  return showAppSheet<double>(
    context,
    builder: (ctx) => AppSheet(
      title: title,
      primary: PrimaryButton(
        label: 'Done',
        onPressed: () => Navigator.pop(ctx, picked),
      ),
      child: WeightWheel(initialKg: picked, onChanged: (kg) => picked = kg),
    ),
  );
}
