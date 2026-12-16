import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/app_config.dart';
import 'core/bootstrap.dart';
import 'features/auth/auth_providers.dart';
import 'features/auth/auth_callback.dart';
import 'features/auth/recovery_coordinator.dart';
import 'features/auth/recovery_http_client.dart';
import 'features/auth/recovery_providers.dart';
import 'core/localization.dart';
import 'core/preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromEnvironment();
  // Invalid build configuration is a developer/build failure, not a user form.
  config.validate();
  final recovery = RecoveryCoordinator();
  try {
    if (config.demo) {
      await recovery.dispose();
      runApp(const PreferencesBootstrap());
      return;
    }
    await Supabase.initialize(
      url: config.url,
      publishableKey: config.publishableKey,
      httpClient: RecoveryHttpClient(
        http.Client(),
        projectUrl: Uri.parse(config.url),
      ),
      debug: false,
      authOptions: FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
        detectSessionInUriPredicate: (uri) {
          final webCallback = kIsWeb && isWebAuthCallback(uri, Uri.base);
          if (kIsWeb && !webCallback) return false;
          recovery.bind(Supabase.instance.client);
          return recovery.acceptCallback(uri, allowWebCallback: webCallback);
        },
      ),
    );
    recovery.bind(Supabase.instance.client);
    runApp(
      ProviderScope(
        overrides: [
          liveBackendProvider.overrideWithValue(true),
          supabaseClientProvider.overrideWithValue(Supabase.instance.client),
          recoveryCoordinatorProvider.overrideWith((ref) {
            ref.onDispose(recovery.dispose);
            return recovery;
          }),
        ],
        child: const PreferencesBootstrap(),
      ),
    );
  } catch (_) {
    await recovery.dispose();
    // A failed SDK initialization can leave a partial singleton. Release it
    // before offering Retry; dispose does not delete the persisted session.
    try {
      await Supabase.instance.dispose();
    } catch (_) {
      // No singleton exists when failure happened before SDK construction.
    }
    var language = AppLanguage.english;
    try {
      final preferences = await SharedPreferences.getInstance();
      language = AppLanguage.fromCode(
        preferences.getString(AppPreferences.languageKey),
      );
    } catch (_) {
      // Startup recovery can still be offered if local preferences fail.
    }
    runApp(
      MaterialApp(
        locale: language.locale,
        supportedLocales: supportedAppLocales,
        localizationsDelegates: appLocalizationDelegates,
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const UiText(
                      'We couldn’t start Atlantiko. Please try again.',
                    ),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: main, child: const UiText('Retry')),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
