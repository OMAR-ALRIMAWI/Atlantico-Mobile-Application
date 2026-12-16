import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:atlantiko/core/bootstrap.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Android customer journey: auth, five sections, themes and publishing',
    (tester) async {
      final captureKey = GlobalKey();
      final captures = <Map<String, String>>[];
      binding.reportData = {'captures': captures};
      await tester.pumpWidget(
        RepaintBoundary(key: captureKey, child: const PreferencesBootstrap()),
      );
      await tester.pumpAndSettle();
      Future<void> waitFor(Finder finder) async {
        for (var i = 0; i < 80 && finder.evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(finder, findsOneWidget);
      }

      Future<void> tap(Finder finder) async {
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        if (finder.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            finder,
            250,
            scrollable: find.byType(Scrollable).first,
            maxScrolls: 20,
          );
        }
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> enter(Finder finder, String value) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
        await tester.enterText(finder, value);
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        FocusManager.instance.primaryFocus?.unfocus();
        await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        final editable = find.descendant(
          of: finder,
          matching: find.byType(EditableText),
        );
        expect(tester.widget<EditableText>(editable).controller.text, value);
      }

      Future<void> capture(String name) async {
        await tester.pumpAndSettle();
        final boundary =
            captureKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 1.5);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        captures.add({
          'name': name,
          'png': base64Encode(bytes!.buffer.asUint8List()),
        });
        image.dispose();
      }

      await tester.pumpAndSettle();
      await waitFor(find.byKey(const ValueKey('auth-email')));
      await tap(find.byTooltip('Appearance'));
      await tap(find.byType(DropdownButtonFormField<ThemeMode>));
      await tap(find.text('Light').last);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await capture('android-login');
      await tap(find.text('New to Atlantiko? Create an account'));
      await enter(find.byKey(const ValueKey('auth-name')), 'Alex Demo');
      await enter(
        find.byKey(const ValueKey('auth-email')),
        'alex.demo@example.com',
      );
      await enter(find.byKey(const ValueKey('auth-password')), 'DemoPass123');
      await enter(find.byKey(const ValueKey('auth-confirm')), 'different');
      await tap(find.byKey(const ValueKey('auth-submit')));
      expect(find.text('Passwords do not match'), findsOneWidget);
      await enter(find.byKey(const ValueKey('auth-confirm')), 'DemoPass123');
      await tap(find.byType(Checkbox));
      await capture('android-registration');
      await tap(find.byKey(const ValueKey('auth-submit')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      await waitFor(find.byKey(const ValueKey('nav-0')));
      await capture('android-home-light');
      await tap(find.byKey(const ValueKey('nav-1')));
      await capture('android-chat-list');
      await tap(find.text('Mwamba Plumbing'));
      await enter(
        find.byKey(const ValueKey('chat-input')),
        'Can you help tomorrow?',
      );
      await tap(find.byTooltip('Send message'));
      expect(find.text('Can you help tomorrow?'), findsOneWidget);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await capture('android-conversation');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(find.byKey(const ValueKey('nav-3')));
      await capture('android-my-listings-empty');
      await tap(find.byKey(const ValueKey('nav-2')));
      await capture('android-sell-photos');
      await tap(find.byKey(const ValueKey('wizard-next')));
      expect(find.text('Add at least one photo to continue.'), findsOneWidget);
      await tap(find.byKey(const ValueKey('sample-photo')));
      await tap(find.byKey(const ValueKey('wizard-next')));
      await capture('android-sell-category');
      await tap(find.byKey(const ValueKey('wizard-next')));
      await enter(
        find.byKey(const ValueKey('listing-title')),
        'Wireless headphones, excellent condition',
      );
      await enter(
        find.byKey(const ValueKey('listing-description')),
        'Lightly used headphones with original case. Meet locally to inspect before buying.',
      );
      await tap(find.byKey(const ValueKey('wizard-next')));
      await enter(find.byKey(const ValueKey('listing-price')), '45');
      await tap(find.text('Price is negotiable'));
      await tap(find.byKey(const ValueKey('wizard-next')));
      await capture('android-sell-preview');
      await tap(find.byKey(const ValueKey('wizard-next')));
      expect(
        find.text('Wireless headphones, excellent condition'),
        findsOneWidget,
      );
      await capture('android-my-listings-populated');
      await tap(find.byKey(const ValueKey('nav-4')));
      await capture('android-account-light');
      await tap(find.text('Settings'));
      await tap(find.byType(DropdownButtonFormField<ThemeMode>));
      await tap(find.text('Dark').last);
      await capture('android-settings-dark');
      final preferences = await SharedPreferences.getInstance();
      await preferences.reload();
      expect(preferences.getString('theme'), 'dark');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).first, const Offset(0, 1200));
      await tester.pumpAndSettle();
      await capture('android-account-dark');
      await tap(find.byKey(const ValueKey('nav-0')));
      await capture('android-home-dark');
      await tap(find.byKey(const ValueKey('nav-4')));
      await tap(find.text('Log out'));
      await enter(find.byKey(const ValueKey('auth-email')), 'not-an-email');
      await enter(find.byKey(const ValueKey('auth-password')), 'short');
      await tap(find.byKey(const ValueKey('auth-submit')));
      expect(find.text('Enter a valid email address'), findsOneWidget);
      await tap(find.text('Forgot password?'));
      await enter(
        find.byKey(const ValueKey('reset-email')),
        'alex.demo@example.com',
      );
      await tap(find.text('Send reset instructions'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('You’re all set.'), findsOneWidget);
      await capture('android-reset-success');
      await tap(find.text('Back to log in'));
      await enter(
        find.byKey(const ValueKey('auth-email')),
        'alex.demo@example.com',
      );
      await enter(find.byKey(const ValueKey('auth-password')), 'DemoPass123');
      await tap(find.text('Remember me'));
      await tap(find.byKey(const ValueKey('auth-submit')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      await waitFor(find.byKey(const ValueKey('nav-0')));
      expect(tester.takeException(), isNull);
    },
  );
}
