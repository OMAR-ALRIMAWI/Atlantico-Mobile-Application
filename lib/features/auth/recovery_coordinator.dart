import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart' as sdk;
import 'auth_callback.dart';

enum RecoveryStatus { idle, verifying, ready, failed }

class RecoverySnapshot {
  const RecoverySnapshot(this.status, [this.message]);
  final RecoveryStatus status;
  final String? message;
}

/// Retains early SDK recovery events without retaining callback URLs or tokens.
/// The SDK alone verifies links, exchanges codes and persists Auth sessions.
class RecoveryCoordinator {
  RecoverySnapshot _snapshot = const RecoverySnapshot(RecoveryStatus.idle);
  RecoverySnapshot get snapshot => _snapshot;
  final _events = StreamController<RecoverySnapshot>.broadcast();
  Stream<RecoverySnapshot> get changes => _events.stream;
  sdk.SupabaseClient? _client;
  StreamSubscription<sdk.AuthState>? _subscription;
  Timer? _verificationTimeout;
  String? _verifiedUserId;
  bool _cancelled = false, _disposed = false;
  bool isVerifiedFor(sdk.Session? session) =>
      session != null &&
      !session.isExpired &&
      session.user.id == _verifiedUserId;
  void _set(RecoveryStatus status, [String? message]) {
    if (_disposed) return;
    _snapshot = RecoverySnapshot(status, message);
    _events.add(_snapshot);
  }

  void bind(sdk.SupabaseClient client) {
    if (identical(_client, client)) return;
    _subscription?.cancel();
    _client = client;
    _subscription = client.auth.onAuthStateChange.listen(
      (event) {
        if (event.event == sdk.AuthChangeEvent.passwordRecovery) {
          _verificationTimeout?.cancel();
          if (event.session == null || event.session!.isExpired) {
            _set(
              RecoveryStatus.failed,
              'This recovery link is no longer valid. Request a new link.',
            );
            return;
          }
          _verifiedUserId = event.session!.user.id;
          if (_cancelled) {
            unawaited(cancel());
            return;
          }
          _set(RecoveryStatus.ready);
        } else if (event.event == sdk.AuthChangeEvent.signedOut) {
          _verifiedUserId = null;
          if (_snapshot.status == RecoveryStatus.ready || _cancelled) {
            _set(RecoveryStatus.idle);
          }
        } else if (event.event == sdk.AuthChangeEvent.signedIn) {
          _verifiedUserId = null;
          // Signup/OAuth callbacks must not become password recovery sessions.
          _verificationTimeout?.cancel();
          if (_snapshot.status == RecoveryStatus.verifying ||
              _snapshot.status == RecoveryStatus.ready) {
            _set(RecoveryStatus.idle);
          }
        }
      },
      onError: (Object error, StackTrace _) {
        if (_snapshot.status == RecoveryStatus.verifying ||
            _snapshot.status == RecoveryStatus.ready) {
          _verificationTimeout?.cancel();
          final code = error is sdk.AuthException ? error.code : null;
          _set(RecoveryStatus.failed, recoveryErrorMessage(code));
        }
      },
    );
  }

  /// Verifies the email code without a browser-local PKCE verifier.
  Future<String?> verifyEmailCode(String email, String code) async {
    final client = _client;
    if (client == null) {
      return 'Password recovery is unavailable. Try again later.';
    }
    _cancelled = false;
    try {
      final response = await client.auth.verifyOTP(
        email: email,
        token: code,
        type: sdk.OtpType.recovery,
      );
      return response.session == null || response.session!.isExpired
          ? 'The code could not be verified. Request new reset instructions.'
          : null;
    } on sdk.AuthRetryableFetchException {
      return 'Could not confirm the code. Check your connection and try again.';
    } on sdk.AuthException catch (error) {
      if (error.statusCode == '429') {
        return 'Too many attempts. Wait before trying again.';
      }
      return 'This code is invalid, expired, or already used. Request new reset instructions.';
    } catch (_) {
      return 'Could not verify the code. Try again later.';
    }
  }

  /// Called by the SDK's callback predicate BEFORE it handles the link. This
  /// captures cold-start errors/events before the widget repositories exist.
  bool acceptCallback(Uri uri, {bool allowWebCallback = false}) {
    if (!isNativeAuthCallback(uri) && !allowWebCallback) return false;
    if (_snapshot.status == RecoveryStatus.verifying) return false;
    try {
      final parameters = {
        ...uri.queryParameters,
        ...Uri.splitQueryString(uri.fragment),
      };
      final hasAuth = [
        'code',
        'access_token',
        'error',
        'error_code',
        'error_description',
      ].any(parameters.containsKey);
      if (!hasAuth) {
        _set(
          RecoveryStatus.failed,
          'This recovery link is incomplete. Request a new link.',
        );
        return false;
      }
      _cancelled = false;
      _verificationTimeout?.cancel();
      if (parameters.containsKey('error') ||
          parameters.containsKey('error_code')) {
        _set(
          RecoveryStatus.failed,
          recoveryErrorMessage(parameters['error_code'] ?? parameters['error']),
        );
      } else {
        _set(RecoveryStatus.verifying);
        _verificationTimeout = Timer(const Duration(seconds: 30), () {
          _set(
            RecoveryStatus.verifying,
            'Verification is taking longer than expected. Please wait or return to sign in.',
          );
        });
      }
      return true;
    } on FormatException {
      _set(
        RecoveryStatus.failed,
        'This recovery link is invalid. Request a new link.',
      );
      return false;
    }
  }

  Future<bool> cancel() async {
    _cancelled = true;
    _verificationTimeout?.cancel();
    try {
      if (isVerifiedFor(_client?.auth.currentSession)) {
        await _client!.auth.signOut(scope: sdk.SignOutScope.local);
      }
      _verifiedUserId = null;
      _set(RecoveryStatus.idle);
      return true;
    } catch (_) {
      _set(
        RecoveryStatus.failed,
        'Could not close recovery. Check your connection and try again.',
      );
      return false;
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    _verificationTimeout?.cancel();
    await _subscription?.cancel();
    await _events.close();
  }
}

String recoveryErrorMessage(String? code) => switch (code) {
  'otp_expired' || 'flow_state_expired' || 'flow_state_not_found' =>
    'This recovery link has expired or has already been used. Request a new link.',
  'access_denied' =>
    'Password recovery was cancelled or the link is invalid. Request a new link.',
  _ =>
    'This recovery link could not be verified. Open the newest email on the device or browser that requested it, or request new reset instructions.',
};
