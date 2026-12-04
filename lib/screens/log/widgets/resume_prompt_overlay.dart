import 'package:flutter/material.dart';

import '../../../widgets/ui/ui.dart';

/// Shown when a workout with saved progress is opened without resuming it:
/// a flat `sheet` panel docked at the bottom over a scrim, within thumb
/// reach. "Resume" is the one primary button, "Restart" a secondary button
/// and "Discard workout" a red text action.
class ResumePromptOverlay extends StatelessWidget {
  final int? savedAtMs;
  final VoidCallback onResume;
  final VoidCallback onRestart;
  final VoidCallback onDiscard;

  const ResumePromptOverlay({
    super.key,
    required this.savedAtMs,
    required this.onResume,
    required this.onRestart,
    required this.onDiscard,
  });

  String get _timeAgo {
    if (savedAtMs == null) return '';
    final diffMs = DateTime.now().millisecondsSinceEpoch - savedAtMs!;
    final minutes = diffMs ~/ 60000;
    if (minutes < 1) return 'just now';
    if (minutes < 60) return '${minutes}m ago';
    return '${minutes ~/ 60}h ago';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Positioned.fill(
      child: ColoredBox(
        color: c.scrim,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(
              AppSpace.card,
              AppSpace.xl,
              AppSpace.card,
              AppSpace.card + bottom,
            ),
            decoration: BoxDecoration(
              color: c.sheetSurface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppRadius.sheet),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const IconTile(icon: Icons.history_rounded, active: true),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Resume workout?', style: t.headline),
                          if (_timeAgo.isNotEmpty)
                            Text('Last saved $_timeAgo', style: t.meta),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.xl),
                PrimaryButton(
                  label: 'Resume',
                  icon: Icons.play_arrow_rounded,
                  onPressed: onResume,
                ),
                const SizedBox(height: AppSpace.sm),
                SecondaryButton(
                  label: 'Restart',
                  icon: Icons.restart_alt_rounded,
                  onPressed: onRestart,
                ),
                const SizedBox(height: AppSpace.xs),
                Center(
                  child: TextAction(
                    label: 'Discard workout',
                    color: c.danger,
                    onPressed: onDiscard,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
