import 'auth_session.dart';

/// Backend-independent account/session operations.
abstract interface class AuthRepository {
  AuthSession get currentSession;
  Stream<AuthSession> get sessions;
  Future<void> signIn(String email, String password);
  Future<RegistrationResult> register(
    String email,
    String password,
    String name,
  );
  Future<void> reset(String email);
  Future<void> updatePassword(String password);
  Future<void> signOut();
}
