import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_theme.dart';

typedef ThemeState = ({
  Brightness brightness,
  AccentScheme accent,
  BackgroundStyle background,
});

class ThemeNotifier extends Notifier<ThemeState> {
  static const _keyBrightness = 'theme_brightness';
  static const _keyAccent = 'theme_accent';
  static const _keyBackground = 'theme_background';

  static const ThemeState _default = (
    brightness: Brightness.dark,
    accent: AccentScheme.blue,
    background: BackgroundStyle.slate,
  );

  /// Preload from SharedPreferences before ProviderScope starts.
  /// Call this in main() and pass the result as [overrideWith].
  static ThemeState preload(SharedPreferences prefs) {
    final bStr = prefs.getString(_keyBrightness) ?? 'dark';
    return (
      brightness: bStr == 'light' ? Brightness.light : Brightness.dark,
      accent: AccentScheme.fromName(prefs.getString(_keyAccent)),
      background: BackgroundStyle.fromName(prefs.getString(_keyBackground)),
    );
  }

  ThemeNotifier([this._initial]);
  final ThemeState? _initial;

  @override
  ThemeState build() => _initial ?? _default;

  Future<void> toggleBrightness() async {
    final newBrightness = state.brightness == Brightness.dark
        ? Brightness.light
        : Brightness.dark;
    state = (
      brightness: newBrightness,
      accent: state.accent,
      background: state.background,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyBrightness,
      newBrightness == Brightness.dark ? 'dark' : 'light',
    );
  }

  Future<void> setAccent(AccentScheme accent) async {
    if (accent == state.accent) return;
    state = (
      brightness: state.brightness,
      accent: accent,
      background: state.background,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAccent, accent.name);
  }

  Future<void> setBackground(BackgroundStyle background) async {
    if (background == state.background) return;
    state = (
      brightness: state.brightness,
      accent: state.accent,
      background: background,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyBackground, background.name);
  }
}

final themeProvider = NotifierProvider<ThemeNotifier, ThemeState>(
  ThemeNotifier.new,
);
