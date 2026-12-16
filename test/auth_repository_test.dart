import 'package:atlantiko/features/auth/auth_providers.dart';
import 'package:atlantiko/features/auth/mock_auth_repository.dart';
import 'package:atlantiko/features/auth/auth_view_model.dart';
import 'package:atlantiko/features/auth/session_view_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class RejectingAuthRepository extends MockAuthRepository {
  @override
  Future<void> signIn(String email, String password) async {
    throw StateError('Account unavailable');
  }

  @override
  Future<void> reset(String email) async {
    throw StateError('Reset unavailable');
  }
}

void main() {
  test('injected auth failure does not mark the user signed in', () async {
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(RejectingAuthRepository()),
      ],
    );
    addTearDown(container.dispose);

    final result = await container
        .read(authProvider.notifier)
        .submit(email: 'member@example.com', password: 'test-password');

    expect(result, isFalse);
    expect(container.read(authProvider).busy, isFalse);
    expect(container.read(authProvider).error, 'Account unavailable');
    expect(container.read(sessionProvider).signedIn, isFalse);
  });

  test('injected reset failure never reports success', () async {
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(RejectingAuthRepository()),
      ],
    );
    addTearDown(container.dispose);

    await container.read(authProvider.notifier).reset('member@example.com');

    expect(container.read(authProvider).busy, isFalse);
    expect(container.read(authProvider).resetComplete, isFalse);
    expect(container.read(authProvider).error, isNotNull);
  });
}
