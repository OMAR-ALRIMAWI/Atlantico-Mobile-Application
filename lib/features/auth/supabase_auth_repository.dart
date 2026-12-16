import 'package:supabase_flutter/supabase_flutter.dart' as sdk;
import '../../core/app_failure.dart';
import 'auth_repository.dart';
import 'auth_session.dart';
import 'recovery_coordinator.dart';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(
    this.client, {
    required this.redirectUrl,
    this.recovery,
  });
  final sdk.SupabaseClient client;
  final String redirectUrl;
  final RecoveryCoordinator? recovery;
  bool _recovering = false;
  AuthSession _snapshot(sdk.Session? session) {
    if (session == null || session.isExpired) return const AuthSession();
    final name = session.user.userMetadata?['display_name'];
    return AuthSession(
      userId: session.user.id,
      email: session.user.email,
      displayName: name is String ? name : null,
      recovering: _recovering || (recovery?.isVerifiedFor(session) ?? false),
    );
  }

  @override
  AuthSession get currentSession => _snapshot(client.auth.currentSession);
  @override
  Stream<AuthSession> get sessions => client.auth.onAuthStateChange.map((
    event,
  ) {
    if (event.event == sdk.AuthChangeEvent.passwordRecovery) _recovering = true;
    if (event.event == sdk.AuthChangeEvent.signedOut ||
        event.event == sdk.AuthChangeEvent.signedIn) {
      _recovering = false;
    }
    return _snapshot(event.session);
  });
  Future<T> _run<T>(
    Future<T> Function() operation, {
    bool passwordReset = false,
  }) async {
    try {
      return await operation();
    } on AppFailure {
      rethrow;
    } on sdk.AuthRetryableFetchException catch (error) {
      final status = int.tryParse(error.statusCode ?? '');
      if (status != null && status >= 500) {
        throw AppFailure(
          FailureKind.unavailable,
          passwordReset
              ? 'Password reset is temporarily unavailable. Try again later.'
              : 'Authentication service is temporarily unavailable. Please try again.',
        );
      }
      if (passwordReset) {
        throw const AppFailure(
          FailureKind.network,
          'We could not confirm the reset request. Check your inbox and connection before requesting another email.',
        );
      }
      throw const AppFailure(
        FailureKind.network,
        'Could not connect. Check your connection and try again.',
      );
    } on sdk.AuthException catch (error) {
      if (passwordReset &&
          (error.statusCode == '429' ||
              error.code == 'over_email_send_rate_limit' ||
              error.code == 'over_request_rate_limit')) {
        throw const AppFailure(
          FailureKind.unavailable,
          'Too many reset requests. Wait before requesting another email.',
        );
      }
      if (passwordReset && error.code == 'email_address_not_authorized') {
        throw const AppFailure(
          FailureKind.unavailable,
          'Email delivery is restricted. Contact support for help resetting your password.',
        );
      }
      throw AppFailure(FailureKind.authentication, switch (error.code) {
        'invalid_credentials' => 'Email or password is incorrect.',
        'email_not_confirmed' => 'Confirm your email before signing in.',
        'over_email_send_rate_limit' || 'over_request_rate_limit' =>
          'Too many attempts. Please wait and try again.',
        'weak_password' => 'Choose a stronger password.',
        'same_password' => 'Choose a different password.',
        'otp_expired' ||
        'flow_state_expired' ||
        'flow_state_not_found' => recoveryErrorMessage(error.code),
        'session_not_found' || 'session_expired' || 'refresh_token_not_found' =>
          'Your recovery session has expired. Request a new recovery link.',
        _ => 'Could not complete authentication. Please try again.',
      });
    } catch (_) {
      throw const AppFailure(
        FailureKind.unavailable,
        'Could not complete authentication. Please try again.',
      );
    }
  }

  @override
  Future<void> signIn(String email, String password) => _run(() async {
    await client.auth.signInWithPassword(email: email, password: password);
  });
  @override
  Future<RegistrationResult> register(
    String email,
    String password,
    String name,
  ) => _run(() async {
    final result = await client.auth.signUp(
      email: email,
      password: password,
      data: {'display_name': name},
      emailRedirectTo: redirectUrl,
    );
    return result.session == null
        ? RegistrationResult.confirmationRequired
        : RegistrationResult.signedIn;
  });
  @override
  Future<void> reset(String email) => _run(
    () => client.auth.resetPasswordForEmail(email, redirectTo: redirectUrl),
    passwordReset: true,
  );
  @override
  Future<void> updatePassword(String password) => _run(() async {
    final session = client.auth.currentSession;
    if (session == null ||
        session.isExpired ||
        !(_recovering || (recovery?.isVerifiedFor(session) ?? false))) {
      throw const AppFailure(
        FailureKind.authentication,
        'Open a valid recovery link before choosing a new password.',
      );
    }
    await client.auth.updateUser(sdk.UserAttributes(password: password));
    _recovering = false;
    try {
      await client.auth.signOut(scope: sdk.SignOutScope.local);
    } on sdk.AuthException {
      // The SDK clears the local session before requesting remote revocation.
      // If that remote step fails, the password update has still succeeded.
      if (client.auth.currentSession != null) rethrow;
    }
  });
  @override
  Future<void> signOut() =>
      _run(() => client.auth.signOut(scope: sdk.SignOutScope.local));
}
