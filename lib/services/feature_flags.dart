import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/constants.dart';

/// A feature that ships behind a flag, off by default, and can be turned on
/// in Hub → Labs. Each value carries the Labs row's title and `meta` line.
///
/// Screens and providers check a flag only through
/// `ref.watch(featureEnabledProvider(AppFeature.x))`.
enum AppFeature {
  fasting(
    label: 'Fasting',
    description:
        'Timed fasts and fast days in your calorie targets and weigh-in '
        'trend',
  );

  const AppFeature({required this.label, required this.description});

  /// The Labs row's title ("Fasting").
  final String label;

  /// The Labs row's one-line `meta` subtitle.
  final String description;

  /// SharedPreferences key: `feature_flag_<name>`.
  String get prefsKey => '$kFeatureFlagPrefix$name';
}

/// Every [AppFeature] mapped to whether it is on.
typedef FeatureFlags = Map<AppFeature, bool>;

/// Holds every flag, persisted in SharedPreferences under
/// [AppFeature.prefsKey]. Starts with every flag off and loads the saved
/// values in the background, so a flag reads `false` until prefs load.
class FeatureFlagsNotifier extends Notifier<FeatureFlags> {
  static final FeatureFlags _allOff = Map.unmodifiable({
    for (final f in AppFeature.values) f: false,
  });

  /// Flags set this session: the background load must not overwrite them.
  final Set<AppFeature> _setHere = {};
  bool _disposed = false;
  Future<void> _ready = Future.value();

  /// Completes once the saved values are loaded (or failed to load, in
  /// which case every flag stays off).
  Future<void> get ready => _ready;

  @override
  FeatureFlags build() {
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    _ready = _load();
    return _allOff;
  }

  Future<void> _load() async {
    final SharedPreferences prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {
      return; // No prefs: every flag stays off.
    }
    if (_disposed) return;
    state = Map.unmodifiable({
      for (final f in AppFeature.values)
        f: _setHere.contains(f)
            ? state[f] ?? false
            : prefs.getBool(f.prefsKey) ?? false,
    });
  }

  bool isEnabled(AppFeature feature) => state[feature] ?? false;

  /// Turns [feature] on or off and saves it.
  Future<void> setEnabled(AppFeature feature, bool enabled) async {
    _setHere.add(feature);
    if (isEnabled(feature) != enabled) {
      state = Map.unmodifiable({...state, feature: enabled});
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(feature.prefsKey, enabled);
  }

  Future<void> toggle(AppFeature feature) =>
      setEnabled(feature, !isEnabled(feature));
}

final featureFlagsProvider =
    NotifierProvider<FeatureFlagsNotifier, FeatureFlags>(
      FeatureFlagsNotifier.new,
    );

/// Whether [AppFeature] is on. `false` while prefs load and by default.
final featureEnabledProvider = Provider.family<bool, AppFeature>(
  (ref, feature) => ref.watch(
    featureFlagsProvider.select((flags) => flags[feature] ?? false),
  ),
);
