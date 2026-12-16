import 'package:flutter/material.dart';
import '../core/localization.dart';
import '../core/widgets.dart';
import '../core/swipe_back_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/theme.dart';
import '../core/preferences.dart';
import '../core/navigation_bar.dart';
import '../features/marketplace/screens.dart';
import '../features/marketplace/view_model.dart';
import '../features/marketplace/public_seller_screen.dart';
import '../features/marketplace/forms.dart';
import '../features/auth/auth_screens.dart';
import '../features/auth/splash_screen.dart';
import '../features/account/account_screen.dart';
import '../features/account/settings_screen.dart';
import '../features/account/info_screens.dart';
import '../features/chat/chat_screens.dart';
import '../features/home/home_screen.dart';
import '../features/listings/listing_wizard.dart';
import '../features/listings/listing_draft.dart';
import '../features/listings/my_listings_screen.dart';
import '../features/categories/category_listings_screen.dart';
import '../features/auth/auth_providers.dart';
import '../features/auth/session_view_model.dart';
import '../features/auth/password_update_screen.dart';
import '../features/auth/recovery_link_screen.dart';
import '../features/auth/recovery_providers.dart';
import '../features/auth/recovery_coordinator.dart';
import '../features/account/profile_view_model.dart';
import '../features/notifications/notification_widgets.dart';
import '../features/notifications/push_notifications.dart';

// Demo router is retained for existing preview/widget-test callers.
final appRouter = createAppRouter();

GoRouter createAppRouter({
  Listenable? refreshListenable,
  GoRouterRedirect? redirect,
}) => GoRouter(
  initialLocation: '/',
  refreshListenable: refreshListenable,
  redirect: redirect,
  routes: [
    GoRoute(path: '/', builder: (_, _) => const WelcomeScreen()),
    GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
    GoRoute(path: '/login', builder: (_, _) => const AuthScreen()),
    GoRoute(
      path: '/register',
      builder: (_, _) => const AuthScreen(register: true),
    ),
    GoRoute(
      path: '/forgot-password',
      builder: (_, _) => const ForgotPasswordScreen(),
    ),
    GoRoute(
      path: '/update-password',
      builder: (_, _) => const PasswordUpdateScreen(),
    ),
    GoRoute(path: '/recovery', builder: (_, _) => const RecoveryLinkScreen()),
    ShellRoute(
      builder: (_, state, child) =>
          MarketShell(path: state.uri.path, child: child),
      routes: [
        GoRoute(
          path: '/home',
          pageBuilder: (_, s) => _tabPage(s, const HomeScreen()),
        ),
        // Marketplace pages share a navigator so detail/category links never
        // push a second copy of the shell above an existing shell page.
        _swipeRoute(
          path: '/categories',
          builder: (_, _) => const CategoriesScreen(),
        ),
        _swipeRoute(
          path: '/categories/:categoryId',
          builder: (_, state) => CategoryListingsScreen(
            key: ValueKey('results-${state.pathParameters['categoryId']}'),
            categoryId: state.pathParameters['categoryId']!,
            initialSubcategoryId: state.uri.queryParameters['subcategory'],
          ),
        ),
        GoRoute(
          path: '/messages',
          pageBuilder: (_, s) => _tabPage(s, const ConversationsScreen()),
        ),
        GoRoute(
          path: '/create',
          pageBuilder: (_, s) => _tabPage(s, const ListingWizardScreen()),
        ),
        GoRoute(
          path: '/my-ads',
          pageBuilder: (_, s) => _tabPage(s, const MyListingsScreen()),
        ),
        GoRoute(
          path: '/profile',
          pageBuilder: (_, s) => _tabPage(s, const ProfileScreen()),
        ),
        _swipeRoute(
          path: '/search',
          builder: (_, _) => Scaffold(
            appBar: AppBar(title: const UiText('Explore')),
            body: const SearchScreen(),
          ),
        ),
        _swipeRoute(
          path: '/favorites',
          builder: (_, _) => Scaffold(
            appBar: AppBar(title: const UiText('Favorites')),
            body: const FavoritesScreen(),
          ),
        ),
        _swipeRoute(
          path: '/listing/:id',
          builder: (_, s) => DetailScreen(id: s.pathParameters['id']!),
        ),
        _swipeRoute(
          path: '/seller/:id',
          builder: (_, s) =>
              PublicSellerScreen(key: s.pageKey, id: s.pathParameters['id']!),
        ),
        GoRoute(
          path: '/edit/:id',
          builder: (_, s) => Scaffold(
            body: SafeArea(
              child: ListingWizardScreen(id: s.pathParameters['id']),
            ),
          ),
        ),
        _swipeRoute(
          path: '/chat/:id',
          builder: (_, s) => ChatScreen(id: s.pathParameters['id']!),
        ),
        GoRoute(path: '/request', builder: (_, _) => const RequestForm()),
        _swipeRoute(
          path: '/requests',
          builder: (_, _) => const RequestsScreen(),
        ),
        _swipeRoute(
          path: '/notifications',
          builder: (_, _) => const NotificationsScreen(),
        ),
        _swipeRoute(
          path: '/settings',
          builder: (_, _) => const SettingsScreen(),
        ),
        GoRoute(
          path: '/edit-profile',
          builder: (_, _) => const EditProfileScreen(),
        ),
        _swipeRoute(
          path: '/info/:topic',
          builder: (_, s) => InfoScreen(topic: s.pathParameters['topic']!),
        ),
        _swipeRoute(
          path: '/campaigns',
          builder: (_, _) => Scaffold(
            appBar: AppBar(title: const UiText('Campaign center')),
            body: const CampaignCenter(),
          ),
        ),
        _swipeRoute(
          path: '/offers',
          builder: (_, _) => Scaffold(
            appBar: AppBar(title: const UiText('My offers')),
            body: const OffersPanel(),
          ),
        ),
        _swipeRoute(
          path: '/activity',
          builder: (_, _) => const ActivityScreen(),
        ),
      ],
    ),
  ],
);

GoRoute _swipeRoute({
  required String path,
  required GoRouterWidgetBuilder builder,
}) => GoRoute(
  path: path,
  pageBuilder: (context, state) => SwipeBackPage<void>(
    key: state.pageKey,
    name: state.name ?? state.path,
    child: builder(context, state),
  ),
);

Page<void> _tabPage(GoRouterState state, Widget child) {
  // A pushed tab (for example, a wizard opened from another page) must
  // remain a separate route with normal back behavior.
  final isTabRoot = state.pageKey.value == state.fullPath;
  if (!isTabRoot) {
    if (state.uri.path != '/create') {
      return SwipeBackPage<void>(key: state.pageKey, child: child);
    }
    return MaterialPage<void>(key: state.pageKey, child: child);
  }
  return NoTransitionPage<void>(
    key: const ValueKey('market-tab-root'),
    name: state.uri.path,
    child: _RetainedMarketTabs(path: state.uri.path),
  );
}

class _RetainedMarketTabs extends ConsumerWidget {
  const _RetainedMarketTabs({required this.path});
  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final identity = ref.watch(
      sessionProvider.select((s) => (s.userId, s.recovering)),
    );
    if (path == '/home') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          ref.read(marketProvider.notifier).refreshHomeIfStale();
        }
      });
    }
    return MainSectionSwipe(
      onSwipe: (direction) {
        final index = mainSectionPaths.indexOf(path);
        final next = index + direction;
        if (index < 0 || next < 0 || next >= mainSectionPaths.length) return;
        if (path == '/create' && ref.read(listingDraftProvider).step > 0) {
          return;
        }
        GoRouter.of(context).go(mainSectionPaths[next]);
      },
      child: _MarketTabStack(key: ValueKey(identity), path: path),
    );
  }
}

class _MarketTabStack extends StatefulWidget {
  const _MarketTabStack({super.key, required this.path});
  final String path;

  @override
  State<_MarketTabStack> createState() => _MarketTabStackState();
}

class _MarketTabStackState extends State<_MarketTabStack> {
  static const tabs = <String, Widget>{
    '/home': HomeScreen(),
    '/messages': ConversationsScreen(),
    '/create': ListingWizardScreen(),
    '/my-ads': MyListingsScreen(),
    '/profile': ProfileScreen(),
  };
  final visited = <String>{};

  @override
  Widget build(BuildContext context) {
    visited.add(widget.path);
    return Stack(
      fit: StackFit.expand,
      children: [
        for (final entry in tabs.entries)
          if (visited.contains(entry.key))
            Offstage(
              key: ValueKey(entry.key),
              offstage: entry.key != widget.path,
              child: TickerMode(
                enabled: entry.key == widget.path,
                child: ExcludeFocus(
                  excluding: entry.key != widget.path,
                  child: PrimaryScrollController.none(child: entry.value),
                ),
              ),
            ),
      ],
    );
  }
}

bool requiresAccount(String path) =>
    const [
      '/messages',
      '/create',
      '/my-ads',
      '/favorites',
      '/edit-profile',
      '/request',
      '/requests',
      '/notifications',
      '/offers',
      '/activity',
    ].contains(path) ||
    path.startsWith('/chat/') ||
    path.startsWith('/edit/');

final routerProvider = Provider<GoRouter>((ref) {
  if (!ref.watch(liveBackendProvider)) return appRouter;
  final refresh = ValueNotifier(0);
  ref.listen(sessionProvider, (_, next) => refresh.value++);
  ref.listen(recoveryStateProvider, (_, next) => refresh.value++);
  final router = createAppRouter(
    refreshListenable: refresh,
    redirect: (_, route) {
      final session = ref.read(sessionProvider);
      final path = route.uri.path;
      final recovery = ref.read(recoveryStateProvider);
      if (recovery.status == RecoveryStatus.failed ||
          recovery.status == RecoveryStatus.verifying) {
        return path == '/recovery' ? null : '/recovery';
      }
      if (session.recovering && path != '/update-password') {
        return '/update-password';
      }
      if (path == '/update-password' && !session.recovering) {
        return '/login';
      }
      if (path == '/recovery') return '/forgot-password';
      if (!session.signedIn &&
          (requiresAccount(path) || path == '/update-password')) {
        return '/login';
      }
      if (session.signedIn && (path == '/login' || path == '/register')) {
        return '/home';
      }
      return null;
    },
  );
  ref.onDispose(router.dispose);
  ref.onDispose(refresh.dispose);
  return router;
});

class AtlantikoApp extends ConsumerWidget {
  const AtlantikoApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Preserve profile provisioning without rebuilding the router widget
    // whenever a network-backed profile or session changes.
    ref.listen(profileProvider, (_, _) {});
    final router = ref.watch(routerProvider);
    final notifications = ref.watch(liveNotificationsProvider);
    return MaterialApp.router(
      title: 'Atlantiko',
      debugShowCheckedModeBanner: false,
      theme: appTheme(false),
      darkTheme: appTheme(true),
      themeMode: ref.watch(preferencesProvider.select((s) => s.themeMode)),
      locale: ref.watch(preferencesProvider.select((s) => s.language.locale)),
      supportedLocales: supportedAppLocales,
      localizationsDelegates: appLocalizationDelegates,
      routerConfig: router,
      scaffoldMessengerKey: notifications ? pushMessengerKey : null,
      builder: notifications
          ? (_, child) => PushLifecycle(router: router, child: child!)
          : null,
    );
  }
}

class MarketShell extends StatefulWidget {
  const MarketShell({super.key, required this.path, required this.child});
  final String path;
  final Widget child;
  @override
  State<MarketShell> createState() => _MarketShellState();
}

class _MarketShellState extends State<MarketShell> {
  final bucket = PageStorageBucket();
  String get path => widget.path;
  bool get _showsNavigation =>
      const [
        '/home',
        '/messages',
        '/create',
        '/my-ads',
        '/profile',
      ].contains(path) ||
      path.startsWith('/categories/');
  @override
  Widget build(BuildContext context) => Scaffold(
    extendBody: false,
    body: MarketScrollStorage(
      bucket: bucket,
      child: SafeArea(bottom: false, child: widget.child),
    ),
    bottomNavigationBar:
        !_showsNavigation || MediaQuery.viewInsetsOf(context).bottom > 0
        ? null
        : FloatingMarketNavigation(path: path),
  );
}
