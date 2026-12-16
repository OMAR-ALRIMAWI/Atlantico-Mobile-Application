import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/widgets.dart';
import '../auth/auth_view_model.dart';
import 'profile_view_model.dart';
import '../../core/localization.dart';

class LiveEditProfileScreen extends ConsumerStatefulWidget {
  const LiveEditProfileScreen({super.key});
  @override
  ConsumerState<LiveEditProfileScreen> createState() =>
      _LiveEditProfileScreenState();
}

class _LiveEditProfileScreenState extends ConsumerState<LiveEditProfileScreen> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  String? areaId;
  bool hydrated = false, saving = false;
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider);
    final areas = ref.watch(profileAreasProvider);
    final active =
        profile.asData?.value?.accountStatus == null ||
        profile.asData?.value?.accountStatus == 'active';
    if (!hydrated && profile.hasValue) {
      final value = profile.asData?.value;
      name.text = value?.displayName ?? '';
      areaId = value?.areaId;
      hydrated = true;
    }
    return Scaffold(
      appBar: AppBar(title: const UiText('Personal information')),
      body: Form(
        key: form,
        child: PageBody(
          children: [
            if (profile.isLoading && !hydrated) const LinearProgressIndicator(),
            if (profile.hasError) ...[
              UiText(profile.error.toString()),
              TextButton(
                onPressed: () => ref.invalidate(profileProvider),
                child: const UiText('Retry loading profile'),
              ),
            ],
            if (hydrated) ...[
              if (!active)
                const UiText(
                  'Profile changes are unavailable for this account.',
                ),
              TextFormField(
                controller: name,
                validator: context.localizedValidator(displayNameValidator),
                decoration: InputDecoration(
                  labelText: context.tr('Display name'),
                ),
              ),
              const SizedBox(height: 18),
              areas.when(
                data: (items) => DropdownButtonFormField<String>(
                  key: ValueKey('area-$areaId'),
                  initialValue: items.any((a) => a.id == areaId)
                      ? areaId
                      : null,
                  decoration: InputDecoration(
                    labelText: context.tr('Neighborhood (optional)'),
                  ),
                  items: items
                      .map(
                        (a) =>
                            DropdownMenuItem(value: a.id, child: Text(a.name)),
                      )
                      .toList(),
                  onChanged: (value) => areaId = value,
                ),
                error: (_, _) => TextButton(
                  onPressed: () => ref.invalidate(profileAreasProvider),
                  child: const UiText('Retry loading neighborhoods'),
                ),
                loading: () => const LinearProgressIndicator(),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: saving || !active
                    ? null
                    : () async {
                        if (!form.currentState!.validate()) return;
                        setState(() => saving = true);
                        final saved = await ref
                            .read(profileProvider.notifier)
                            .save(name.text, areaId);
                        if (!mounted || !context.mounted) return;
                        setState(() => saving = false);
                        if (saved) {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go('/profile');
                          }
                        }
                      },
                child: UiText(saving ? 'Saving…' : 'Save changes'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
