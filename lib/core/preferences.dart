import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'localization.dart';

class PreferencesStore {
  PreferencesStore([this.preferences]);
  SharedPreferences? preferences;
  final _writes = <String, String>{};
  Future<void> attach(SharedPreferences value) async {
    preferences = value;
    // Changes made while the platform store was opening must survive hydration.
    for (final entry in _writes.entries.toList()) {
      await value.setString(entry.key, entry.value);
    }
  }

  String? read(String key) => _writes[key] ?? preferences?.getString(key);
  Future<void> write(String key, String value) async {
    _writes[key] = value;
    await preferences?.setString(key, value);
  }
}

final preferencesStoreProvider = Provider((ref) => PreferencesStore());
final preferencesProvider =
    NotifierProvider<PreferencesViewModel, AppPreferences>(
      PreferencesViewModel.new,
      dependencies: [preferencesStoreProvider],
    );

class AppPreferences {
  static const languageKey = 'language';

  const AppPreferences({
    this.themeMode = ThemeMode.light,
    this.language = AppLanguage.english,
    this.rememberEmail = '',
    this.remember = false,
  });
  final ThemeMode themeMode;
  final AppLanguage language;
  final String rememberEmail;
  final bool remember;
}

class PreferencesViewModel extends Notifier<AppPreferences> {
  @override
  AppPreferences build() {
    final store = ref.read(preferencesStoreProvider);
    return AppPreferences(
      themeMode: ThemeMode.values.firstWhere(
        (mode) => mode.name == store.read('theme'),
        orElse: () => ThemeMode.light,
      ),
      language: AppLanguage.fromCode(store.read(AppPreferences.languageKey)),
      remember: store.read('remember') == 'true',
      rememberEmail: store.read('email') ?? '',
    );
  }

  Future<void> theme(ThemeMode value) async {
    state = AppPreferences(
      themeMode: value,
      language: state.language,
      remember: state.remember,
      rememberEmail: state.rememberEmail,
    );
    await ref.read(preferencesStoreProvider).write('theme', value.name);
  }

  Future<void> language(AppLanguage value) async {
    state = AppPreferences(
      themeMode: state.themeMode,
      language: value,
      remember: state.remember,
      rememberEmail: state.rememberEmail,
    );
    await ref
        .read(preferencesStoreProvider)
        .write(AppPreferences.languageKey, value.code);
  }

  Future<void> remember(bool enabled, String email) async {
    state = AppPreferences(
      themeMode: state.themeMode,
      language: state.language,
      remember: enabled,
      rememberEmail: enabled ? email : '',
    );
    final store = ref.read(preferencesStoreProvider);
    await store.write('remember', enabled.toString());
    await store.write('email', enabled ? email : '');
  }
}
