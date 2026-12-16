import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_failure.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../auth/auth_providers.dart';
import '../marketplace/models.dart';
import '../marketplace/view_model.dart';
import 'owner_listing_providers.dart';
import '../../core/localization.dart';

class MyListingsScreen extends ConsumerStatefulWidget {
  const MyListingsScreen({super.key});

  @override
  ConsumerState<MyListingsScreen> createState() => _MyListingsScreenState();
}

class _MyListingsScreenState extends ConsumerState<MyListingsScreen> {
  ListingStatus status = ListingStatus.active;
  String? actionId;
  String? actionError;

  Future<void> _run(String id, Future<void> Function() action) async {
    setState(() {
      actionId = id;
      actionError = null;
    });
    try {
      await action();
    } on AppFailure catch (error) {
      if (mounted) setState(() => actionError = error.message);
    } finally {
      if (mounted) setState(() => actionId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final listings = ref.watch(myListingsProvider);
    Widget loadFailure() =>
        _LoadFailure(onRetry: () => ref.invalidate(myListingsProvider));
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const _ListingsHeader(),
          const TabBar(
            tabs: [
              Tab(child: UiText('My Listings')),
              Tab(child: UiText('Campaign Center')),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                listings.hasError && !listings.hasValue
                    ? loadFailure()
                    : listings.when(
                        loading: () => const Align(
                          alignment: Alignment.topCenter,
                          child: ContentPlaceholder(
                            key: ValueKey('my-ads-loading'),
                          ),
                        ),
                        error: (error, _) => loadFailure(),
                        data: (all) => _listingBody(context, all),
                      ),
                const CampaignCenter(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _listingBody(BuildContext context, List<Listing> all) {
    final items = all.where((listing) => listing.status == status).toList();
    return PageBody(
      children: [
        Card(
          child: ListTile(
            dense: true,
            leading: const Icon(
              Icons.info_outline,
              size: 18,
              color: Tokens.primary,
            ),
            title: UiText(
              ref.watch(liveBackendProvider)
                  ? 'Drafts and archived listings stay private.'
                  : 'Your demo listing allowance',
              style: const TextStyle(fontSize: 12),
            ),
            trailing: const Icon(Icons.chevron_right, size: 18),
            onTap: () => context.push('/info/allowance'),
          ),
        ),
        if (actionError != null) ...[
          const SizedBox(height: 12),
          Text(
            context.tr(actionError!),
            key: const ValueKey('my-ads-action-error'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: 18),
        Wrap(
          spacing: 8,
          children: ListingStatus.values
              .map(
                (value) => ChoiceChip(
                  label: UiText(value.name),
                  selected: value == status,
                  onSelected: (_) => setState(() => status = value),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 20),
        if (items.isEmpty)
          _EmptyListings(all: all, status: status)
        else
          ...items.map(_listingCard),
      ],
    );
  }

  Widget _listingCard(Listing listing) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            SizedBox(width: 76, child: ListingArt(listing, height: 76)),
            const SizedBox(width: 12),
            Expanded(
              child: InkWell(
                onTap: () => listing.status == ListingStatus.active
                    ? context.push('/listing/${listing.id}')
                    : context.push('/edit/${listing.id}'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      listing.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${listing.priceLabelFor(context.tr)} · ${context.tr(listing.status.name)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (listing.featured)
                      const UiText(
                        'Featured',
                        style: TextStyle(fontSize: 10, color: Tokens.primary),
                      ),
                  ],
                ),
              ),
            ),
            if (actionId == listing.id)
              const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              PopupMenuButton<String>(
                tooltip: context.tr('Manage listing'),
                onSelected: (value) {
                  final actions = ref.read(ownerListingActionsProvider);
                  switch (value) {
                    case 'Edit':
                      context.push('/edit/${listing.id}');
                    case 'Mark sold':
                      _run(
                        listing.id,
                        () => actions.setStatus(listing.id, ListingStatus.sold),
                      );
                    case 'Move to pending':
                      _run(
                        listing.id,
                        () => actions.setStatus(
                          listing.id,
                          ListingStatus.pending,
                        ),
                      );
                    case 'Activate':
                      _run(
                        listing.id,
                        () =>
                            actions.setStatus(listing.id, ListingStatus.active),
                      );
                    case 'Archive':
                      _run(listing.id, () => actions.archive(listing.id));
                  }
                },
                itemBuilder: (_) => _actionsFor(listing)
                    .map(
                      (value) =>
                          PopupMenuItem(value: value, child: UiText(value)),
                    )
                    .toList(),
              ),
          ],
        ),
      ),
    ),
  );

  List<String> _actionsFor(Listing listing) => [
    'Edit',
    if (listing.status != ListingStatus.sold) 'Mark sold',
    if (listing.status != ListingStatus.pending) 'Move to pending',
    if (listing.status != ListingStatus.active && listing.photos.isNotEmpty)
      'Activate',
    if (listing.status != ListingStatus.archived) 'Archive',
  ];
}

class _LoadFailure extends StatelessWidget {
  const _LoadFailure({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_outlined, size: 52),
          const SizedBox(height: 16),
          const UiText(
            'Your listings could not be loaded.',
            key: ValueKey('my-ads-load-error'),
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: onRetry, child: const UiText('Retry')),
        ],
      ),
    ),
  );
}

class _EmptyListings extends StatelessWidget {
  const _EmptyListings({required this.all, required this.status});
  final List<Listing> all;
  final ListingStatus status;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const SizedBox(height: 35),
      Center(
        child: Container(
          width: 130,
          height: 130,
          decoration: BoxDecoration(
            color: Tokens.categoryTints[1],
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.inventory_2_outlined,
            size: 70,
            color: Tokens.purple,
          ),
        ),
      ),
      const SizedBox(height: 25),
      Text(
        all.isEmpty
            ? context.tr('Your first listing starts here.')
            : context.tr(
                'No {status} listings yet.',
                values: {'status': context.tr(status.name)},
              ),
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 10),
      UiText(
        'Give unused things a new home, or share your skills.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 24),
      FilledButton(
        key: const ValueKey('start-selling'),
        onPressed: () => context.go('/create'),
        child: const UiText('Start selling'),
      ),
    ],
  );
}

class _ListingsHeader extends StatelessWidget {
  const _ListingsHeader();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
    child: Row(
      children: [
        Expanded(
          child: UiText(
            'My Listings',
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
  );
}

class CampaignCenter extends ConsumerWidget {
  const CampaignCenter({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref.watch(liveBackendProvider);
    return PageBody(
      children: [
        const Icon(Icons.auto_awesome_outlined, color: Tokens.purple, size: 58),
        const SizedBox(height: 16),
        UiText(
          'A little more spotlight.',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 10),
        UiText(
          live
              ? 'Paid promotion remains disabled in this integration phase.'
              : 'Preview how a featured listing appears on the home screen. This demo does not charge for promotions.',
        ),
        const SizedBox(height: 24),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const UiText(
                  'Neighborhood spotlight',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                const UiText(
                  'Add a Featured badge and showcase your listing in Featured finds.',
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: live
                      ? null
                      : () async {
                          final ads = ref
                              .read(marketProvider)
                              .listings
                              .where(
                                (listing) => listing.id.startsWith('local-'),
                              )
                              .toList();
                          if (ads.isEmpty) {
                            context.go('/create');
                            return;
                          }
                          final id = await showDialog<String>(
                            context: context,
                            builder: (dialog) => SimpleDialog(
                              title: const UiText('Choose your listing'),
                              children: ads
                                  .map(
                                    (listing) => SimpleDialogOption(
                                      onPressed: () =>
                                          Navigator.pop(dialog, listing.id),
                                      child: Text(listing.title),
                                    ),
                                  )
                                  .toList(),
                            ),
                          );
                          if (id != null && context.mounted) {
                            ref.read(marketProvider.notifier).promote(id);
                            feedback(
                              context,
                              'Featured badge applied in the demo.',
                            );
                          }
                        },
                  child: UiText(
                    live ? 'Not available yet' : 'Preview a featured listing',
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
