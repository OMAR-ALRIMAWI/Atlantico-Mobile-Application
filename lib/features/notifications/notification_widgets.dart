import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localization.dart';
import '../../core/widgets.dart';
import '../auth/session_view_model.dart';
import 'push_notifications.dart';

final pushMessengerKey = GlobalKey<ScaffoldMessengerState>();

class PushLifecycle extends ConsumerStatefulWidget {
  const PushLifecycle({super.key, required this.router, required this.child});
  final GoRouter router;
  final Widget child;

  @override
  ConsumerState<PushLifecycle> createState() => _PushLifecycleState();
}

class _PushLifecycleState extends ConsumerState<PushLifecycle> {
  late final AppLifecycleListener lifecycle;

  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(
      onResume: () {
        ref.read(pushRuntimeProvider)?.resume();
        ref.invalidate(notificationPageProvider);
        ref.invalidate(notificationUnreadProvider);
      },
    );
  }

  @override
  void dispose() {
    lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final runtime = ref.watch(pushRuntimeProvider);
    if (runtime != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) runtime.attach(widget.router, pushMessengerKey);
      });
    }
    return widget.child;
  }
}

class NotificationBadge extends ConsumerWidget {
  const NotificationBadge({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(notificationUnreadProvider).asData?.value ?? 0;
    return Badge.count(count: count, isLabelVisible: count > 0, child: child);
  }
}

class PushPreferenceTile extends ConsumerStatefulWidget {
  const PushPreferenceTile({super.key});

  @override
  ConsumerState<PushPreferenceTile> createState() => _PushPreferenceTileState();
}

class _PushPreferenceTileState extends ConsumerState<PushPreferenceTile> {
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    final runtime = ref.watch(pushRuntimeProvider);
    final preference = ref.watch(pushPreferenceProvider);
    return SwitchListTile(
      title: const UiText('Push notifications'),
      subtitle: runtime == null
          ? const UiText('Push notifications are unavailable on this device.')
          : preference.hasError
          ? TextButton(
              onPressed: () => ref.invalidate(pushPreferenceProvider),
              child: const UiText('Retry'),
            )
          : null,
      value: preference.asData?.value ?? false,
      onChanged: runtime == null || busy || !preference.hasValue
          ? null
          : (enabled) async {
              setState(() => busy = true);
              try {
                if (!await runtime.preference(enabled) && context.mounted) {
                  feedback(
                    context,
                    'Allow notifications in your device settings to enable push.',
                  );
                }
              } catch (_) {
                if (context.mounted) {
                  feedback(
                    context,
                    'Could not update notification preferences.',
                  );
                }
              } finally {
                if (mounted) setState(() => busy = false);
              }
            },
    );
  }
}

class NotificationInbox extends ConsumerWidget {
  const NotificationInbox({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider.select((s) => s.userId));
    if (!ref.watch(liveNotificationsProvider)) {
      return Scaffold(
        appBar: AppBar(title: const UiText('Notifications')),
        body: const Center(
          child: UiText('Notifications are unavailable in this build.'),
        ),
      );
    }
    return _Inbox(key: ValueKey(user));
  }
}

class _Inbox extends ConsumerStatefulWidget {
  const _Inbox({super.key});

  @override
  ConsumerState<_Inbox> createState() => _InboxState();
}

class _InboxState extends ConsumerState<_Inbox> {
  final cursors = <NotificationCursor?>[null];
  final opening = <String>{};

  Future<void> _open(NotificationEntry item) async {
    if (!opening.add(item.id)) return;
    final user = ref.read(sessionProvider).userId;
    try {
      if (!item.read) {
        await ref.read(notificationRepositoryProvider).read(item.id);
      }
      if (!mounted || ref.read(sessionProvider).userId != user) return;
      ref.invalidate(notificationPageProvider);
      ref.invalidate(notificationUnreadProvider);
      if (item.destination case final path?) {
        unawaited(context.push(path));
      }
    } catch (_) {
      if (mounted) feedback(context, 'Could not open this notification.');
    } finally {
      opening.remove(item.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      for (final cursor in cursors) ref.watch(notificationPageProvider(cursor)),
    ];
    final records = {
      for (final page in pages)
        if (!page.isReloading)
          for (final item in page.value ?? const <NotificationEntry>[])
            item.id: item,
    }.values.toList();
    final last = pages.last;
    return Scaffold(
      appBar: AppBar(title: const UiText('Notifications')),
      body: RefreshIndicator(
        onRefresh: () async {
          setState(() => cursors.removeRange(1, cursors.length));
          ref.invalidate(notificationUnreadProvider);
          ref.invalidate(notificationPageProvider);
          try {
            await ref.read(notificationPageProvider(null).future);
          } catch (_) {}
        },
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: records.length + 1,
          itemBuilder: (context, index) {
            if (index == records.length) {
              if (last.hasError) {
                return TextButton(
                  onPressed: () =>
                      ref.invalidate(notificationPageProvider(cursors.last)),
                  child: const UiText('Retry'),
                );
              }
              if (last.isLoading) return const ContentPlaceholder();
              final page = last.value;
              if (page?.length == notificationPageSize) {
                final cursor = page!.last;
                return TextButton(
                  onPressed: () => setState(
                    () => cursors.add((date: cursor.date, id: cursor.id)),
                  ),
                  child: const UiText('Load more'),
                );
              }
              return records.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(20),
                      child: UiText('No notifications yet.'),
                    )
                  : const SizedBox.shrink();
            }
            final item = records[index];
            final date = DateTime.tryParse(item.date)?.toLocal();
            return ListTile(
              leading: Icon(
                item.read
                    ? Icons.notifications_none
                    : Icons.notifications_active_outlined,
              ),
              title: Text(item.title ?? context.tr(item.titleKey)),
              subtitle: item.body != null
                  ? Text(item.body!)
                  : date == null
                  ? null
                  : Text(
                      MaterialLocalizations.of(context).formatShortDate(date),
                    ),
              onTap: () => unawaited(_open(item)),
            );
          },
        ),
      ),
    );
  }
}
