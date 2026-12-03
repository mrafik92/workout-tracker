import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../widgets/ui/ui.dart';

/// The "mark this set done" control at the end of the current set row: a 44
/// [DoneToggle]. A tap turns it green with a haptic, then calls [onDone]
/// once the fill has landed (same ~0.57 s beat as before), so the row reads
/// as done before the cursor moves on. Further taps are ignored.
class CheckCircleButton extends StatefulWidget {
  final VoidCallback onDone;
  final String? semanticLabel;
  const CheckCircleButton({super.key, required this.onDone, this.semanticLabel});

  @override
  State<CheckCircleButton> createState() => _CheckCircleButtonState();
}

class _CheckCircleButtonState extends State<CheckCircleButton> {
  bool _triggered = false;

  void _tap() {
    if (_triggered) return;
    setState(() => _triggered = true);
    HapticFeedback.mediumImpact();
    Future.delayed(const Duration(milliseconds: 570), () {
      if (mounted) widget.onDone();
    });
  }

  @override
  Widget build(BuildContext context) {
    return DoneToggle(
      value: _triggered,
      size: 44,
      semanticLabel: widget.semanticLabel ?? 'Mark set done',
      onChanged: (_) => _tap(),
    );
  }
}
