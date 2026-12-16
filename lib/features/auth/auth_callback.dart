/// Existing Android manifest scheme/host; keep the dashboard allowlist identical.
const nativeAuthCallback = 'com.atlantiko.atlantiko://auth-callback/';

String webAuthRedirect(Uri page) => '${page.origin}/';

bool isWebAuthCallback(Uri uri, Uri page) {
  if ((uri.scheme != 'https' && uri.scheme != 'http') ||
      uri.userInfo.isNotEmpty ||
      uri.origin != page.origin ||
      uri.path != '/') {
    return false;
  }
  // A normal browser launch at the same origin is not an Auth callback.
  try {
    final parameters = {
      ...uri.queryParameters,
      ...Uri.splitQueryString(uri.fragment),
    };
    return const [
      'code',
      'access_token',
      'error',
      'error_code',
      'error_description',
    ].any(parameters.containsKey);
  } on FormatException {
    return false;
  }
}

bool isNativeAuthCallback(Uri uri) =>
    uri.scheme == 'com.atlantiko.atlantiko' &&
    uri.host == 'auth-callback' &&
    (uri.path.isEmpty || uri.path == '/') &&
    uri.userInfo.isEmpty &&
    !uri.hasPort;
