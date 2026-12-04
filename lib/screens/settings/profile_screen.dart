import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../database/app_database.dart';
import '../../providers/database_provider.dart';
import '../../utils/profile_calculations.dart';
import '../../widgets/ui/ui.dart';
import 'widgets/profile_cards.dart';

/// The user's profile: name, body measurements, fitness goal and pace,
/// activity level, and the estimates derived from them (BMI, calories,
/// macros, timeline). Opened from Hub and from the profile button on Today.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  // ── Form state ────────────────────────────────────────────────────────────────
  late final TextEditingController _nameCtrl = TextEditingController();
  String _gender = 'male';
  int? _age;
  double? _heightCm;
  double? _weightKg;
  double? _targetWeightKg;
  String _fitnessGoal = 'maintain';
  String _activityLevel = 'moderate';
  double _weeklyRateKg = 0.5;

  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadProfile());
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    final profile = await ref
        .read(databaseProvider)
        .userProfileDao
        .getProfile();
    if (profile != null && mounted) {
      setState(() {
        _nameCtrl.text = profile.name;
        _gender = profile.gender;
        _age = profile.age;
        _heightCm = profile.heightCm;
        _weightKg = profile.weightKg;
        _targetWeightKg = profile.targetWeightKg;
        _fitnessGoal = profile.fitnessGoal;
        _activityLevel = profile.activityLevel;
        _weeklyRateKg =
            profile.weeklyRateKg ??
            ProfileCalculations.recommendedRate(profile.fitnessGoal);
        _loaded = true;
      });
    } else if (mounted) {
      setState(() => _loaded = true);
    }
  }

  Future<void> _save() async {
    await ref
        .read(databaseProvider)
        .userProfileDao
        .upsertProfile(
          UserProfilesCompanion(
            name: Value(_nameCtrl.text.trim()),
            gender: Value(_gender),
            age: Value(_age),
            heightCm: Value(_heightCm),
            weightKg: Value(_weightKg),
            targetWeightKg: Value(_targetWeightKg),
            fitnessGoal: Value(_fitnessGoal),
            activityLevel: Value(_activityLevel),
            weeklyRateKg: Value(_weeklyRateKg),
          ),
        );
    if (mounted) Navigator.pop(context);
  }

  // ── Helpers ───────────────────────────────────────────────────────────────────

  ProfileCalculations? get _calc {
    if (_age == null || _heightCm == null || _weightKg == null) return null;
    return ProfileCalculations(
      gender: _gender,
      age: _age!,
      heightCm: _heightCm!,
      weightKg: _weightKg!,
      targetWeightKg: _targetWeightKg ?? _weightKg!,
      fitnessGoal: _fitnessGoal,
      activityLevel: _activityLevel,
      weeklyRateKg: _weeklyRateKg,
    );
  }

  // ── Drum pickers ─────────────────────────────────────────────────────────────

  /// Opens a sheet with [picker] and a Done button; returns what [result]
  /// reads when Done is tapped, or null when the sheet is dismissed.
  Future<T?> _pickerSheet<T>({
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

  Future<void> _showAgePicker() async {
    final initVal = (_age ?? 25).clamp(10, 100);
    int selected = initVal;
    final result = await _pickerSheet<int>(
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
    if (result != null && mounted) setState(() => _age = result);
  }

  Future<void> _showHeightPicker() async {
    final initVal = (_heightCm ?? 170).clamp(100.0, 250.0);
    final initIdx = (initVal - 100).round();
    int selected = initIdx + 100;
    final result = await _pickerSheet<double>(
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
    if (result != null && mounted) setState(() => _heightCm = result);
  }

  Future<void> _showWeightPicker(
    String title,
    double? current,
    void Function(double) onSave,
  ) async {
    final initVal = (current ?? 70).clamp(30.0, 300.0);
    final initInt = initVal.floor().clamp(30, 300);
    final initDecIdx = (initVal - initInt) >= 0.25 ? 1 : 0;

    int selInt = initInt;
    int selDecIdx = initDecIdx;

    final result = await _pickerSheet<double>(
      title: title,
      result: () => selInt + (selDecIdx == 1 ? 0.5 : 0.0),
      picker: WheelPicker(
        unit: 'kg',
        separators: const ['.'],
        columns: [
          WheelColumn(
            itemCount: 271,
            label: (i) => '${i + 30}',
            initialIndex: initInt - 30,
            onChanged: (i) => selInt = i + 30,
          ),
          WheelColumn(
            itemCount: 2,
            width: 56,
            label: (i) => i == 1 ? '5' : '0',
            initialIndex: initDecIdx,
            onChanged: (i) => selDecIdx = i,
          ),
        ],
      ),
    );
    if (result != null && mounted) onSave(result);
  }

  // ── Build ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final calc = _calc;
    const gap = SizedBox(height: AppSpace.cardGap);

    return Scaffold(
      backgroundColor: c.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ScreenHeader.pushed(title: 'My profile'),
          Expanded(
            child: !_loaded
                ? const Center(child: CircularProgressIndicator())
                : MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpace.gutter,
                        AppSpace.xs,
                        AppSpace.gutter,
                        AppSpace.xl,
                      ),
                      children: [
                        ProfileAboutCard(
                          nameController: _nameCtrl,
                          gender: _gender,
                          onGenderChanged: (g) => setState(() => _gender = g),
                          age: _age,
                          heightCm: _heightCm,
                          weightKg: _weightKg,
                          targetWeightKg: _targetWeightKg,
                          onAgeTap: _showAgePicker,
                          onHeightTap: _showHeightPicker,
                          onWeightTap: () => _showWeightPicker(
                            'Current weight',
                            _weightKg,
                            (v) => setState(() => _weightKg = v),
                          ),
                          onTargetTap: () => _showWeightPicker(
                            'Target weight',
                            _targetWeightKg,
                            (v) => setState(() => _targetWeightKg = v),
                          ),
                        ),
                        gap,
                        ProfileGoalCard(
                          goal: _fitnessGoal,
                          onGoalChanged: (g) =>
                              setState(() => _fitnessGoal = g),
                          weeklyRateKg: _weeklyRateKg,
                          onRateChanged: (v) =>
                              setState(() => _weeklyRateKg = v),
                        ),
                        gap,
                        ProfileActivityCard(
                          level: _activityLevel,
                          onChanged: (a) => setState(() => _activityLevel = a),
                        ),
                        if (calc != null) ...[
                          gap,
                          ProfileEstimatesCard(calc: calc),
                          if (calc.paceWarning != null) ...[
                            gap,
                            ProfilePaceWarningCard(
                              level: calc.paceWarning!,
                              goal: _fitnessGoal,
                            ),
                          ],
                          if (calc.estimatedWeeks != null) ...[
                            gap,
                            ProfileTimelineCard(calc: calc),
                          ],
                        ],
                      ],
                    ),
                  ),
          ),
          ColoredBox(
            color: c.background,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  AppSpace.sm,
                  AppSpace.gutter,
                  AppSpace.lg,
                ),
                child: PrimaryButton(
                  label: 'Save',
                  onPressed: _loaded ? _save : null,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
