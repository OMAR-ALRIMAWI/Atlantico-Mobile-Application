enum FailureKind { validation, authentication, network, unavailable }

class AppFailure implements Exception {
  const AppFailure(this.kind, this.message);
  final FailureKind kind;
  final String message;
  @override
  String toString() => message;
}
