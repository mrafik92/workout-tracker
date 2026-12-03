import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../models/next_wod_result.dart';
import '../../../providers/next_workout_provider.dart';
import '../../../widgets/glass_route.dart';
import '../../../widgets/ui/ui.dart';
import '../../log/active_session_screen.dart';
import '../week_wods_screen.dart';

/// "Last done 6 days ago", or null when the workout was never done.
String? _lastDoneLabel(DateTime? date) {
  if (date == null) return null;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final d = DateTime(date.year, date.month, date.day);
  final diff = today.difference(d).inDays;
  if (diff <= 0) return 'Last done today';
  if (diff == 1) return 'Last done yesterday';
  return 'Last done $diff days ago';
}

class NextWorkoutCard extends ConsumerWidget {
  const NextWorkoutCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nextWodAsync = ref.watch(nextWodProvider);

    return nextWodAsync.when(
      loading: () => const AppCard.hero(
        child: SizedBox(
          height: 128,
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
      error: (e, _) => AppCard.hero(
        child: Text(
          'Could not load next workout: $e',
          style: context.type.meta,
        ),
      ),
      data: (result) {
        if (result == null) return const SizedBox.shrink();
        return _NextWodContent(result: result);
      },
    );
  }
}

class _NextWodContent extends ConsumerStatefulWidget {
  final NextWodResult result;
  const _NextWodContent({required this.result});

  @override
  ConsumerState<_NextWodContent> createState() => _NextWodContentState();
}

class _NextWodContentState extends ConsumerState<_NextWodContent> {
  bool _hasProgress = false;

  String get _prefsKey => 'workout_progress_${widget.result.wodTemplate.id}';

  @override
  void initState() {
    super.initState();
    _checkProgress();
  }

  Future<void> _checkProgress() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) setState(() => _hasProgress = prefs.containsKey(_prefsKey));
  }

  Future<void> _clearProgress() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
  }

  Future<void> _onStartOrResume({bool resume = false}) async {
    HapticFeedback.mediumImpact();
    await Navigator.of(context).push(
      glassRoute(
        ActiveSessionScreen(result: widget.result, autoResume: resume),
      ),
    );
    _checkProgress();
  }

  Future<void> _onRestart() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restart workout?'),
        content: const Text('Your saved progress will be lost.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Restart'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _clearProgress();
      await _onStartOrResume();
    }
  }

  Future<void> _onCancel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard workout?'),
        content: const Text('Your saved progress will be discarded.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _clearProgress();
      setState(() => _hasProgress = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final meta = [
      'Week ${widget.result.weekNumberInProgram}',
      ?_lastDoneLabel(widget.result.lastSessionDate),
    ].join(' · ');

    return AppCard.hero(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardHeader(
            label: _hasProgress ? 'Workout in progress' : 'Next workout',
            eyebrow: true,
            trailing: TextAction(
              label: 'Switch',
              onPressed: () => Navigator.of(
                context,
              ).push(glassRoute(const WeekWodsScreen())),
            ),
          ),
          Text(
            widget.result.wodTemplate.name,
            style: t.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(meta, style: t.meta),
          const SizedBox(height: AppSpace.lg),
          if (_hasProgress)
            Row(
              children: [
                Expanded(
                  child: PrimaryButton(
                    label: 'Resume workout',
                    onPressed: () => _onStartOrResume(resume: true),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                IconAction(
                  icon: Icons.refresh_rounded,
                  tooltip: 'Restart',
                  onPressed: _onRestart,
                ),
                const SizedBox(width: AppSpace.sm),
                IconAction(
                  icon: Icons.close_rounded,
                  tooltip: 'Discard',
                  onPressed: _onCancel,
                ),
              ],
            )
          else
            PrimaryButton(
              label: 'Start workout',
              onPressed: () => _onStartOrResume(),
            ),
        ],
      ),
    );
  }
}
