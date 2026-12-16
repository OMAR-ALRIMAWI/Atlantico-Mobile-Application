import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/swipe_back_page.dart';
import '../marketplace/view_model.dart';
import '../marketplace/models.dart';
import '../auth/auth_providers.dart';
import '../auth/session_view_model.dart';
import 'live_chat_screens.dart';
import 'chat_repository.dart';
import '../../core/localization.dart';

class ConversationsScreen extends ConsumerWidget {
  const ConversationsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(persistentChatEnabledProvider)) {
      return LiveInbox(key: ValueKey(ref.watch(sessionProvider).userId));
    }
    final state = ref.watch(marketProvider);
    final conversations = state.messages.entries
        .where((entry) => entry.value.isNotEmpty)
        .toList();
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: UiText(
                    'Chat',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: context.tr('Notifications'),
                  onPressed: () => context.push('/notifications'),
                  icon: const Icon(Icons.notifications_outlined),
                ),
              ],
            ),
          ),
          const UiText(
            'Local demo · messages are not delivered to other users.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11),
          ),
          const TabBar(
            tabs: [
              Tab(child: UiText('Messages')),
              Tab(child: UiText('Offers')),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                PageBody(
                  children: [
                    if (conversations.isEmpty)
                      const EmptyState(
                        Icons.chat_bubble_outline,
                        'Start a conversation',
                        'Message a seller or provider from a listing.',
                      ),
                    ...conversations.map((entry) {
                      final id = entry.key;
                      final l =
                          state.localListings[id] ??
                          state.listings
                              .where((item) => item.id == id)
                              .firstOrNull;
                      final messages = entry.value;
                      final unread = !state.readConversations.contains(id);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Card(
                          child: ListTile(
                            contentPadding: const EdgeInsets.all(12),
                            leading: CircleAvatar(
                              radius: 25,
                              backgroundColor: Tokens.primary.withValues(
                                alpha: .14,
                              ),
                              child: Icon(
                                categoryIcon(l?.categoryId ?? ''),
                                color: Tokens.primary,
                              ),
                            ),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    l?.seller ?? context.tr('Atlantiko member'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (l?.verified == true)
                                  const Icon(
                                    Icons.verified,
                                    size: 15,
                                    color: Tokens.teal,
                                  ),
                              ],
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                messages.isEmpty
                                    ? 'Say hello'
                                    : messages.last.text,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: unread
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  messages.isEmpty ? 'Now' : messages.last.time,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                if (unread) ...[
                                  const SizedBox(height: 7),
                                  const Badge(label: Text('1')),
                                ],
                              ],
                            ),
                            onTap: () {
                              ref
                                  .read(marketProvider.notifier)
                                  .readConversation(id);
                              context.push('/chat/$id');
                            },
                          ),
                        ),
                      );
                    }),
                  ],
                ),
                const OffersPanel(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class OffersPanel extends ConsumerWidget {
  const OffersPanel({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(marketProvider);
    return PageBody(
      children: [
        UiText(
          'A good deal starts here.',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 18),
        ...s.offers.map((offer) {
          final items = s.listings.where((l) => l.id == offer.listingId);
          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      offer.sender,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      items.isEmpty
                          ? 'Listing no longer available'
                          : items.first.title,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '\$${offer.amount.toStringAsFixed(0)}',
                      style: const TextStyle(
                        fontSize: 24,
                        color: Tokens.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      context.tr(offer.status),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 14),
                    if (offer.status == 'Waiting for your reply')
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => ref
                                  .read(marketProvider.notifier)
                                  .respondToOffer(offer.id, 'Declined'),
                              child: const UiText('Decline'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton(
                              onPressed: () => ref
                                  .read(marketProvider.notifier)
                                  .respondToOffer(
                                    offer.id,
                                    'Accepted · discuss next steps in chat',
                                  ),
                              child: const UiText('Accept'),
                            ),
                          ),
                        ],
                      )
                    else
                      TextButton(
                        onPressed: () =>
                            context.push('/chat/${offer.listingId}'),
                        child: const UiText('Open conversation'),
                      ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }
}

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final input = TextEditingController();
  final scroll = ScrollController();
  @override
  void dispose() {
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  void send({Listing? listing}) {
    ref
        .read(marketProvider.notifier)
        .send(widget.id, input.text, listing: listing);
    input.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients) {
        scroll.animateTo(
          scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(persistentChatEnabledProvider)) {
      return LiveChat(
        key: ValueKey(
          '${ref.watch(sessionProvider).userId}:${widget.id}:${GoRouterState.of(context).uri.queryParameters['conversation']}',
        ),
        listingId: widget.id,
        listing: ref.watch(listingDetailProvider(widget.id)).asData?.value,
        conversationId: GoRouterState.of(
          context,
        ).uri.queryParameters['conversation'],
      );
    }
    final state = ref.watch(marketProvider);
    final listings = state.listings.where((l) => l.id == widget.id);
    final cached = state.localListings[widget.id] ?? listings.firstOrNull;
    final item =
        cached ??
        (ref.watch(liveBackendProvider)
            ? ref.watch(listingDetailProvider(widget.id)).asData?.value
            : null);
    final messages = state.messages[widget.id] ?? [];
    return Scaffold(
      appBar: AppBar(
        title: Column(
          children: [
            Text(
              item?.seller ?? context.tr('Atlantiko member'),
              style: const TextStyle(fontSize: 16),
            ),
            const UiText(
              'Local demo conversation',
              style: TextStyle(fontSize: 10, color: Tokens.teal),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (item != null)
              Card(
                child: ListTile(
                  dense: true,
                  leading: SizedBox(
                    width: 45,
                    child: ListingArt(item, height: 45),
                  ),
                  title: Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(item.priceLabelFor(context.tr)),
                  onTap: () => context.push('/listing/${item.id}'),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: UiText(
                'Keep conversations here. Never share passwords or codes.',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: scroll,
                padding: const EdgeInsets.all(16),
                itemCount: messages.length,
                itemBuilder: (_, i) {
                  final m = messages[i];
                  return Align(
                    alignment: m.mine
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Container(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width * .78,
                      ),
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: m.mine
                            ? Tokens.primary
                            : Theme.of(context).colorScheme.surface,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            m.text,
                            style: TextStyle(color: m.mine ? Tokens.ink : null),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            m.time,
                            style: TextStyle(
                              fontSize: 9,
                              color: m.mine
                                  ? Tokens.ink.withValues(alpha: .75)
                                  : Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: SwipeBackExclusion(
                      child: TextField(
                        key: const ValueKey('chat-input'),
                        controller: input,
                        onSubmitted: (_) => send(listing: item),
                        decoration: InputDecoration(
                          hintText: context.tr('Write a message…'),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: context.tr('Send message'),
                    onPressed: () => send(listing: item),
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
