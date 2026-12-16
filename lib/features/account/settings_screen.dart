import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/localization.dart';
import '../../core/preferences.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../auth/auth_view_model.dart';
import '../auth/auth_providers.dart';
import '../auth/session_view_model.dart';
import 'live_edit_profile_screen.dart';
import '../marketplace/mock_repository.dart';
import '../marketplace/view_model.dart';
import '../notifications/notification_widgets.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(marketProvider);
    final prefs = ref.watch(preferencesProvider);
    return Scaffold(
      appBar: AppBar(title: const UiText('Settings')),
      body: PageBody(
        children: [
          const SectionTitle('Appearance'),
          DropdownButtonFormField<ThemeMode>(
            key: ValueKey('theme-${prefs.themeMode.name}'),
            initialValue: prefs.themeMode,
            decoration: InputDecoration(labelText: context.tr('Theme')),
            items: ThemeMode.values
                .map(
                  (mode) => DropdownMenuItem(
                    value: mode,
                    child: UiText(switch (mode) {
                      ThemeMode.system => 'System',
                      ThemeMode.light => 'Light',
                      ThemeMode.dark => 'Dark',
                    }),
                  ),
                )
                .toList(),
            onChanged: (mode) {
              if (mode != null) {
                ref.read(preferencesProvider.notifier).theme(mode);
              }
            },
          ),
          const SizedBox(height: 12),
          UiText(
            'Your theme preference is saved on this device.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SectionTitle('Notifications'),
          if (ref.watch(liveBackendProvider))
            const PushPreferenceTile()
          else
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const UiText('Demo notifications'),
              value: s.notifications,
              onChanged: (v) =>
                  ref.read(marketProvider.notifier).settings(notifications: v),
            ),
          const SectionTitle('Language'),
          DropdownButtonFormField<AppLanguage>(
            key: ValueKey('language-${prefs.language.code}'),
            initialValue: prefs.language,
            decoration: InputDecoration(
              labelText: context.tr('Preferred language'),
            ),
            items: AppLanguage.values
                .map(
                  (language) => DropdownMenuItem(
                    value: language,
                    child: Text(language.nativeName),
                  ),
                )
                .toList(),
            onChanged: (language) {
              if (language != null) {
                ref.read(preferencesProvider.notifier).language(language);
              }
            },
          ),
          const SectionTitle('About'),
          const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.info_outline),
            title: UiText('Atlantiko UI prototype'),
            subtitle: UiText('Version 0.2.0 · Local demo data'),
          ),
          if (!ref.watch(liveBackendProvider))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.delete_outline, color: Tokens.primary),
              title: const UiText('Delete demo account'),
              onTap: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (dialog) => AlertDialog(
                    title: const UiText('Delete your demo account?'),
                    content: const UiText(
                      'This resets your local profile, listings, favorites and conversations. Your theme preference is kept.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialog, false),
                        child: const UiText('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(dialog, true),
                        child: const UiText('Delete'),
                      ),
                    ],
                  ),
                );
                if (confirmed == true) {
                  await ref.read(authProvider.notifier).signOut();
                  await ref
                      .read(preferencesProvider.notifier)
                      .remember(false, '');
                  ref.invalidate(marketProvider);
                  if (context.mounted) context.go('/login');
                }
              },
            ),
        ],
      ),
    );
  }
}

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});
  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final form = GlobalKey<FormState>();
  late final TextEditingController name;
  late String area;
  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: ref.read(marketProvider).name);
    area = ref.read(marketProvider).location == allNeighborhoods
        ? 'Gombe'
        : ref.read(marketProvider).location;
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ref.watch(liveBackendProvider)
      ? LiveEditProfileScreen(key: ValueKey(ref.watch(sessionProvider).userId))
      : Scaffold(
          appBar: AppBar(title: const UiText('Personal information')),
          body: Form(
            key: form,
            child: PageBody(
              children: [
                const Center(
                  child: CircleAvatar(
                    radius: 40,
                    backgroundColor: Tokens.primary,
                    child: Icon(
                      Icons.person_outline,
                      color: Tokens.white,
                      size: 46,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: name,
                  validator: context.localizedValidator(requiredText),
                  decoration: InputDecoration(
                    labelText: context.tr('Display name'),
                  ),
                ),
                const SizedBox(height: 18),
                DropdownButtonFormField<String>(
                  initialValue: area,
                  decoration: InputDecoration(
                    labelText: context.tr('Neighborhood'),
                  ),
                  items: MockMarketplaceRepository.areas
                      .map((a) => DropdownMenuItem(value: a, child: Text(a)))
                      .toList(),
                  onChanged: (v) => area = v!,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () {
                    if (!form.currentState!.validate()) return;
                    ref
                        .read(marketProvider.notifier)
                        .account(name: name.text.trim());
                    ref.read(marketProvider.notifier).location(area);
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go('/profile');
                    }
                  },
                  child: const UiText('Save changes'),
                ),
              ],
            ),
          ),
        );
}
