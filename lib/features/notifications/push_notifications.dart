import 'dart:async';
import 'dart:math';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/localization.dart';
import '../../core/preferences.dart';
import '../auth/auth_providers.dart';
import '../auth/session_view_model.dart';

const pushConfigured = bool.fromEnvironment('ENABLE_PUSH_NOTIFICATIONS');
final liveNotificationsProvider = Provider<bool>(
  (ref) => pushConfigured && ref.watch(liveBackendProvider),
);

final notificationRepositoryProvider = Provider<NotificationRepository>(
  (ref) => NotificationRepository(ref.watch(supabaseClientProvider)),
);

final pushPreferenceProvider = FutureProvider<bool>((ref) async {
  final user = ref.watch(sessionProvider.select((s) => s.userId));
  if (user == null || !ref.watch(liveNotificationsProvider)) return false;
  return ref.watch(notificationRepositoryProvider).preference();
});

final notificationUnreadProvider = FutureProvider<int>((ref) async {
  final user = ref.watch(sessionProvider.select((s) => s.userId));
  if (user == null || !ref.watch(liveNotificationsProvider)) return 0;
  return ref.watch(notificationRepositoryProvider).unread();
});

typedef NotificationCursor = ({String date, String id});
const notificationPageSize = 30;

final notificationPageProvider = FutureProvider.autoDispose
    .family<List<NotificationEntry>, NotificationCursor?>((ref, cursor) async {
      final user = ref.watch(sessionProvider.select((s) => s.userId));
      if (user == null || !ref.watch(liveNotificationsProvider)) {
        return const [];
      }
      return ref.watch(notificationRepositoryProvider).list(cursor);
    }, retry: (_, _) => null);

class NotificationEntry {
  NotificationEntry(Map<String, dynamic> row)
    : id = row['id'] as String,
      kind = row['kind'] as String,
      date = row['created_at'] as String,
      listing = row['listing_id'] as String?,
      conversation = row['conversation_id'] as String?,
      title = row['title'] as String?,
      body = row['body'] as String?,
      read = row['read_at'] != null;

  final String id, kind, date;
  final String? listing, conversation, title, body;
  final bool read;

  String get titleKey => switch (kind) {
    'message' => 'New message',
    'listing_changed' => 'Listing status changed',
    'favorite_changed' => 'A saved listing changed',
    'account_changed' => 'Account update',
    _ => 'New announcement',
  };

  String? get destination {
    if (kind == 'message' && _uuid(listing) && _uuid(conversation)) {
      return '/chat/$listing?conversation=$conversation';
    }
    if (kind == 'listing_changed') return '/my-ads';
    if (kind == 'favorite_changed') return '/favorites';
    if (kind == 'account_changed') return '/profile';
    return null;
  }
}

bool _uuid(String? value) =>
    value != null &&
    RegExp(
      r'^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$',
      caseSensitive: false,
    ).hasMatch(value);

class NotificationRepository {
  NotificationRepository(this.client);
  final SupabaseClient client;
  static const _fields =
      'id,kind,listing_id,conversation_id,title,body,created_at,read_at';

  Future<List<NotificationEntry>> list(NotificationCursor? cursor) async {
    var query = client.from('notification_history').select(_fields);
    if (cursor != null) {
      query = query.or(
        'created_at.lt.${cursor.date},and(created_at.eq.${cursor.date},id.lt.${cursor.id})',
      );
    }
    final rows = await query
        .order('created_at', ascending: false)
        .order('id', ascending: false)
        .limit(notificationPageSize);
    return rows.map(NotificationEntry.new).toList();
  }

  Future<NotificationEntry?> get(String id) async {
    final row = await client
        .from('notification_history')
        .select(_fields)
        .eq('id', id)
        .maybeSingle();
    return row == null ? null : NotificationEntry(row);
  }

  Future<int> unread() =>
      client.from('notification_history').count().isFilter('read_at', null);
  Future<bool> preference() async =>
      await client.rpc('get_push_preference') as bool;
  Future<void> setPreference(bool enabled) async =>
      await client.rpc('set_push_preference', params: {'p_enabled': enabled});
  Future<void> read(String id) async =>
      await client.rpc('read_notification', params: {'p_id': id});
  Future<void> register(
    String id,
    String token,
    String platform,
    String language,
  ) async => await client.rpc(
    'register_push_installation',
    params: {
      'p_installation': id,
      'p_token': token,
      'p_platform': platform,
      'p_language': language,
    },
  );
  Future<void> unregister(String id) async => await client.rpc(
    'unregister_push_installation',
    params: {'p_installation': id},
  );
}

final pushRuntimeProvider = Provider<PushRuntime?>((ref) {
  if (!ref.watch(liveNotificationsProvider) ||
      kIsWeb ||
      ![
        TargetPlatform.android,
        TargetPlatform.iOS,
      ].contains(defaultTargetPlatform)) {
    return null;
  }
  final runtime = PushRuntime(ref);
  ref
    ..onDispose(runtime.dispose)
    ..listen(
      sessionProvider.select((s) => (s.userId, s.recovering)),
      (_, _) => runtime.resume(),
    )
    ..listen(
      preferencesProvider.select((p) => p.language),
      (_, _) => runtime.sync(),
    );
  return runtime;
});

class PushRuntime {
  PushRuntime(this.ref);
  final Ref ref;
  FirebaseMessaging? _messaging;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  Future<void>? _startup;
  Future<void> _queue = Future.value();
  late GoRouter _router;
  late GlobalKey<ScaffoldMessengerState> _messenger;
  String? _pending;
  final _opened = <String>{};
  final _foregroundSeen = <String>{};
  (String, String, String)? _registration;
  String? _signedOutUser;

  void attach(GoRouter router, GlobalKey<ScaffoldMessengerState> messenger) {
    _router = router;
    _messenger = messenger;
    _startup ??= _start();
  }

  String? get _user {
    if (!ref.mounted) return null;
    final session = ref.read(sessionProvider);
    return session.recovering || session.userId == _signedOutUser
        ? null
        : session.userId;
  }

  Future<void> _start() async {
    try {
      await Firebase.initializeApp();
      if (!ref.mounted) return;
      final messaging = _messaging = FirebaseMessaging.instance;
      _subscriptions.addAll([
        messaging.onTokenRefresh.listen((_) => sync()),
        FirebaseMessaging.onMessageOpenedApp.listen(
          (m) => _received(m, open: true),
        ),
        FirebaseMessaging.onMessage.listen((m) => _received(m, open: false)),
      ]);
      final initial = await messaging.getInitialMessage();
      if (initial != null) _received(initial, open: true);
      sync();
    } catch (_) {
      // Firebase is optional in local and unsigned builds. Never log token material.
      _messaging = null;
    }
  }

  void sync() {
    if (_messaging == null || !ref.mounted) return;
    _queue = _queue.then((_) async {
      final user = _user;
      if (user == null) return;
      final pending = _pending;
      if (pending != null) {
        _pending = null;
        unawaited(open(pending));
      }
      try {
        if (await ref.read(pushPreferenceProvider.future) && user == _user) {
          await _register(user);
        }
      } catch (_) {}
    });
  }

  Future<bool> preference(bool enabled) async {
    final user = _user;
    if (user == null) return false;
    final messaging = _messaging;
    if (enabled) {
      if (messaging == null) throw StateError('Firebase unavailable');
      final settings = await messaging.requestPermission();
      if (!_allowed(settings.authorizationStatus) || user != _user) {
        return false;
      }
    }
    await ref.read(notificationRepositoryProvider).setPreference(enabled);
    if (user != _user) return false;
    ref.invalidate(pushPreferenceProvider);
    if (enabled) sync();
    return true;
  }

  bool _allowed(AuthorizationStatus value) =>
      value == AuthorizationStatus.authorized ||
      value == AuthorizationStatus.provisional;

  Future<void> _register(String user) async {
    final messaging = _messaging!;
    final settings = await messaging.getNotificationSettings();
    if (!_allowed(settings.authorizationStatus) || user != _user) return;
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    if (ios) {
      String? apns;
      for (var i = 0; i < 4 && apns == null && user == _user; i++) {
        apns = await messaging.getAPNSToken();
        if (apns == null) {
          await Future<void>.delayed(const Duration(seconds: 1));
        }
      }
      if (apns == null || user != _user) return;
    }
    await messaging.setAutoInitEnabled(true);
    final token = await messaging.getToken();
    final installation = await _installation();
    if (token == null || user != _user) return;
    final language = ref.read(preferencesProvider).language.code;
    final registration = (user, token, language);
    if (_registration == registration) return;
    await ref
        .read(notificationRepositoryProvider)
        .register(installation, token, ios ? 'ios' : 'android', language);
    if (user == _user) _registration = registration;
  }

  Future<String> _installation() async {
    final preferences = await SharedPreferences.getInstance();
    final existing = preferences.getString('push.installation');
    if (_uuid(existing)) return existing!;
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final value = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    final id =
        '${value.substring(0, 8)}-${value.substring(8, 12)}-${value.substring(12, 16)}-${value.substring(16, 20)}-${value.substring(20)}';
    await preferences.setString('push.installation', id);
    return id;
  }

  Future<void> beforeSignOut() async {
    _signedOutUser = _user;
    _pending = null;
    _opened.clear();
    _foregroundSeen.clear();
    _registration = null;
    final repository = ref.read(notificationRepositoryProvider);
    final messaging = _messaging;
    await _queue.timeout(const Duration(seconds: 2), onTimeout: () {});
    await Future.wait([
      _installation().then(repository.unregister).catchError((Object _) {}),
      if (messaging != null) _clearMessaging(messaging),
    ]).timeout(const Duration(seconds: 4), onTimeout: () => <void>[]);
  }

  Future<void> _clearMessaging(FirebaseMessaging messaging) async {
    try {
      await messaging.setAutoInitEnabled(false);
      await messaging.deleteToken();
    } catch (_) {}
  }

  void resume() {
    if (!ref.mounted) return;
    if (ref.read(sessionProvider).userId != _signedOutUser) {
      _signedOutUser = null;
    }
    sync();
  }

  void signOutFailed() {
    _signedOutUser = null;
    sync();
  }

  void _received(RemoteMessage message, {required bool open}) {
    final id = message.data['notification_id'];
    if (!ref.mounted || id is! String || !_uuid(id)) return;
    if (open) {
      if (_user == null) {
        _pending = id;
      } else {
        unawaited(this.open(id));
      }
    } else {
      unawaited(_foreground(id));
    }
  }

  Future<void> _foreground(String id) async {
    final user = _user;
    if (user == null) return;
    if (!_foregroundSeen.add(id)) return;
    if (_foregroundSeen.length > 100) {
      _foregroundSeen.remove(_foregroundSeen.first);
    }
    try {
      final item = await ref.read(notificationRepositoryProvider).get(id);
      final messenger = _messenger.currentState;
      if (item == null ||
          item.read ||
          _user != user ||
          messenger == null ||
          !messenger.mounted) {
        return;
      }
      _refreshInbox();
      final context = messenger.context;
      if (!context.mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(context.tr(item.titleKey)),
          action: SnackBarAction(
            label: context.tr('Open'),
            onPressed: () => unawaited(open(id)),
          ),
        ),
      );
    } catch (_) {
      _foregroundSeen.remove(id);
    }
  }

  Future<void> open(String id) async {
    final user = _user;
    if (user == null || !_opened.add(id)) return;
    if (_opened.length > 100) _opened.remove(_opened.first);
    try {
      final repository = ref.read(notificationRepositoryProvider);
      final item = await repository.get(id);
      if (item == null || _user != user) return;
      await repository.read(id);
      if (_user != user) return;
      _refreshInbox();
      final destination = item.destination ?? '/notifications';
      if (_router.state.uri.toString() != destination) {
        unawaited(_router.push(destination));
      }
    } catch (_) {
      _opened.remove(id);
    }
  }

  void _refreshInbox() {
    ref.invalidate(notificationPageProvider);
    ref.invalidate(notificationUnreadProvider);
  }

  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
  }
}
