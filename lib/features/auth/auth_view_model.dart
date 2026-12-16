import '../notifications/push_notifications.dart';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_failure.dart';
import '../../core/preferences.dart';
import 'auth_providers.dart';
import 'auth_session.dart';
import 'session_view_model.dart';
import '../marketplace/view_model.dart';

String? requiredText(String? value) =>
    value == null || value.trim().isEmpty ? 'Please complete this field' : null;
String? displayNameValidator(String? value) =>
    value != null && value.trim().length >= 2 && value.trim().length <= 80
    ? null
    : 'Use a display name of 2–80 characters.';
String? emailValidator(String? value) =>
    value != null &&
        RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value.trim())
    ? null
    : 'Enter a valid email address';
String? passwordValidator(String? value) =>
    value != null && value.length >= 8 ? null : 'Use at least 8 characters';

final authProvider = NotifierProvider<AuthViewModel, AuthState>(
  AuthViewModel.new,
);

class AuthState {
  const AuthState({
    this.busy = false,
    this.error,
    this.resetComplete = false,
    this.resetDelayed = false,
    this.confirmationRequired = false,
    this.passwordUpdated = false,
  });
  final bool busy, resetComplete, confirmationRequired, passwordUpdated;
  final bool resetDelayed;
  final String? error;
}

class AuthViewModel extends Notifier<AuthState> {
  @override
  AuthState build() => const AuthState();
  String _message(Object error) => switch (error) {
    AppFailure() => error.message,
    StateError() => error.message.toString(),
    _ => 'Could not complete this operation. Please try again.',
  };
  Future<bool> submit({
    required String email,
    required String password,
    String? name,
    bool register = false,
    bool remember = false,
  }) async {
    if (state.busy) return false;
    state = const AuthState(busy: true);
    try {
      if (emailValidator(email) != null ||
          passwordValidator(password) != null ||
          (register && displayNameValidator(name) != null)) {
        throw const AppFailure(
          FailureKind.validation,
          'Check your email, password and display name.',
        );
      }
      final repository = ref.read(authRepositoryProvider);
      final result = register
          ? await repository.register(email.trim(), password, name!.trim())
          : null;
      if (!register) await repository.signIn(email.trim(), password);
      if (!ref.mounted) return false;
      ref.read(sessionProvider.notifier).synchronize();
      // Presentation bridge for existing demo listing/profile screens only.
      if (!ref.read(liveBackendProvider) &&
          ref.read(sessionProvider).signedIn) {
        ref
            .read(marketProvider.notifier)
            .account(name: name ?? ref.read(sessionProvider).displayName);
      }
      // Remember email is a preference; it does not control persisted SDK sessions.
      try {
        await ref
            .read(preferencesProvider.notifier)
            .remember(remember, email.trim());
      } catch (_) {
        /* Authentication still succeeded if device preferences fail. */
      }
      if (!ref.mounted) return false;
      state = AuthState(
        confirmationRequired: result == RegistrationResult.confirmationRequired,
      );
      return ref.read(sessionProvider).signedIn;
    } catch (error) {
      if (ref.mounted) state = AuthState(error: _message(error));
      return false;
    }
  }

  Future<void> reset(String email) async {
    if (state.busy) return;
    final address = email.trim();
    final invalid = emailValidator(address);
    if (invalid != null) {
      state = AuthState(error: invalid);
      return;
    }
    state = const AuthState(busy: true);
    // A UI deadline does not cancel Supabase or release its PKCE verifier.
    final delay = Timer(const Duration(seconds: 30), () {
      if (ref.mounted) state = const AuthState(busy: true, resetDelayed: true);
    });
    try {
      await ref.read(authRepositoryProvider).reset(address);
      if (ref.mounted) state = const AuthState(resetComplete: true);
    } catch (error) {
      if (ref.mounted) state = AuthState(error: _message(error));
    } finally {
      delay.cancel();
    }
  }

  Future<bool> changePassword(String password) async {
    if (state.busy) return false;
    state = const AuthState(busy: true);
    try {
      if (passwordValidator(password) != null) {
        throw const AppFailure(
          FailureKind.validation,
          'Use at least 8 characters.',
        );
      }
      await ref.read(authRepositoryProvider).updatePassword(password);
      if (!ref.mounted) return false;
      ref.read(sessionProvider.notifier).synchronize();
      state = const AuthState(passwordUpdated: true);
      return true;
    } catch (error) {
      if (ref.mounted) state = AuthState(error: _message(error));
      return false;
    }
  }

  Future<bool> signOut() async {
    if (state.busy) return false;
    state = const AuthState(busy: true);
    try {
      final push = ref.read(pushRuntimeProvider);
      await push?.beforeSignOut();
      if (!ref.mounted) return false;
      await ref.read(authRepositoryProvider).signOut();
      if (!ref.mounted) return false;
      ref.read(sessionProvider.notifier).synchronize();
      state = const AuthState();
      return true;
    } catch (error) {
      if (ref.mounted) {
        ref.read(pushRuntimeProvider)?.signOutFailed();
        state = AuthState(error: _message(error));
      }
      return false;
    }
  }

  void clear() {
    if (!state.busy) state = const AuthState();
  }
}
