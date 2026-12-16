import 'dart:convert';

import 'package:atlantiko/features/marketplace/marketplace_repository.dart';
import 'package:atlantiko/features/marketplace/models.dart';
import 'package:atlantiko/features/marketplace/supabase_marketplace_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const listingId = '20000000-0000-4000-8000-000000000001';
const sellerId = '10000000-0000-4000-8000-000000000001';

http.Response jsonResponse(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

SupabaseClient clientWith(
  Future<http.Response> Function(http.Request) handler,
) => SupabaseClient(
  'https://example.supabase.co',
  'sb_publishable_test',
  httpClient: MockClient((request) async {
    final response = await handler(request);
    return http.Response(
      response.body,
      response.statusCode,
      headers: response.headers,
      request: request,
    );
  }),
  authOptions: const AuthClientOptions(
    autoRefreshToken: false,
    authFlowType: AuthFlowType.implicit,
  ),
);

Map<String, dynamic> publicRow({
  String id = listingId,
  String mode = 'fixed',
  Object? amount = 45,
  String? currency = 'USD',
  String? period,
}) => {
  'id': id,
  'subcategory_id': mode == 'salary' ? 'jobs-postings' : 'shopping-electronics',
  'area_id': 'gombe',
  'title': 'Public marketplace listing',
  'description': 'A sufficiently detailed public listing description.',
  'pricing_mode': mode,
  'price_amount': amount,
  'currency_code': currency,
  'salary_period': period,
  'condition_code': mode == 'salary' ? null : 'like_new',
  'negotiable': false,
  'seller_id': sellerId,
  'seller_display_name': 'Public Seller',
  'seller_verified': true,
  'is_featured': false,
  'created_at': '2026-11-12T10:00:00Z',
  'updated_at': '2026-11-12T10:00:00Z',
};

void main() {
  test(
    'search uses the public RPC and maps all approved pricing modes',
    () async {
      late Map<String, dynamic> rpcBody;
      final client = clientWith((request) async {
        if (request.url.path == '/rest/v1/rpc/search_listings') {
          rpcBody = Map<String, dynamic>.from(jsonDecode(request.body) as Map);
          return jsonResponse([
            publicRow(),
            publicRow(
              id: '20000000-0000-4000-8000-000000000002',
              mode: 'free',
              amount: null,
              currency: null,
            ),
            publicRow(
              id: '20000000-0000-4000-8000-000000000003',
              mode: 'contact',
              amount: null,
              currency: null,
            ),
            publicRow(
              id: '20000000-0000-4000-8000-000000000004',
              mode: 'salary',
              amount: '350.000',
              period: 'month',
            ),
          ]);
        }
        if (request.url.path == '/rest/v1/areas') {
          return jsonResponse([
            {'id': 'gombe', 'name': 'Gombe'},
          ]);
        }
        if (request.url.path == '/rest/v1/listing_images') {
          return jsonResponse([]);
        }
        fail('Unexpected request: ${request.method} ${request.url}');
      });
      addTearDown(client.dispose);

      final listings = await SupabaseMarketplaceRepository(client).search(
        const ListingSearchRequest(
          query: 'market',
          categoryId: 'shopping',
          verifiedOnly: true,
        ),
      );

      expect(rpcBody['p_query'], 'market');
      expect(rpcBody['p_category'], 'shopping');
      expect(rpcBody['p_verified'], isTrue);
      expect(rpcBody, isNot(contains('client_request_id')));
      expect(listings.map((listing) => listing.pricingMode), [
        ListingPricingMode.fixed,
        ListingPricingMode.free,
        ListingPricingMode.contact,
        ListingPricingMode.salary,
      ]);
      expect(listings.map((listing) => listing.priceLabel), [
        r'$45',
        'Free',
        'Contact seller',
        r'$350 / month',
      ]);
    },
  );

  test(
    'detail uses safe projections and signs approved private images',
    () async {
      final client = clientWith((request) async {
        if (request.url.path == '/rest/v1/listings') {
          expect(request.url.queryParameters['id'], 'eq.$listingId');
          final row = publicRow(mode: 'salary', amount: 350, period: 'month')
            ..remove('seller_id')
            ..remove('seller_display_name')
            ..remove('seller_verified')
            ..remove('is_featured');
          return jsonResponse([row]);
        }
        if (request.url.path == '/rest/v1/rpc/get_listing_seller') {
          expect(jsonDecode(request.body), {'p_listing_id': listingId});
          return jsonResponse([
            {
              'id': sellerId,
              'display_name': 'Public Seller',
              'verified': true,
              'joined_at': '2025-01-01T00:00:00Z',
            },
          ]);
        }
        if (request.url.path == '/rest/v1/areas') {
          return jsonResponse([
            {'id': 'gombe', 'name': 'Gombe'},
          ]);
        }
        if (request.url.path == '/rest/v1/listing_images') {
          return jsonResponse([
            {
              'listing_id': listingId,
              'object_key': '$sellerId/$listingId/photo.jpg',
              'position': 1,
            },
          ]);
        }
        if (request.url.path == '/storage/v1/object/sign/listing-images') {
          return jsonResponse([
            {
              'path': '$sellerId/$listingId/photo.jpg',
              'signedURL': '/object/sign/listing-images/photo.jpg?token=signed',
            },
          ]);
        }
        fail('Unexpected request: ${request.method} ${request.url}');
      });
      addTearDown(client.dispose);

      final listing = await SupabaseMarketplaceRepository(
        client,
      ).getById(listingId);

      expect(listing, isNotNull);
      expect(listing!.seller, 'Public Seller');
      expect(listing.sellerJoinedAt?.year, 2025);
      expect(listing.priceLabel, r'$350 / month');
      expect(listing.photos, hasLength(1));
      expect(listing.photos.single.url, contains('token=signed'));
    },
  );
}
