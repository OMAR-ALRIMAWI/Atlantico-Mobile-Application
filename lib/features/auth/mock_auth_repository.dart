import 'dart:async';
import 'auth_repository.dart';
import 'auth_session.dart';

/// Explicit demo/test implementation. Does not verify passwords or send email.
class MockAuthRepository implements AuthRepository {
  final _events = StreamController<AuthSession>.broadcast();
  final Set<String> _registered = {};
  AuthSession _session = const AuthSession();
  @override
  AuthSession get currentSession => _session;
  @override
  Stream<AuthSession> get sessions => _events.stream;
  void _emit(AuthSession session) {
    _session = session;
    _events.add(session);
  }

  @override
  Future<void> signIn(String email, String password) async => _emit(
    AuthSession(
      userId: 'demo-${email.toLowerCase()}',
      email: email,
      displayName: 'Alex',
    ),
  );
  @override
  Future<RegistrationResult> register(
    String email,
    String password,
    String name,
  ) async {
    if (!_registered.add(email.toLowerCase())) {
      throw StateError('This email already has a demo account. Please log in.');
    }
    _emit(
      AuthSession(
        userId: 'demo-${email.toLowerCase()}',
        email: email,
        displayName: name,
      ),
    );
    return RegistrationResult.signedIn;
  }

  @override
  Future<void> reset(String email) async {}
  @override
  Future<void> updatePassword(String password) async => signOut();
  @override
  Future<void> signOut() async => _emit(const AuthSession());
  Future<void> dispose() => _events.close();
}
