import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

final _inactiveReadsProvider = Provider((ref) => <Object, void Function()>{});

// Data screens expose a retry action. Avoid repeated reads during an outage.
Duration? retryMarketRead(int retryCount, Object error) => null;

/// Retains an existing Riverpod value while a route is briefly offscreen.
/// A stale revisit refreshes the same provider, keeping its previous value.
void retainMarketRead(
  Ref ref, {
  Duration freshFor = const Duration(minutes: 2),
}) {
  final loaded = DateTime.now();
  final link = ref.keepAlive();
  final inactive = ref.read(_inactiveReadsProvider);
  ref.onCancel(() {
    inactive[link] = link.close;
    if (inactive.length > 128) {
      inactive.remove(inactive.keys.first)?.call();
    }
  });
  ref.onResume(() {
    inactive.remove(link);
    if (DateTime.now().difference(loaded) >= freshFor) {
      scheduleMicrotask(() {
        if (ref.mounted) ref.invalidateSelf();
      });
    }
  });
  ref.onDispose(() => inactive.remove(link));
}
