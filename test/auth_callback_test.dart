import 'package:atlantiko/features/auth/auth_callback.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final page = Uri.parse('https://market.example/');

  test(
    'normal Web launches, including tracking queries, are not callbacks',
    () {
      expect(isWebAuthCallback(page, page), isFalse);
      expect(
        isWebAuthCallback(page.replace(query: 'utm_source=test'), page),
        isFalse,
      );
    },
  );

  test('Web callback accepts same-origin PKCE and expiry signals', () {
    expect(webAuthRedirect(page), 'https://market.example/');
    expect(
      isWebAuthCallback(page.replace(query: 'code=fixture'), page),
      isTrue,
    );
    expect(
      isWebAuthCallback(page.replace(fragment: 'error_code=otp_expired'), page),
      isTrue,
    );
    expect(
      isWebAuthCallback(Uri.parse('https://other.example/?code=fixture'), page),
      isFalse,
    );
    expect(
      isWebAuthCallback(
        page.replace(path: '/other', query: 'code=fixture'),
        page,
      ),
      isFalse,
    );
  });

  test(
    'native development callback remains on the registered scheme and host',
    () {
      expect(isNativeAuthCallback(Uri.parse(nativeAuthCallback)), isTrue);
      expect(
        isNativeAuthCallback(Uri.parse('https://market.example/?code=fixture')),
        isFalse,
      );
    },
  );
}
