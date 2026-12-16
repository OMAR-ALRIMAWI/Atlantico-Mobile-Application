import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/app.dart';
import 'preferences.dart';

/// Paints the application immediately, then hydrates local preferences without
/// holding the first Flutter frame behind platform I/O.
class PreferencesBootstrap extends StatefulWidget {
  const PreferencesBootstrap({super.key});

  @override
  State<PreferencesBootstrap> createState() => _PreferencesBootstrapState();
}

class _PreferencesBootstrapState extends State<PreferencesBootstrap> {
  final store = PreferencesStore();

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: [preferencesStoreProvider.overrideWithValue(store)],
      child: _PreferencesLoader(store: store),
    );
  }
}

class _PreferencesLoader extends ConsumerStatefulWidget {
  const _PreferencesLoader({required this.store});
  final PreferencesStore store;

  @override
  ConsumerState<_PreferencesLoader> createState() => _PreferencesLoaderState();
}

class _PreferencesLoaderState extends ConsumerState<_PreferencesLoader> {
  bool ready = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _hydratePreferences();
    });
  }

  Future<void> _hydratePreferences() async {
    try {
      await widget.store.attach(await SharedPreferences.getInstance());
      if (mounted) {
        ref.invalidate(preferencesProvider);
        setState(() => ready = true);
      }
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'Atlantiko bootstrap',
          context: ErrorDescription('while loading local preferences'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) =>
      ready ? const AtlantikoApp() : const SizedBox.shrink();
}
