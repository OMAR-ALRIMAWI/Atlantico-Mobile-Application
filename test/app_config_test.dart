import 'package:atlantiko/core/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('unconfigured live builds fail closed', () {
    final config = AppConfig.resolve();
    expect(config.demo, isFalse);
    expect(config.validate, throwsFormatException);
  });

  test('demo requires no backend and is development-only', () {
    AppConfig.resolve(demo: true).validate();
    for (final environment in ['staging', 'production']) {
      expect(
        AppConfig.resolve(environment: environment, demo: true).validate,
        throwsFormatException,
      );
    }
  });

  test('each live environment accepts an explicitly configured project', () {
    for (final environment in ['development', 'staging', 'production']) {
      AppConfig.resolve(
        environment: environment,
        url: 'https://example.invalid',
        publishableKey: 'sb_publishable_placeholder',
      ).validate();
    }
  });

  test('partial configuration and privileged keys fail closed', () {
    expect(
      AppConfig.resolve(url: 'https://example.invalid').validate,
      throwsFormatException,
    );
    expect(
      AppConfig.resolve(
        url: 'https://example.invalid',
        publishableKey: 'sb_secret_placeholder',
      ).validate,
      throwsFormatException,
    );
    expect(
      AppConfig.resolve(environment: 'unknown').validate,
      throwsFormatException,
    );
  });
}
