import 'dart:async';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/swipe_back_page.dart';
import '../notifications/push_notifications.dart';
import '../marketplace/models.dart';
import 'chat_repository.dart';
import 'chat_outbox.dart';
import '../../core/localization.dart';

String _activityTime(BuildContext context, String value) {
  final date = DateTime.parse(value).toLocal();
  final localizations = MaterialLocalizations.of(context);
  return DateUtils.isSameDay(date, DateTime.now())
      ? localizations.formatTimeOfDay(TimeOfDay.fromDateTime(date))
      : localizations.formatShortDate(date);
}

/// Live inbox owns no demo data. Identity changes recreate all screen state.
class LiveInbox extends ConsumerStatefulWidget {
  const LiveInbox({super.key});
  @override
  ConsumerState<LiveInbox> createState() => _LiveInboxState();
}

class _LiveInboxState extends ConsumerState<LiveInbox> {
  List<ChatRow> rows = [];
  bool busy = false, more = true;
  String? error;
  StreamSubscription<void>? subscription;
  Timer? timer;
  ValueListenable<TickerModeData>? _visible;
  bool _dirty = false;
  DateTime? _lastLoad;
  @override
  void initState() {
    super.initState();
    final repository = ref.read(chatRepositoryProvider);
    if (repository is SupabaseChatRepository) {
      rows = repository.cachedInbox;
      _lastLoad = repository.cachedInboxLoadedAt;
    }
    subscription = repository.changes().listen((_) {
      _dirty = true;
      _refreshVisible();
    });
    timer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _refreshVisible(),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.getValuesNotifier(context);
    if (identical(_visible, visible)) return;
    _visible?.removeListener(_onVisibilityChanged);
    _visible = visible;
    visible.addListener(_onVisibilityChanged);
    _onVisibilityChanged();
  }

  void _onVisibilityChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refreshVisible();
    });
  }

  void _refreshVisible() {
    if (_visible?.value.enabled != true || busy) return;
    final last = _lastLoad;
    if (_dirty ||
        last == null ||
        DateTime.now().difference(last) >= const Duration(seconds: 15)) {
      unawaited(load());
    }
  }

  @override
  void dispose() {
    _visible?.removeListener(_onVisibilityChanged);
    subscription?.cancel();
    timer?.cancel();
    super.dispose();
  }

  Future<void> load({bool older = false}) async {
    if (busy) return;
    if (!older) _dirty = false;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final repo = ref.read(chatRepositoryProvider);
      final page = <ChatRow>[];
      ChatRow? cursor = older && rows.isNotEmpty ? rows.last : null;
      final target = older ? 30 : rows.length.clamp(30, 1000000);
      var hasMore = true;
      while (page.length < target && hasMore) {
        final next = await repo.threads(cursor);
        page.addAll(next);
        hasMore = next.length == 30;
        if (next.isNotEmpty) cursor = next.last;
      }
      if (!mounted) return;
      if (!older) _lastLoad = DateTime.now();
      setState(() {
        rows = older ? [...rows, ...page] : page;
        more = hasMore;
      });
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Could not load conversations. Retry.');
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        if (_dirty) _refreshVisible();
      }
    }
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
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
        const TabBar(
          tabs: [
            Tab(child: UiText('Messages')),
            Tab(child: UiText('Offers')),
          ],
        ),
        if (busy && rows.isEmpty) const ContentPlaceholder(),
        if (error != null)
          TextButton(onPressed: () => load(), child: UiText(error!)),
        Expanded(
          child: TabBarView(
            children: [
              RefreshIndicator(
                onRefresh: load,
                child: ListView.builder(
                  itemCount: rows.length + 1,
                  itemBuilder: (context, index) {
                    if (rows.isEmpty && !busy && error == null) {
                      return const Padding(
                        padding: EdgeInsets.all(24),
                        child: UiText('Start a conversation from a listing.'),
                      );
                    }
                    if (index == rows.length) {
                      return more && rows.isNotEmpty
                          ? TextButton(
                              onPressed: busy ? null : () => load(older: true),
                              child: const UiText('Load more'),
                            )
                          : const SizedBox.shrink();
                    }
                    final row = rows[index];
                    return Card(
                      child: ListTile(
                        leading: ClipOval(
                          child: SizedBox.square(
                            dimension: 42,
                            child: switch (row['cover_url']) {
                              final String url => Image.network(
                                url,
                                fit: BoxFit.cover,
                                cacheWidth:
                                    (42 *
                                            MediaQuery.devicePixelRatioOf(
                                              context,
                                            ))
                                        .ceil(),
                                errorBuilder: (_, _, _) =>
                                    const Icon(Icons.chat_bubble_outline),
                              ),
                              _ => const Icon(Icons.chat_bubble_outline),
                            },
                          ),
                        ),
                        title: Text(row['peer_name'] as String),
                        subtitle: Text(
                          '${row['title']}\n${row['last_body'] ?? context.tr('Say hello')}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              _activityTime(
                                context,
                                (row['activity_at'] ?? row['created_at'])
                                    as String,
                              ),
                            ),
                            if ((row['unread_count'] as num) > 0)
                              Badge(label: Text('${row['unread_count']}')),
                          ],
                        ),
                        onTap: () => context.push(
                          '/chat/${row['listing_id']}?conversation=${row['id']}',
                        ),
                      ),
                    );
                  },
                ),
              ),
              const Center(child: UiText('Offers are not connected yet.')),
            ],
          ),
        ),
      ],
    ),
  );
}

class LiveChat extends ConsumerStatefulWidget {
  const LiveChat({
    super.key,
    required this.listingId,
    this.conversationId,
    this.listing,
  });
  final String listingId;
  final String? conversationId;
  final Listing? listing;
  @override
  ConsumerState<LiveChat> createState() => _LiveChatState();
}

class _LiveChatState extends ConsumerState<LiveChat> {
  final input = TextEditingController();
  final pending = <String, ({String body, bool failed})>{};
  List<ChatRow> rows = [];
  ChatRow? thread;
  String? conversation, error, lastRead;
  ChatOutbox? outbox;
  Future<void> saveQueue = Future.value();
  Future<void> saveDrafts() {
    final snapshot = {for (final e in pending.entries) e.key: e.value.body};
    return saveQueue = saveQueue
        .catchError((Object _) {})
        .then((_) => outbox!.save(snapshot));
  }

  bool busy = false, more = true, refreshQueued = false;
  StreamSubscription<void>? subscription;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    subscription = ref
        .read(chatRepositoryProvider)
        .changes()
        .listen((_) => refresh());
    timer = Timer.periodic(const Duration(seconds: 10), (_) => refresh());
    unawaited(refresh());
  }

  @override
  void dispose() {
    input.dispose();
    subscription?.cancel();
    timer?.cancel();
    super.dispose();
  }

  Future<void> refresh({bool older = false}) async {
    if (busy) {
      if (!older) refreshQueued = true;
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final repo = ref.read(chatRepositoryProvider);
      conversation ??=
          widget.conversationId ?? await repo.start(widget.listingId);
      if (!mounted) return;
      final known = conversation!;
      final outboxStore = outbox ?? ChatOutbox(repo.userId, known);
      final knownMessages = rows.map((row) => row['id']).toSet();
      final initialCursor = older && rows.isNotEmpty ? rows.last : null;
      final (details, firstPage, stored) = await (
        repo.context(known, widget.listingId),
        repo.history(known, initialCursor),
        outbox == null
            ? outboxStore.load()
            : Future.value(const <String, String>{}),
      ).wait;
      if (!mounted) return;
      if (details == null) {
        setState(() {
          thread = null;
          rows = [];
          pending.clear();
          error = 'This conversation is unavailable.';
        });
        return;
      }
      setState(() => thread = details);
      if (outbox == null) {
        outbox = outboxStore;
        for (final entry in stored.entries) {
          pending[entry.key] = (body: entry.value, failed: true);
        }
      }
      // Validate inbox routes with RLS rather than trusting the route's ID.
      final fetched = <ChatRow>[];
      var page = firstPage;
      while (true) {
        fetched.addAll(page);
        if (older ||
            page.length < 40 ||
            rows.isEmpty ||
            page.any((m) => knownMessages.contains(m['id']))) {
          if (older || rows.isEmpty) more = page.length == 40;
          break;
        }
        page = await repo.history(known, page.last);
      }
      if (!mounted) return;
      final merged = {
        for (final r in rows) r['id']: r,
        for (final r in fetched) r['id']: r,
      };
      final sorted = merged.values.toList()
        ..sort((a, b) {
          final time = (b['created_at'] as String).compareTo(
            a['created_at'] as String,
          );
          return time != 0
              ? time
              : (b['id'] as String).compareTo(a['id'] as String);
        });
      setState(() {
        rows = sorted;
        for (final m in fetched) {
          if (m['sender_id'] == repo.userId) {
            pending.remove(m['client_request_id']);
          }
        }
      });
      await saveDrafts();
      if (!mounted) return;
      // Mark only the snapshot actually retrieved; a concurrent arrival stays unread.
      if (rows.isNotEmpty &&
          rows.first['id'] != lastRead &&
          ModalRoute.of(context)?.isCurrent == true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        await repo.read(conversation!, rows.first['id'] as String);
        lastRead = rows.first['id'] as String;
        if (mounted && ref.read(liveNotificationsProvider)) {
          ref.invalidate(notificationUnreadProvider);
          ref.invalidate(notificationPageProvider);
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Could not load this conversation. Retry.');
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        if (refreshQueued) {
          refreshQueued = false;
          unawaited(refresh());
        }
      }
    }
  }

  Future<void> send([String? retry]) async {
    if (conversation == null || thread == null) return;
    final body = retry == null ? input.text.trim() : pending[retry]?.body;
    if (body == null || body.isEmpty || body.length > 2000) return;
    final id = retry ?? newChatRequestId();
    if (retry != null && pending[id]?.failed != true) return;
    setState(() => pending[id] = (body: body, failed: false));
    if (retry == null) input.clear();
    final repo = ref.read(chatRepositoryProvider);
    try {
      await saveDrafts();
      await repo.send(conversation!, body, id);
      pending.remove(id);
      await saveDrafts();
      if (mounted) await refresh();
    } catch (_) {
      if (mounted && pending.containsKey(id)) {
        setState(() => pending[id] = (body: body, failed: true));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(chatRepositoryProvider).userId;
    final listingSeller = widget.listing?.sellerId;
    final seller = thread?['listing_available'] == true && listingSeller != user
        ? listingSeller
        : null;
    final peerName =
        thread?['peer_name'] as String? ?? context.tr('Conversation');
    return Scaffold(
      appBar: AppBar(
        title: seller == null
            ? Text(peerName)
            : InkWell(
                onTap: () =>
                    context.push('/seller/${Uri.encodeComponent(seller)}'),
                child: Text(peerName),
              ),
        actions: [
          IconButton(
            tooltip: context.tr('View listing'),
            onPressed: thread?['listing_available'] == false
                ? null
                : () => context.push('/listing/${widget.listingId}'),
            icon: const Icon(Icons.sell_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (widget.listing case final item?)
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
            if (thread case final details? when widget.listing == null)
              ListTile(
                title: Text(details['title'] as String),
                subtitle: details['listing_available'] == false
                    ? const UiText('Listing unavailable')
                    : null,
              ),
            const Padding(
              padding: EdgeInsets.all(12),
              child: UiText(
                'Keep conversations here. Never share passwords or codes.',
              ),
            ),
            if (busy && rows.isEmpty) const ContentPlaceholder(),
            if (error != null)
              TextButton(onPressed: refresh, child: UiText(error!)),
            Expanded(
              child: ListView(
                reverse: true,
                padding: const EdgeInsets.all(16),
                children: [
                  for (final entry in pending.entries.toList().reversed)
                    bubble(
                      entry.value.body,
                      true,
                      entry.value.failed ? 'Send failed' : 'Sending…',
                      retry: entry.value.failed ? () => send(entry.key) : null,
                    ),
                  for (var index = 0; index < rows.length; index++)
                    ..._message(context, index, user),
                  if (more && rows.isNotEmpty)
                    TextButton(
                      onPressed: busy ? null : () => refresh(older: true),
                      child: const UiText('Load older messages'),
                    ),
                ],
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
                        maxLength: 2000,
                        decoration: InputDecoration(
                          hintText: context.tr('Write a message…'),
                        ),
                        onSubmitted: (_) => send(),
                      ),
                    ),
                  ),
                  IconButton.filled(
                    tooltip: context.tr('Send message'),
                    onPressed: thread == null ? null : () => send(),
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

  List<Widget> _message(BuildContext context, int index, String? user) {
    final row = rows[index];
    final mine = row['sender_id'] == user;
    final date = DateTime.parse(row['created_at'] as String).toLocal();
    final older = index + 1 < rows.length
        ? DateTime.parse(rows[index + 1]['created_at'] as String).toLocal()
        : null;
    final peerTime = thread?['peer_read_at'] as String?;
    final seen =
        mine &&
        peerTime != null &&
        (date.isBefore(DateTime.parse(peerTime)) ||
            (date.isAtSameMomentAs(DateTime.parse(peerTime)) &&
                (row['id'] as String).compareTo(
                      thread!['peer_read_id'] as String,
                    ) <=
                    0));
    final localizations = MaterialLocalizations.of(context);
    final time = localizations.formatTimeOfDay(TimeOfDay.fromDateTime(date));
    return [
      bubble(row['body'] as String, mine, seen ? '$time · Read' : time),
      if (!DateUtils.isSameDay(date, older))
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Center(child: Text(localizations.formatFullDate(date))),
        ),
    ];
  }

  Widget bubble(String body, bool mine, String status, {VoidCallback? retry}) =>
      Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * .78,
          ),
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: mine
                ? Tokens.primary
                : Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(body, style: TextStyle(color: mine ? Tokens.ink : null)),
              Text(
                context.tr(status),
                style: TextStyle(fontSize: 10, color: mine ? Tokens.ink : null),
              ),
              if (retry != null)
                TextButton(onPressed: retry, child: const UiText('Retry')),
            ],
          ),
        ),
      );
}
