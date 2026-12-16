import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../listings/listing_draft.dart';
import '../marketplace/view_model.dart';
import 'auth_providers.dart';
import 'auth_session.dart';
import '../categories/category_view_model.dart';

final sessionProvider = NotifierProvider<SessionViewModel, AuthSession>(
  SessionViewModel.new,
);

/// Identity authority; clears account-scoped prototype state on identity changes.
class SessionViewModel extends Notifier<AuthSession> {
  @override
  AuthSession build() {
    final repository = ref.watch(authRepositoryProvider);
    final subscription = repository.sessions.listen(
      _accept,
      onError: (Object error, StackTrace stack) {
        if (ref.mounted) _accept(repository.currentSession);
      },
    );
    ref.onDispose(subscription.cancel);
    return repository.currentSession;
  }

  void _accept(AuthSession next) {
    if (!ref.mounted) return;
    final changed = state.userId != next.userId;
    state = next;
    if (changed) {
      ref.invalidate(categorySourceProvider);
      ref.invalidate(categoryQueryProvider);
      ref.invalidate(marketProvider);
      ref.invalidate(listingDraftProvider);
    }
  }

  void synchronize() =>
      _accept(ref.read(authRepositoryProvider).currentSession);
}
