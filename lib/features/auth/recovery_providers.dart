import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'recovery_coordinator.dart';

final recoveryCoordinatorProvider = Provider<RecoveryCoordinator>((ref) {
  final coordinator = RecoveryCoordinator();
  ref.onDispose(coordinator.dispose);
  return coordinator;
});
final recoveryStateProvider =
    NotifierProvider<RecoveryViewModel, RecoverySnapshot>(
      RecoveryViewModel.new,
    );

class RecoveryViewModel extends Notifier<RecoverySnapshot> {
  @override
  RecoverySnapshot build() {
    final coordinator = ref.watch(recoveryCoordinatorProvider);
    final subscription = coordinator.changes.listen((snapshot) {
      if (ref.mounted) state = snapshot;
    });
    ref.onDispose(subscription.cancel);
    return coordinator.snapshot;
  }
}
