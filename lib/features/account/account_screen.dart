import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../auth/auth_view_model.dart';
import '../auth/auth_providers.dart';
import '../auth/session_view_model.dart';
import '../marketplace/view_model.dart';
import 'profile_view_model.dart';
import '../../core/localization.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final profile = ref.watch(profileProvider);
    final displayName = !ref.watch(liveBackendProvider)
        ? ref.watch(marketProvider.select((s) => s.name))
        : profile.asData?.value?.displayName ??
              session.displayName ??
              context.tr(session.signedIn ? 'Your account' : 'Guest');
    return PageBody(
      children: [
        Row(
          children: [
            Expanded(
              child: UiText(
                'Account',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            IconButton(
              tooltip: context.tr('Favorites'),
              onPressed: () => context.push('/favorites'),
              icon: const Icon(Icons.favorite_border),
            ),
            IconButton(
              tooltip: context.tr('Notifications'),
              onPressed: () => context.push('/notifications'),
              icon: const Icon(Icons.notifications_outlined),
            ),
          ],
        ),
        const SizedBox(height: 15),
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => context.push('/info/benefits'),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Tokens.purpleDark, Tokens.purple],
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome, color: Tokens.white, size: 36),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const UiText(
                        'More possibilities with Atlantiko',
                        style: TextStyle(
                          color: Tokens.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 5),
                      const UiText(
                        'Discover the tools that help you sell.',
                        style: TextStyle(color: Tokens.white, fontSize: 11),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Tokens.white,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const UiText(
                          'Explore your benefits',
                          style: TextStyle(
                            color: Tokens.purple,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: ListTile(
            contentPadding: const EdgeInsets.all(14),
            leading: CircleAvatar(
              radius: 26,
              backgroundColor: Tokens.primary,
              foregroundColor: Tokens.white,
              child: Text(
                displayName.isEmpty ? 'A' : displayName[0],
                style: const TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            title: Text(
              displayName,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            subtitle: UiText(
              session.signedIn
                  ? 'View and edit your profile'
                  : 'Guest profile · explore or log in',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/edit-profile'),
          ),
        ),
        if (session.signedIn && profile.isLoading && !profile.hasValue)
          const ContentPlaceholder(),
        if (session.signedIn && profile.hasError)
          ListTile(
            title: const UiText('Your profile could not be loaded.'),
            subtitle: UiText(profile.error.toString()),
            trailing: TextButton(
              onPressed: () => ref.invalidate(profileProvider),
              child: const UiText('Retry'),
            ),
          ),
        if (session.signedIn &&
            profile.hasValue &&
            profile.asData?.value == null)
          TextButton(
            onPressed: () => context.push('/edit-profile'),
            child: const UiText('Complete your profile'),
          ),
        const SectionTitle('Listings & visibility'),
        _AccountRow(
          Icons.confirmation_number_outlined,
          'My coupons',
          '/info/coupons',
        ),
        _AccountRow(Icons.campaign_outlined, 'Campaign center', '/campaigns'),
        _AccountRow(
          Icons.auto_awesome_outlined,
          'Selling benefits',
          '/info/benefits',
        ),
        const SectionTitle('My activity'),
        _AccountRow(
          Icons.shopping_bag_outlined,
          'My purchases & sales',
          '/activity',
        ),
        _AccountRow(Icons.local_offer_outlined, 'My offers', '/offers'),
        _AccountRow(
          Icons.assignment_outlined,
          'My service requests',
          '/requests',
        ),
        const SectionTitle('Your preferences'),
        _AccountRow(
          Icons.person_outline,
          'Personal information',
          '/edit-profile',
        ),
        _AccountRow(Icons.settings_outlined, 'Settings', '/settings'),
        _AccountRow(Icons.help_outline, 'Help & support', '/info/help'),
        _AccountRow(
          Icons.privacy_tip_outlined,
          'Privacy & terms',
          '/info/terms',
        ),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: ref.watch(authProvider).busy
              ? null
              : () async {
                  if (!session.signedIn) {
                    context.go('/login');
                    return;
                  }
                  final success = await ref
                      .read(authProvider.notifier)
                      .signOut();
                  if (!context.mounted) return;
                  if (success) {
                    context.go('/login');
                  } else {
                    feedback(
                      context,
                      ref.read(authProvider).error ?? 'Could not sign out.',
                    );
                  }
                },
          icon: const Icon(Icons.logout),
          label: UiText(session.signedIn ? 'Log out' : 'Log in / Register'),
        ),
      ],
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow(this.icon, this.title, this.route);
  final IconData icon;
  final String title, route;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Card(
      child: ListTile(
        leading: Icon(icon, size: 22),
        title: UiText(
          title,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        trailing: const Icon(Icons.chevron_right, size: 19),
        onTap: () => context.push(route),
      ),
    ),
  );
}
