import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/widgets.dart';
import 'recovery_providers.dart';
import 'recovery_coordinator.dart';
import 'auth_view_model.dart';
import '../../core/localization.dart';

class RecoveryLinkScreen extends ConsumerWidget {
  const RecoveryLinkScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(recoveryStateProvider);
    final waiting = state.status == RecoveryStatus.verifying;
    Future<void> leave(String route) async {
      if (await ref.read(recoveryCoordinatorProvider).cancel() &&
          context.mounted) {
        ref.read(authProvider.notifier).clear();
        context.go(route);
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const UiText('Password recovery'),
        automaticallyImplyLeading: false,
      ),
      body: PageBody(
        children: [
          if (waiting) const LinearProgressIndicator(),
          Text(
            context.tr(
              state.message ??
                  (waiting
                      ? 'Verifying your recovery link…'
                      : 'Request a new recovery link.'),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: waiting ? null : () => leave('/forgot-password'),
            child: const UiText('Request a new link'),
          ),
          TextButton(
            onPressed: () => leave('/login'),
            child: const UiText('Back to sign in'),
          ),
        ],
      ),
    );
  }
}
