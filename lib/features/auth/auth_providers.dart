import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_repository.dart';
import 'mock_auth_repository.dart';
import 'supabase_auth_repository.dart';
import 'auth_callback.dart';
import 'recovery_providers.dart';

// main.dart explicitly selects live mode or the requested demo mode.
// Directly constructed widget/unit tests use the demo composition.
final liveBackendProvider = Provider<bool>((ref) => false);
final supabaseClientProvider = Provider<SupabaseClient>(
  (ref) => throw StateError('Supabase is not initialized.'),
);

/// Composition point: ViewModels depend on the contract, not its implementation.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  if (ref.watch(liveBackendProvider)) {
    final client = ref.watch(supabaseClientProvider);
    final recovery = ref.watch(recoveryCoordinatorProvider);
    recovery.bind(client);
    return SupabaseAuthRepository(
      client,
      recovery: recovery,
      redirectUrl: kIsWeb ? webAuthRedirect(Uri.base) : nativeAuthCallback,
    );
  }
  final repository = MockAuthRepository();
  ref.onDispose(repository.dispose);
  return repository;
});
