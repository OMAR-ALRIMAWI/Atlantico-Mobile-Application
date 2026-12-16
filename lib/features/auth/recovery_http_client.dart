import 'dart:async';

import 'package:http/http.dart' as http;

/// Bounds recovery and marketplace reads without retrying requests.
class RecoveryHttpClient extends http.BaseClient {
  RecoveryHttpClient(
    this._inner, {
    required Uri projectUrl,
    this.deadline = const Duration(seconds: 45),
    this.readDeadline = const Duration(seconds: 15),
  }) : _origin = projectUrl.origin;

  final http.Client _inner;
  final String _origin;
  final Duration deadline;
  final Duration readDeadline;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final url = request.url;
    final recoveryPost = url.path == '/auth/v1/recover';
    final pkceExchange =
        url.path == '/auth/v1/token' &&
        url.queryParameters['grant_type'] == 'pkce';
    final recovery =
        request.method == 'POST' &&
        (recoveryPost || pkceExchange || url.path == '/auth/v1/verify');
    final marketplaceRead =
        url.path.startsWith('/rest/v1/') &&
        (request.method == 'GET' ||
            request.method == 'HEAD' ||
            (request.method == 'POST' &&
                const {
                  '/rest/v1/rpc/search_listings',
                  '/rest/v1/rpc/get_listing_seller',
                  '/rest/v1/rpc/get_public_seller',
                  '/rest/v1/rpc/list_public_seller_listings',
                }.contains(url.path)));
    if (request is! http.Request ||
        url.origin != _origin ||
        !(recovery || marketplaceRead)) {
      return _inner.send(request);
    }

    final abort = Completer<void>();
    final bounded =
        http.AbortableRequest(
            request.method,
            request.url,
            abortTrigger: abort.future,
          )
          ..headers.addAll(request.headers)
          ..bodyBytes = request.bodyBytes
          ..followRedirects = request.followRedirects
          ..maxRedirects = request.maxRedirects
          ..persistentConnection = request.persistentConnection;

    // Include the response body in the deadline. Aborting the local request
    // cannot tell us whether the server already queued the email.
    final response = await _inner
        .send(bounded)
        .then(http.Response.fromStream)
        .timeout(
          recovery ? deadline : readDeadline,
          onTimeout: () {
            abort.complete();
            throw TimeoutException(
              recovery
                  ? 'Recovery response deadline exceeded'
                  : 'Marketplace response deadline exceeded',
            );
          },
        );
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      contentLength: response.contentLength,
      request: response.request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }

  @override
  void close() => _inner.close();
}
