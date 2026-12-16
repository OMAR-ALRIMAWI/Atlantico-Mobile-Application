import 'dart:async';
import 'dart:convert';
import 'package:atlantiko/features/chat/chat_repository.dart';
import 'package:atlantiko/features/chat/chat_outbox.dart';
import 'package:atlantiko/features/chat/live_chat_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FakeChat implements ChatRepository {
  @override
  String get userId => 'buyer';
  final requests = <String>[];
  final events = StreamController<void>.broadcast();
  List<ChatRow> messages = [];
  ChatRow? receipt;
  bool fail = true;
  @override
  Future<String> start(String id) async => 'conversation';
  @override
  Future<List<ChatRow>> threads([ChatRow? before]) async => [
    {
      'id': 'conversation',
      'listing_id': 'listing',
      'title': 'Bicycle',
      'peer_name': 'Seller',
      'last_body': 'Hello',
      'unread_count': 2,
      'created_at': '2026-11-17T12:00:00Z',
    },
  ];
  @override
  Future<List<ChatRow>> history(String id, [ChatRow? before]) async => messages;
  @override
  Future<ChatRow?> context(String id, String listingId) async =>
      listingId == 'listing'
      ? {'title': 'Bicycle', 'peer_name': 'Seller', ...?receipt}
      : null;
  @override
  Future<void> send(String id, String body, String requestId) async {
    requests.add(requestId);
    if (fail) throw StateError('offline');
  }

  @override
  Future<void> read(String id, String messageId) async {}
  @override
  Stream<void> changes() => events.stream;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('concurrent inbox reads share one first-page request', () async {
    var requests = 0;
    final response = Completer<void>();
    final client = SupabaseClient(
      'https://example.supabase.co',
      'sb_publishable_test',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests++;
        await response.future;
        return http.Response(
          '[]',
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);
    final repo = SupabaseChatRepository(client);
    final first = repo.threads();
    final second = repo.threads();
    response.complete();
    await Future.wait([first, second]);
    expect(requests, 1);
    await repo.threads();
    expect(requests, 2);
  });
  test(
    'send RPC derives sender and retry uses same ID; history uses keyset cursor',
    () async {
      final requests = <http.Request>[];
      final client = SupabaseClient(
        'https://example.supabase.co',
        'sb_publishable_test',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((r) async {
          requests.add(r);
          return http.Response(
            r.url.path.contains('/rpc/') ? '{}' : '[]',
            200,
            headers: {'content-type': 'application/json'},
            request: r,
          );
        }),
      );
      final repo = SupabaseChatRepository(client);
      await repo.send('conversation', 'Hello', 'request-id');
      await repo.send('conversation', 'Hello', 'request-id');
      expect(jsonDecode(requests[0].body), {
        'p_conversation_id': 'conversation',
        'p_body': 'Hello',
        'p_client_request_id': 'request-id',
      });
      expect(requests[0].body, requests[1].body);
      await repo.history('conversation', {
        'id': 'cursor',
        'created_at': '2026-11-17T12:00:00Z',
      });
      expect(
        requests.last.url.queryParameters['conversation_id'],
        'eq.conversation',
      );
      expect(requests.last.url.queryParameters['limit'], '40');
      expect(requests.last.url.queryParameters['or'], contains('id.lt.cursor'));
      await client.dispose();
    },
  );
  test(
    'outbox survives recreation and isolates accounts and threads',
    () async {
      await ChatOutbox('a', 'one').save({'stable-id': 'Hello'});
      expect(await ChatOutbox('a', 'one').load(), {'stable-id': 'Hello'});
      expect(await ChatOutbox('b', 'one').load(), isEmpty);
      expect(await ChatOutbox('a', 'two').load(), isEmpty);
      await ChatOutbox('a', 'one').save({});
      expect(await ChatOutbox('a', 'one').load(), isEmpty);
    },
  );
  test('retry IDs are UUID v4 and distinct', () {
    final ids = List.generate(100, (_) => newChatRequestId());
    expect(ids.toSet().length, 100);
    expect(
      ids.every(
        (id) => RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ).hasMatch(id),
      ),
      isTrue,
    );
  });
  testWidgets('live inbox displays persisted summary and unread count', (
    tester,
  ) async {
    final repo = FakeChat();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [chatRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: Scaffold(body: LiveInbox())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Seller'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.textContaining('Local demo'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('unrelated listing route cannot open the composer', (
    tester,
  ) async {
    final repo = FakeChat();
    addTearDown(repo.events.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [chatRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(
          home: LiveChat(
            listingId: 'unrelated',
            conversationId: 'conversation',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('This conversation is unavailable.'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.byWidgetPredicate(
              (widget) =>
                  widget is IconButton && widget.tooltip == 'Send message',
            ),
          )
          .onPressed,
      isNull,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('refresh merges messages once and shows the peer receipt', (
    tester,
  ) async {
    final repo = FakeChat();
    addTearDown(repo.events.close);
    final sent = <String, dynamic>{
      'id': '1',
      'sender_id': 'buyer',
      'body': 'Hello seller',
      'created_at': '2026-11-17T12:00:00Z',
    };
    repo.messages = [sent];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [chatRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: LiveChat(listingId: 'listing')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('· Read'), findsNothing);
    repo.receipt = {
      'peer_read_id': sent['id'],
      'peer_read_at': sent['created_at'],
    };
    repo.messages = [
      {
        'id': '2',
        'sender_id': 'seller',
        'body': 'Still available',
        'created_at': '2026-11-18T12:00:00Z',
      },
      sent,
    ];
    repo.events.add(null);
    repo.events.add(null);
    await tester.pumpAndSettle();
    expect(find.text('Still available'), findsOneWidget);
    expect(find.text('Hello seller'), findsOneWidget);
    expect(find.textContaining('· Read'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'failed send retries with identical id and survives screen recreation',
    (tester) async {
      final repo = FakeChat();
      Widget app() => ProviderScope(
        overrides: [chatRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: LiveChat(listingId: 'listing')),
      );
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('chat-input')),
        'Hello seller',
      );
      await tester.tap(find.byTooltip('Send message'));
      await tester.pumpAndSettle();
      expect(find.text('Send failed'), findsOneWidget);
      final first = repo.requests.single;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.text('Hello seller'), findsOneWidget);
      repo.fail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(repo.requests, [first, first]);
      expect(find.text('Send failed'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
