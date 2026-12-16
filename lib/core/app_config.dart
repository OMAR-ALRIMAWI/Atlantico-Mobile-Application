class AppConfig {
  const AppConfig({
    this.demo = false,
    this.environment = 'development',
    this.url = '',
    this.publishableKey = '',
  });
  factory AppConfig.fromEnvironment() => resolve(
    environment: const String.fromEnvironment(
      'APP_ENV',
      defaultValue: 'development',
    ),
    demo: const bool.fromEnvironment('DEMO_MODE'),
    url: const String.fromEnvironment('SUPABASE_URL'),
    publishableKey: const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
  );
  static AppConfig resolve({
    String environment = 'development',
    bool demo = false,
    String url = '',
    String publishableKey = '',
  }) {
    return AppConfig(
      demo: demo,
      environment: environment,
      url: url,
      publishableKey: publishableKey,
    );
  }

  final bool demo;
  final String environment, url, publishableKey;
  void validate() {
    if (!['development', 'staging', 'production'].contains(environment)) {
      throw const FormatException(
        'APP_ENV must be development, staging or production.',
      );
    }
    if (demo) {
      if (environment != 'development') {
        throw const FormatException('Demo mode is development-only.');
      }
      return;
    }
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !RegExp(r'^sb_publishable_[A-Za-z0-9_-]+$').hasMatch(publishableKey)) {
      throw const FormatException(
        'Invalid public backend configuration. Supply both SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY at build time.',
      );
    }
  }
}
