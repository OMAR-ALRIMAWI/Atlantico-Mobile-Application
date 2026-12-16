import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../account/profile_view_model.dart';
import '../../core/theme.dart';
import 'view_model.dart';
import '../../core/localization.dart';

Future<void> showNeighborhoodPicker(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => const _NeighborhoodPicker(),
    );

class _NeighborhoodPicker extends ConsumerWidget {
  const _NeighborhoodPicker();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(
      marketProvider.select((state) => state.location),
    );
    final areas = ref.watch(profileAreasProvider);
    Widget option(String name, String key) => ListTile(
      key: ValueKey(key),
      title: Text(name == allNeighborhoods ? context.tr(name) : name),
      trailing: selected == name
          ? const Icon(Icons.check, color: Tokens.primary)
          : null,
      onTap: () {
        ref.read(marketProvider.notifier).location(name);
        Navigator.pop(context);
      },
    );
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .65,
        child: Column(
          children: [
            const ListTile(
              title: UiText('Browse in Kinshasa'),
              subtitle: UiText(
                'Choose a neighborhood. Your exact address is private.',
              ),
            ),
            Expanded(
              child: areas.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const UiText('Neighborhoods could not be loaded.'),
                      TextButton(
                        onPressed: () => ref.invalidate(profileAreasProvider),
                        child: const UiText('Retry'),
                      ),
                    ],
                  ),
                ),
                data: (items) => ListView(
                  children: [
                    option(allNeighborhoods, 'neighborhood-all'),
                    ...items.map(
                      (area) => option(area.name, 'neighborhood-${area.id}'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
