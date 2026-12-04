import 'package:flutter/material.dart';

import 'ui/ui.dart';

/// Opens a sheet with [picker] and a Done button. Returns what [result]
/// reads when Done is tapped, or null when the sheet is dismissed.
Future<T?> showWheelPickerSheet<T>(
  BuildContext context, {
  required String title,
  required Widget picker,
  required T Function() result,
}) {
  return showAppSheet<T>(
    context,
    builder: (ctx) => AppSheet(
      title: title,
      primary: PrimaryButton(
        label: 'Done',
        onPressed: () => Navigator.pop(ctx, result()),
      ),
      child: picker,
    ),
  );
}

/// Age drum, 10–100 years. Returns the picked age, or null when dismissed.
Future<int?> showAgeWheelSheet(BuildContext context, {int? initialAge}) {
  final initVal = (initialAge ?? 25).clamp(10, 100);
  var selected = initVal;
  return showWheelPickerSheet<int>(
    context,
    title: 'Age',
    result: () => selected,
    picker: WheelPicker(
      unit: 'yrs',
      columns: [
        WheelColumn(
          itemCount: 91,
          label: (i) => '${i + 10}',
          initialIndex: initVal - 10,
          onChanged: (i) => selected = i + 10,
        ),
      ],
    ),
  );
}

/// Height drum, 100–250 cm in whole centimetres. Returns the picked height,
/// or null when dismissed.
Future<double?> showHeightWheelSheet(
  BuildContext context, {
  double? initialCm,
}) {
  final initIdx = ((initialCm ?? 170).clamp(100.0, 250.0) - 100).round();
  var selected = initIdx + 100;
  return showWheelPickerSheet<double>(
    context,
    title: 'Height',
    result: () => selected.toDouble(),
    picker: WheelPicker(
      unit: 'cm',
      columns: [
        WheelColumn(
          itemCount: 151,
          label: (i) => '${i + 100}',
          initialIndex: initIdx,
          onChanged: (i) => selected = i + 100,
        ),
      ],
    ),
  );
}
