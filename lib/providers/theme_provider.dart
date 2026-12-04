import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef ThemeState = ({Brightness brightness});

class ThemeNotifier extends Notifier<ThemeState> {
  static const _keyBrightness = 'theme_brightness';

  /// Preload from SharedPreferences before ProviderScope starts.
  /// Call this in main() and pass the result as [overrideWith].
  static ThemeState preload(SharedPreferences prefs) {
    final bStr = prefs.getString(_keyBrightness) ?? 'dark';
    return (brightness: bStr == 'light' ? Brightness.light : Brightness.dark);
  }

  ThemeNotifier([this._initial]);
  final ThemeState? _initial;

  @override
  ThemeState build() => _initial ?? (brightness: Brightness.dark);

  Future<void> toggleBrightness() async {
    final newBrightness = state.brightness == Brightness.dark
        ? Brightness.light
        : Brightness.dark;
    state = (brightness: newBrightness);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyBrightness,
      newBrightness == Brightness.dark ? 'dark' : 'light',
    );
  }
}

final themeProvider =
    NotifierProvider<ThemeNotifier, ThemeState>(ThemeNotifier.new);
