/// Application identity only. Tokens/passwords stay inside the auth SDK.
class AuthSession {
  const AuthSession({
    this.userId,
    this.email,
    this.displayName,
    this.recovering = false,
  });
  final String? userId, email, displayName;
  final bool recovering;
  bool get signedIn => userId != null;
}

enum RegistrationResult { signedIn, confirmationRequired }
