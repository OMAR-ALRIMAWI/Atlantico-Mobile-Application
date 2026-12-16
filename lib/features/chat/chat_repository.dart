import 'dart:async';
import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../auth/auth_providers.dart';
import '../auth/session_view_model.dart';

typedef ChatRow = Map<String, dynamic>;

// Composition boundary also lets legacy frontend audits explicitly select demo chat.
final persistentChatEnabledProvider = Provider<bool>(
  (ref) => ref.watch(liveBackendProvider),
);

/// Client commands never accept a sender ID; the database derives it from JWT.
abstract interface class ChatRepository {
  String get userId;
  Future<String> start(String listingId);
  Future<List<ChatRow>> threads([ChatRow? before]);
  Future<ChatRow?> context(String id, String listingId);
  Future<List<ChatRow>> history(String id, [ChatRow? before]);
  Future<void> send(String id, String body, String requestId);
  Future<void> read(String id, String messageId);
  Stream<void> changes();
}

class SupabaseChatRepository implements ChatRepository {
  SupabaseChatRepository(this.client)
    : userId = client.auth.currentUser?.id ?? '';
  final SupabaseClient client;
  @override
  final String userId;
  final _covers = <String, ({String url, DateTime expires})>{};
  List<ChatRow> _firstPage = const [];
  DateTime? _firstPageExpires;
  Future<List<ChatRow>>? _inboxRefresh;
  List<ChatRow> get cachedInbox =>
      cachedInboxLoadedAt == null ? const [] : _firstPage;
  DateTime? get cachedInboxLoadedAt =>
      userId.isNotEmpty &&
          client.auth.currentUser?.id == userId &&
          _firstPageExpires?.isAfter(DateTime.now()) == true
      ? _firstPageExpires!.subtract(const Duration(minutes: 2))
      : null;
  late final Stream<void> _changes = _watchChanges();
  @override
  Future<String> start(String listingId) async =>
      await client.rpc(
            'start_conversation',
            params: {'p_listing_id': listingId},
          )
          as String;
  @override
  Future<List<ChatRow>> threads([ChatRow? before]) {
    if (before != null) return _fetchThreads(before);
    return _inboxRefresh ??= _fetchThreads(null).whenComplete(() {
      _inboxRefresh = null;
    });
  }

  Future<List<ChatRow>> _fetchThreads(ChatRow? before) async {
    final rows = List<ChatRow>.from(
      await client.rpc(
        'list_chat_threads',
        params: {
          'p_before': before?['activity_at'],
          'p_before_id': before?['id'],
          'p_limit': 30,
        },
      ),
    );
    final now = DateTime.now();
    _covers.removeWhere((_, cover) => !cover.expires.isAfter(now));
    final paths = rows
        .map((row) => row['cover_key'])
        .whereType<String>()
        .where((path) => !_covers.containsKey(path))
        .toSet()
        .toList();
    if (paths.isNotEmpty) {
      try {
        final signed = await client.storage
            .from('listing-images')
            .createSignedUrlsResult(paths, 300);
        for (final result in signed.whereType<SignedUrlSuccess>()) {
          _covers[result.path] = (
            url: result.signedUrl,
            expires: now.add(const Duration(minutes: 4)),
          );
        }
      } catch (_) {
        // Missing or unavailable photos leave the conversation usable.
      }
    }
    final result = List<ChatRow>.unmodifiable([
      for (final row in rows)
        {...row, 'cover_url': _covers[row['cover_key']]?.url},
    ]);
    if (before == null &&
        userId.isNotEmpty &&
        client.auth.currentUser?.id == userId) {
      _firstPage = result;
      _firstPageExpires = now.add(const Duration(minutes: 2));
    }
    return result;
  }

  @override
  Future<ChatRow?> context(String id, String listingId) => client
      .rpc(
        'get_chat_context',
        params: {'p_conversation_id': id, 'p_listing_id': listingId},
      )
      .maybeSingle();
  @override
  Future<List<ChatRow>> history(String id, [ChatRow? before]) async {
    var query = client.from('messages').select().eq('conversation_id', id);
    if (before != null) {
      // Cursor values originate exclusively from database UUID/timestamp columns.
      query = query.or(
        'created_at.lt.${before['created_at']},and(created_at.eq.${before['created_at']},id.lt.${before['id']})',
      );
    }
    return await query
        .order('created_at', ascending: false)
        .order('id', ascending: false)
        .limit(40);
  }

  @override
  Future<void> send(String id, String body, String requestId) async {
    if (client.auth.currentUser?.id != userId && userId.isNotEmpty) {
      throw StateError('Chat session ended');
    }
    await client.rpc(
      'send_message',
      params: {
        'p_conversation_id': id,
        'p_body': body,
        'p_client_request_id': requestId,
      },
    );
  }

  @override
  Future<void> read(String id, String messageId) async {
    await client.rpc(
      'read_chat_through',
      params: {'p_conversation_id': id, 'p_message_id': messageId},
    );
  }

  @override
  Stream<void> changes() => _changes;

  Stream<void> _watchChanges() {
    late StreamController<void> events;
    RealtimeChannel? channel;
    events = StreamController<void>.broadcast(
      onListen: () {
        channel =
            client.channel('chat-${DateTime.now().microsecondsSinceEpoch}')
              ..onPostgresChanges(
                event: PostgresChangeEvent.all,
                schema: 'public',
                table: 'messages',
                callback: (_) => events.add(null),
              )
              ..onPostgresChanges(
                event: PostgresChangeEvent.all,
                schema: 'public',
                table: 'conversations',
                callback: (_) => events.add(null),
              )
              ..onPostgresChanges(
                event: PostgresChangeEvent.all,
                schema: 'public',
                table: 'conversation_read_states',
                callback: (_) => events.add(null),
              )
              ..subscribe((status, error) {
                if (status == RealtimeSubscribeStatus.subscribed) {
                  events.add(null);
                }
              });
      },
      onCancel: () {
        final previous = channel;
        channel = null;
        if (previous != null) unawaited(client.removeChannel(previous));
      },
    );
    return events.stream;
  }
}

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  ref.watch(sessionProvider.select((s) => s.userId));
  return SupabaseChatRepository(ref.watch(supabaseClientProvider));
});

String newChatRequestId() {
  final r = Random.secure();
  final bytes = List<int>.generate(16, (_) => r.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}
