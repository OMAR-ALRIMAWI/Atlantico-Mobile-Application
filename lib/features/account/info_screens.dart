import '../auth/auth_providers.dart';
import '../notifications/notification_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../marketplace/models.dart';
import '../marketplace/view_model.dart';
import '../../core/localization.dart';

abstract final class InfoFixtures {
  static const pages = {
    'coupons': (
      'My coupons',
      'A little something for later.',
      'DEMO10 is a sample coupon for stakeholder previews. There is no checkout or live coupon redemption.',
    ),
    'benefits': (
      'Selling benefits',
      'Your skills. Your things. More possibilities.',
      'Publish photo listings, connect with local buyers, and preview featured placement. There are no paid plans or subscriptions in this prototype.',
    ),
    'allowance': (
      'Listing allowance',
      'Room for your next great listing.',
      'Demo accounts can create listings without a purchase. Listing limits and paid packages are not active in this prototype.',
    ),
    'help': (
      'Help & support',
      'How can we help?',
      'Browse the answers below. Live customer support will be connected in a future phase.',
    ),
    'terms': (
      'Privacy & terms',
      'A clear start.',
      'This is a local UI demonstration. No real payments, identity verification, or server authentication take place. Theme choice and remembered email are stored on this device. Uploaded photos stay in the running demo; do not use sensitive photos. Public listings show only a selected neighborhood. These notes describe this prototype; final launch terms will be supplied by the operator.',
    ),
  };
  static const faq = [
    (
      'How do I post a listing?',
      'Tap the central camera button. Add photos, choose a category, complete the details, then preview and publish.',
    ),
    (
      'Where are my listings?',
      'Open My Listings in the floating navigation bar. You can edit, mark sold, move to pending, reactivate, or delete your own demo listings.',
    ),
    (
      'Are payments available?',
      'No. Agree details in a conversation. Payment functionality is outside this UI phase.',
    ),
    (
      'How do I change the theme?',
      'Go to Account, then Settings. Choose System, Light, or Dark. The preference is saved on this device.',
    ),
  ];
}

class InfoScreen extends StatelessWidget {
  const InfoScreen({super.key, required this.topic});
  final String topic;
  @override
  Widget build(BuildContext context) {
    final content = InfoFixtures.pages[topic] ?? InfoFixtures.pages['help']!;
    return Scaffold(
      appBar: AppBar(title: UiText(content.$1)),
      body: PageBody(
        children: [
          const Brand(width: 150),
          const SizedBox(height: 30),
          UiText(content.$2, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 18),
          UiText(content.$3, style: const TextStyle(height: 1.7)),
          if (topic == 'coupons') ...[
            const SizedBox(height: 24),
            Card(
              child: ListTile(
                leading: const Icon(
                  Icons.confirmation_number_outlined,
                  color: Tokens.primary,
                ),
                title: const Text('DEMO10'),
                subtitle: const UiText('Sample coupon · not redeemable'),
                trailing: IconButton(
                  tooltip: context.tr('Copy demo code'),
                  onPressed: () {
                    Clipboard.setData(const ClipboardData(text: 'DEMO10'));
                    feedback(context, 'Demo code copied.');
                  },
                  icon: const Icon(Icons.copy),
                ),
              ),
            ),
          ],
          if (topic == 'help')
            ...InfoFixtures.faq.map(
              (p) => ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: UiText(p.$1),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 18),
                    child: UiText(p.$2),
                  ),
                ],
              ),
            ),
          if (topic == 'benefits' || topic == 'allowance') ...[
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => context.go('/create'),
              child: const UiText('Create a listing'),
            ),
          ],
        ],
      ),
    );
  }
}

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(liveBackendProvider)) return const NotificationInbox();
    final enabled = ref.watch(marketProvider).notifications;
    return Scaffold(
      appBar: AppBar(title: const UiText('Notifications')),
      body: PageBody(
        children: [
          if (!enabled)
            const Card(
              child: ListTile(
                leading: Icon(Icons.notifications_off_outlined),
                title: UiText('Demo notifications are paused'),
              ),
            ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const CircleAvatar(
                child: Icon(Icons.waving_hand_outlined),
              ),
              title: const UiText('Welcome to Atlantiko'),
              subtitle: const UiText(
                'Discover your neighborhood’s next great find.',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go('/home'),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.shield_outlined)),
              title: const UiText('Connect with confidence'),
              subtitle: const UiText(
                'Read our tips before meeting a buyer or provider.',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/info/help'),
            ),
          ),
        ],
      ),
    );
  }
}

class ActivityScreen extends ConsumerWidget {
  const ActivityScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sold = ref
        .watch(marketProvider)
        .listings
        .where(
          (l) => l.id.startsWith('local-') && l.status == ListingStatus.sold,
        )
        .toList();
    return Scaffold(
      appBar: AppBar(title: const UiText('My purchases & sales')),
      body: PageBody(
        children: [
          const SectionTitle('Purchases'),
          const EmptyState(
            Icons.shopping_bag_outlined,
            'No purchases yet',
            'Your completed marketplace activity will appear here.',
          ),
          const SectionTitle('Sales'),
          if (sold.isEmpty)
            const UiText('Mark one of your listings as sold to see it here.'),
          ...sold.map(
            (l) => Card(
              child: ListTile(
                title: Text(l.title),
                subtitle: Text(
                  '${l.priceLabelFor(context.tr)} · ${context.tr('Sold')}',
                ),
                onTap: () => context.push('/listing/${l.id}'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
