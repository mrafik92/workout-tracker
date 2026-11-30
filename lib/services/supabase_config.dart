import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Compile-time configuration and safe initialization for Supabase Auth & Sync.
///
/// Credentials are injected via `--dart-define=SUPABASE_URL=...` and
/// `--dart-define=SUPABASE_ANON_KEY=...` in CI/release builds (never committed).
/// When absent (e.g. in local unit tests), [isConfigured] is `false` and the
/// app runs 100% locally against SQLite without errors.
class SupabaseConfig {
  SupabaseConfig._();

  static const String url = String.fromEnvironment('SUPABASE_URL');
  static const String anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Custom URL scheme registered in AndroidManifest.xml and Info.plist for
  /// OAuth PKCE callbacks (Google Sign-In).
  static const String oauthRedirectUrl =
      'com.tarek.workouttracker://login-callback';

  static bool _initialized = false;

  static bool get isConfigured => url.isNotEmpty && anonKey.isNotEmpty;
  static bool get isInitialized => _initialized;

  static SupabaseClient? get clientOrNull =>
      _initialized ? Supabase.instance.client : null;

  static Future<void> initIfConfigured() async {
    if (_initialized || !isConfigured) return;
    try {
      await Supabase.initialize(
        url: url,
        publishableKey: anonKey,
        authOptions: const FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
        ),
      );
      _initialized = true;
    } catch (e) {
      debugPrint('SupabaseConfig.initIfConfigured failed (non-fatal): $e');
    }
  }
}
