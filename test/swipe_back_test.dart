import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/frontend_checks.dart' show mountFrontend;
import 'support/swipe_back_checks.dart';

void main() {
  swipeBackChecks();

  testWidgets('right-edge swipe also pops on the iOS transition platform', (
    tester,
  ) async {
    final app = await mountFrontend(tester, live: false);
    unawaited(app.router.push('/settings'));
    await tester.pumpAndSettle();
    final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
    await tester.dragFrom(Offset(width - 5, 120), Offset(-width * .6, 0));
    await tester.pumpAndSettle();
    expect(app.router.state.uri.path, '/home');
  }, variant: const TargetPlatformVariant({TargetPlatform.iOS}));

  testWidgets('Android reserves the system area and accepts the next strip', (
    tester,
  ) async {
    tester.view.systemGestureInsets = const FakeViewPadding(
      left: 24,
      right: 24,
    );
    addTearDown(tester.view.resetSystemGestureInsets);
    final inset = 24 / tester.view.devicePixelRatio;
    final app = await mountFrontend(tester, live: false);
    unawaited(app.router.push('/settings'));
    await tester.pumpAndSettle();
    final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
    await tester.dragFrom(Offset(inset / 2, 120), Offset(width * .6, 0));
    await tester.pumpAndSettle();
    expect(app.router.state.uri.path, '/settings');
    await tester.dragFrom(Offset(inset + 4, 120), Offset(width * .6, 0));
    await tester.pumpAndSettle();
    expect(app.router.state.uri.path, '/home');
  });
}
