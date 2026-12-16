import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/widgets.dart';
import 'auth_view_model.dart';
import 'recovery_providers.dart';
import '../../core/localization.dart';

class PasswordUpdateScreen extends ConsumerStatefulWidget {
  const PasswordUpdateScreen({super.key});
  @override
  ConsumerState<PasswordUpdateScreen> createState() =>
      _PasswordUpdateScreenState();
}

class _PasswordUpdateScreenState extends ConsumerState<PasswordUpdateScreen> {
  final form = GlobalKey<FormState>();
  final password = TextEditingController();
  final confirm = TextEditingController();
  @override
  void dispose() {
    password.dispose();
    confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(authProvider);
    Future<void> cancel(String destination) async {
      if (state.busy) return;
      if (!await ref.read(authProvider.notifier).signOut()) return;
      if (!await ref.read(recoveryCoordinatorProvider).cancel()) return;
      if (context.mounted) {
        ref.read(authProvider.notifier).clear();
        context.go(destination);
      }
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) cancel('/login');
      },
      child: Scaffold(
        appBar: AppBar(
          title: const UiText('Choose a new password'),
          leading: BackButton(
            onPressed: state.busy ? null : () => cancel('/login'),
          ),
        ),
        body: Form(
          key: form,
          child: PageBody(
            children: [
              TextFormField(
                key: const ValueKey('recovery-password'),
                controller: password,
                obscureText: true,
                validator: context.localizedValidator(passwordValidator),
                decoration: InputDecoration(
                  labelText: context.tr('New password'),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const ValueKey('recovery-confirm'),
                controller: confirm,
                obscureText: true,
                validator: (value) => value == password.text
                    ? null
                    : context.tr('Passwords do not match'),
                decoration: InputDecoration(
                  labelText: context.tr('Confirm password'),
                ),
              ),
              if (state.error != null) UiText(state.error!),
              FilledButton(
                onPressed: state.busy
                    ? null
                    : () async {
                        if (!form.currentState!.validate()) return;
                        if (await ref
                                .read(authProvider.notifier)
                                .changePassword(password.text) &&
                            context.mounted) {
                          context.go('/login');
                        }
                      },
                child: UiText(state.busy ? 'Saving…' : 'Update password'),
              ),
              TextButton(
                onPressed: state.busy ? null : () => cancel('/forgot-password'),
                child: const UiText('Request a new link'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
