import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:atlantiko/app/app.dart';
import 'package:atlantiko/core/app_config.dart';
import 'package:atlantiko/features/auth/auth_providers.dart';
import 'package:atlantiko/features/categories/category_view_model.dart';
import 'package:atlantiko/features/marketplace/public_seller_screen.dart';
import 'package:atlantiko/features/marketplace/view_model.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _ReadOnlyTransport extends http.BaseClient {
  _ReadOnlyTransport(this.host);
  final String host;
  final _inner = http.Client();
  final samples = <Map<String, Object>>[];
  int requests = 0;
  Duration extraLatency = Duration.zero;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    final read =
        request.method == 'GET' ||
        (request.method == 'POST' &&
            (path == '/storage/v1/object/sign/listing-images' ||
                const [
                  'search_listings',
                  'get_listing_seller',
                  'get_public_seller',
                  'list_public_seller_listings',
                ].any((name) => path == '/rest/v1/rpc/$name')));
    if (!read || request.url.host != host || request.url.scheme != 'https') {
      throw StateError('Blocked non-development read');
    }
    requests++;
    request.followRedirects = false;
    final watch = Stopwatch()..start();
    if (extraLatency != Duration.zero) await Future<void>.delayed(extraLatency);
    final response = await _inner
        .send(request)
        .timeout(const Duration(seconds: 12));
    final headersMs = watch.elapsedMilliseconds;
    final bytes = await response.stream.toBytes().timeout(
      const Duration(seconds: 12),
    );
    samples.add({
      'endpoint': path,
      'status': response.statusCode,
      'headers_ms': headersMs,
      'body_ms': watch.elapsedMilliseconds - headersMs,
    });
    return http.StreamedResponse(
      Stream.value(bytes),
      response.statusCode,
      headers: response.headers,
      request: request,
    );
  }

  @override
  void close() => _inner.close();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Samsung profile benchmark with hosted development data', (
    tester,
  ) async {
    expect(kProfileMode, isTrue);
    final config = AppConfig.fromEnvironment()..validate();
    final uri = Uri.parse(config.url);
    final transport = _ReadOnlyTransport(uri.host);
    final client = SupabaseClient(
      config.url,
      config.publishableKey,
      httpClient: transport,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final container = ProviderContainer(
      overrides: [
        liveBackendProvider.overrideWithValue(true),
        supabaseClientProvider.overrideWithValue(client),
      ],
    );
    final router = container.read(routerProvider);
    final frames = <FrameTiming>[];
    void collect(List<FrameTiming> timing) => frames.addAll(timing);
    SchedulerBinding.instance.addTimingsCallback(collect);
    addTearDown(() async {
      SchedulerBinding.instance.removeTimingsCallback(collect);
      await tester.pumpWidget(const SizedBox());
      container.dispose();
      await client.dispose();
      transport.close();
    });

    Future<void> measure(
      String screen,
      FutureOr<void> Function() navigate,
      Finder shell,
      bool Function() usable, {
      bool Function()? failed,
      Finder? preview,
    }) async {
      final startCalls = transport.requests;
      final startSamples = transport.samples.length;
      final startFrames = frames.length;
      final watch = Stopwatch()..start();
      await navigate();
      int? firstFrame;
      int? firstContent;
      int? previewFrame;
      while (watch.elapsed < const Duration(seconds: 15)) {
        await tester.pump(const Duration(milliseconds: 12));
        if (shell.hitTestable().evaluate().isNotEmpty) {
          firstFrame ??= watch.elapsedMilliseconds;
          if (preview?.hitTestable().evaluate().isNotEmpty == true) {
            previewFrame ??= watch.elapsedMilliseconds;
          }
          if (usable()) {
            firstContent = watch.elapsedMilliseconds;
            break;
          }
          if (failed?.call() == true) break;
        }
      }
      debugPrint(
        'ATL_NAV ${jsonEncode({'screen': screen, 'first_ms': firstFrame, 'content_ms': firstContent, if (preview != null) 'preview_ms': previewFrame, 'calls': transport.requests - startCalls, 'frames': frames.length - startFrames})}',
      );
      for (final sample in transport.samples.skip(startSamples)) {
        debugPrint('ATL_HTTP ${jsonEncode(sample)}');
      }
      await tester.pumpAndSettle();
    }

    router.go('/home');
    await measure(
      'home_cold',
      () => tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AtlantikoApp(),
        ),
      ),
      find.byKey(const ValueKey('home-search')),
      () {
        final state = container.read(marketProvider);
        return !state.loading && state.listings.isNotEmpty;
      },
    );
    final listing = container.read(marketProvider).listings.firstOrNull;
    expect(listing, isNotNull, reason: 'Hosted fixture must be available');
    final category = listing!.categoryId;
    final id = listing.id;
    final title = listing.title;
    bool hasDetail() =>
        container.read(listingDetailProvider(id)).asData?.value != null;
    void push(String path) {
      unawaited(router.push(path));
    }

    await measure(
      'detail_cold',
      () => push('/listing/$id'),
      find.byType(AppBar),
      hasDetail,
      preview: find.text(title),
    );
    router.pop();
    await tester.pumpAndSettle();
    await measure(
      'detail_cached',
      () => push('/listing/$id'),
      find.byType(AppBar),
      hasDetail,
    );
    router.pop();
    await tester.pumpAndSettle();
    await measure(
      'category_cold',
      () => push('/categories/$category'),
      find.byType(AppBar),
      () => container.read(categoryResultsProvider(category)).isNotEmpty,
    );
    router.pop();
    await tester.pumpAndSettle();
    await measure(
      'category_cached',
      () => push('/categories/$category'),
      find.byType(AppBar),
      () => container.read(categoryResultsProvider(category)).isNotEmpty,
    );
    router.pop();
    await tester.pumpAndSettle();
    await measure(
      'account_tab',
      () => tester.tap(find.byKey(const ValueKey('nav-4'))),
      find.text('Account').last,
      () => router.state.uri.path == '/profile',
    );
    await measure(
      'home_tab_cached',
      () => tester.tap(find.byKey(const ValueKey('nav-0'))),
      find.byKey(const ValueKey('home-search')),
      () => container.read(marketProvider).listings.isNotEmpty,
    );
    await measure(
      'search_default',
      () => tester.tap(find.byKey(const ValueKey('home-search'))),
      find.byType(AppBar),
      () => container.read(marketProvider).results.isNotEmpty,
    );
    router.pop();
    await tester.pumpAndSettle();
    final sellerId = listing.sellerId;
    if (sellerId != null) {
      final seller = publicSellerProvider(sellerId);
      final page = sellerListingsProvider((id: sellerId, before: null));
      await measure(
        'seller_cold',
        () => push('/seller/$sellerId'),
        find.byType(AppBar),
        () =>
            container.read(seller).value != null &&
            container.read(page).hasValue,
        failed: () =>
            container.read(seller).hasError || container.read(page).hasError,
      );
      router.pop();
      await tester.pumpAndSettle();
    }
    transport.extraLatency = const Duration(milliseconds: 900);
    container.invalidate(categorySourceProvider(category));
    await measure(
      'category_slow_network',
      () => push('/categories/$category'),
      find.byType(AppBar),
      () => container.read(categoryResultsProvider(category)).isNotEmpty,
      failed: () => container.read(categoryQueryProvider(category)).hasError,
    );
    transport.extraLatency = Duration.zero;
    final media = container.read(listingPhotosProvider(id)).asData?.value;
    final imageUrl = Uri.tryParse(media?.firstOrNull?.url ?? '');
    if (imageUrl != null &&
        imageUrl.scheme == 'https' &&
        imageUrl.host == uri.host) {
      await tester.runAsync(() async {
        final watch = Stopwatch()..start();
        final response = await transport._inner
            .get(imageUrl)
            .timeout(const Duration(seconds: 12));
        final downloadMs = watch.elapsedMilliseconds;
        if (response.statusCode != 200) {
          debugPrint(
            'ATL_PHOTO ${jsonEncode({'status': response.statusCode})}',
          );
          return;
        }
        watch.reset();
        final codec = await ui.instantiateImageCodec(
          response.bodyBytes,
          targetWidth: 640,
        );
        final frame = await codec.getNextFrame();
        debugPrint(
          'ATL_PHOTO ${jsonEncode({'status': response.statusCode, 'bytes': response.bodyBytes.length, 'download_ms': downloadMs, 'decode_ms': watch.elapsedMilliseconds})}',
        );
        frame.image.dispose();
        codec.dispose();
      });
    }
    expect(title, isNotEmpty);
    final builds =
        frames.map((f) => f.buildDuration.inMicroseconds / 1000).toList()
          ..sort();
    final rasters =
        frames.map((f) => f.rasterDuration.inMicroseconds / 1000).toList()
          ..sort();
    debugPrint(
      'ATL_FRAMES ${jsonEncode({'samples': builds.length, 'build_p50_ms': builds.isEmpty ? null : builds[builds.length ~/ 2], 'raster_p50_ms': rasters.isEmpty ? null : rasters[rasters.length ~/ 2]})}',
    );
  }, timeout: const Timeout(Duration(minutes: 3)));
}
