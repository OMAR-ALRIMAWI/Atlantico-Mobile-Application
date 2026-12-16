import 'dart:convert';
import 'dart:typed_data';

import 'package:atlantiko/features/listings/owner_listing_repository.dart';
import 'package:atlantiko/features/listings/supabase_owner_listing_repository.dart';
import 'package:atlantiko/features/marketplace/models.dart';
import 'package:atlantiko/core/app_failure.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const ownerId = '10000000-0000-4000-8000-000000000001';
const ownListingId = '20000000-0000-4000-8000-000000000001';
const requestId = '21000000-0000-4000-8000-000000000001';
const imageId = '30000000-0000-4000-8000-000000000001';
const imageKey = '$ownerId/$ownListingId/$imageId.png';

http.Response jsonResponse(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

SupabaseClient ownerClient(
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
  authOptions: const AuthClientOptions(autoRefreshToken: false),
);

Map<String, dynamic> ownerRow({String status = 'draft'}) => {
  'id': ownListingId,
  'client_request_id': requestId,
  'subcategory_id': 'shopping-electronics',
  'area_id': 'gombe',
  'title': 'Owner listing title',
  'description': 'A sufficiently detailed owner listing description.',
  'pricing_mode': 'contact',
  'price_amount': null,
  'currency_code': null,
  'salary_period': null,
  'condition_code': 'good',
  'negotiable': false,
  'status': status,
  'moderation_status': 'visible',
  'featured_until': null,
  'created_at': '2026-11-13T10:00:00Z',
  'updated_at': '2026-11-13T10:00:00Z',
};

Map<String, dynamic> imageRow({String uploadState = 'ready'}) => {
  'id': imageId,
  'listing_id': ownListingId,
  'object_key': imageKey,
  'position': 1,
  'upload_state': uploadState,
  'created_at': '2026-11-13T10:00:00Z',
};

void main() {
  test(
    'owner collection uses explicit RPC projections and signed images',
    () async {
      final client = ownerClient((request) async {
        switch (request.url.path) {
          case '/rest/v1/rpc/list_own_listings':
            expect(jsonDecode(request.body), {
              'p_before_created_at': null,
              'p_before_id': null,
              'p_limit': 50,
            });
            return jsonResponse([ownerRow(status: 'archived')]);
          case '/rest/v1/rpc/list_own_listing_images':
            expect(jsonDecode(request.body), {
              'p_listing_ids': [ownListingId],
            });
            return jsonResponse([imageRow()]);
          case '/rest/v1/areas':
            return jsonResponse([
              {'id': 'gombe', 'name': 'Gombe'},
            ]);
          case '/storage/v1/object/sign/listing-images':
            return jsonResponse([
              {
                'path': imageKey,
                'signedURL':
                    '/object/sign/listing-images/photo.png?token=owner',
              },
            ]);
          default:
            fail('Unexpected request: ${request.method} ${request.url}');
        }
      });
      addTearDown(client.dispose);

      final listings = await SupabaseOwnerListingRepository(client).listOwn();

      expect(listings, hasLength(1));
      expect(listings.single.clientRequestId, requestId);
      expect(listings.single.status, ListingStatus.archived);
      expect(listings.single.photos.single.id, imageId);
      expect(listings.single.photos.single.url, contains('token=owner'));
    },
  );

  test('publish reserves, uploads and finalizes before activating', () async {
    var inserted = false;
    var finalized = false;
    var activated = false;
    final progress = <ListingUploadProgress>[];
    final client = ownerClient((request) async {
      final path = request.url.path;
      if (path == '/rest/v1/rpc/list_own_listings') {
        return jsonResponse([]);
      }
      if (path == '/rest/v1/rpc/get_own_listing') {
        return jsonResponse(
          inserted ? [ownerRow(status: activated ? 'active' : 'draft')] : [],
        );
      }
      if (path == '/rest/v1/rpc/list_own_listing_images') {
        return jsonResponse(finalized ? [imageRow()] : []);
      }
      if (path == '/rest/v1/areas') {
        return jsonResponse([
          {'id': 'gombe', 'name': 'Gombe'},
        ]);
      }
      if (path == '/rest/v1/listings' && request.method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['owner_id'], ownerId);
        expect(body['client_request_id'], requestId);
        expect(body, isNot(contains('status')));
        inserted = true;
        return jsonResponse([], 201);
      }
      if (path == '/rest/v1/rpc/reserve_listing_image') {
        expect(jsonDecode(request.body), {
          'p_listing_id': ownListingId,
          'p_position': 1,
          'p_extension': 'png',
        });
        return jsonResponse(imageRow(uploadState: 'pending'));
      }
      if (path == '/storage/v1/object/listing-images/$imageKey' &&
          request.method == 'POST') {
        expect(
          request.headers['content-type'],
          startsWith('multipart/form-data'),
        );
        expect(request.bodyBytes, containsAllInOrder([0x89, 0x50, 0x4e, 0x47]));
        return jsonResponse({'Key': imageKey});
      }
      if (path == '/rest/v1/rpc/finalize_listing_image') {
        finalized = true;
        return jsonResponse(imageRow());
      }
      if (path == '/rest/v1/listings' && request.method == 'PATCH') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (body['status'] == 'active') {
          expect(finalized, isTrue);
          activated = true;
        }
        return jsonResponse([
          {'id': ownListingId},
        ]);
      }
      if (path == '/storage/v1/object/sign/listing-images') {
        return jsonResponse([
          {'path': imageKey, 'signedURL': '/photo.png?token=owner'},
        ]);
      }
      fail('Unexpected request: ${request.method} ${request.url}');
    });
    addTearDown(client.dispose);
    final repository = SupabaseOwnerListingRepository(
      client,
      currentUserId: () => ownerId,
    );
    final png = Uint8List.fromList([
      0x89,
      0x50,
      0x4e,
      0x47,
      0x0d,
      0x0a,
      0x1a,
      0x0a,
      0,
      0,
      0,
      0,
    ]);

    final listing = await repository.publish(
      ListingWriteRequest(
        id: ownListingId,
        clientRequestId: requestId,
        subcategoryId: 'shopping-electronics',
        areaId: 'gombe',
        title: 'Owner listing title',
        description: 'A sufficiently detailed owner listing description.',
        pricingMode: ListingPricingMode.contact,
        conditionCode: 'good',
        negotiable: false,
        photos: [ListingPhoto(name: 'photo.png', bytes: png)],
      ),
      onProgress: progress.add,
    );

    expect(finalized, isTrue);
    expect(activated, isTrue);
    expect(listing.status, ListingStatus.active);
    expect(progress.map((value) => value.completed), [0, 1]);
  });

  test(
    'retry reuses a pending reservation after upload response was lost',
    () async {
      var reservedAgain = false;
      var finalized = false;
      final client = ownerClient((request) async {
        final path = request.url.path;
        if (path == '/rest/v1/rpc/list_own_listings') {
          return jsonResponse([]);
        }
        if (path == '/rest/v1/rpc/get_own_listing') {
          return jsonResponse([
            ownerRow(status: finalized ? 'active' : 'draft'),
          ]);
        }
        if (path == '/rest/v1/rpc/list_own_listing_images') {
          return jsonResponse([
            imageRow(uploadState: finalized ? 'ready' : 'pending'),
          ]);
        }
        if (path == '/rest/v1/areas') {
          return jsonResponse([
            {'id': 'gombe', 'name': 'Gombe'},
          ]);
        }
        if (path == '/rest/v1/listings' && request.method == 'PATCH') {
          return jsonResponse([
            {'id': ownListingId},
          ]);
        }
        if (path == '/rest/v1/rpc/reserve_listing_image') {
          reservedAgain = true;
          fail('Existing reservation must be reused');
        }
        if (path == '/storage/v1/object/listing-images/$imageKey' &&
            request.method == 'POST') {
          return jsonResponse({'message': 'The resource already exists'}, 409);
        }
        if (path == '/rest/v1/rpc/finalize_listing_image') {
          finalized = true;
          return jsonResponse(imageRow());
        }
        if (path == '/storage/v1/object/sign/listing-images') {
          return jsonResponse([
            {'path': imageKey, 'signedURL': '/photo.png?token=owner'},
          ]);
        }
        fail('Unexpected request: ${request.method} ${request.url}');
      });
      addTearDown(client.dispose);
      final repository = SupabaseOwnerListingRepository(
        client,
        currentUserId: () => ownerId,
      );
      final listing = await repository.publish(
        ListingWriteRequest(
          id: ownListingId,
          clientRequestId: requestId,
          subcategoryId: 'shopping-electronics',
          areaId: 'gombe',
          title: 'Owner listing title',
          description: 'A sufficiently detailed owner listing description.',
          pricingMode: ListingPricingMode.contact,
          conditionCode: 'good',
          negotiable: false,
          photos: [
            ListingPhoto(
              name: 'photo.png',
              bytes: Uint8List.fromList([
                0x89,
                0x50,
                0x4e,
                0x47,
                0x0d,
                0x0a,
                0x1a,
                0x0a,
              ]),
            ),
          ],
        ),
      );
      expect(reservedAgain, isFalse);
      expect(finalized, isTrue);
      expect(listing.status, ListingStatus.active);
    },
  );

  test(
    'missing or unauthorized status update is reported as a failure',
    () async {
      final client = ownerClient((request) async {
        expect(request.url.path, '/rest/v1/listings');
        expect(request.method, 'PATCH');
        expect(request.url.queryParameters['select'], 'id');
        return jsonResponse([]);
      });
      addTearDown(client.dispose);
      final repository = SupabaseOwnerListingRepository(client);
      await expectLater(
        repository.archive(ownListingId),
        throwsA(isA<AppFailure>()),
      );
    },
  );

  test('missing owner API fails before inserting any hosted draft', () async {
    var inserted = false;
    final client = ownerClient((request) async {
      if (request.url.path == '/rest/v1/listings') inserted = true;
      expect(request.url.path, '/rest/v1/rpc/list_own_listings');
      return jsonResponse({
        'code': 'PGRST202',
        'message': 'Could not find the function',
      }, 404);
    });
    addTearDown(client.dispose);
    final repository = SupabaseOwnerListingRepository(
      client,
      currentUserId: () => ownerId,
    );
    await expectLater(
      repository.publish(
        ListingWriteRequest(
          id: ownListingId,
          clientRequestId: requestId,
          subcategoryId: 'shopping-electronics',
          areaId: 'gombe',
          title: 'Owner listing title',
          description: 'A sufficiently detailed owner listing description.',
          pricingMode: ListingPricingMode.contact,
          conditionCode: 'good',
          negotiable: false,
          photos: [
            ListingPhoto(
              name: 'photo.png',
              bytes: Uint8List.fromList([
                0x89,
                0x50,
                0x4e,
                0x47,
                0x0d,
                0x0a,
                0x1a,
                0x0a,
              ]),
            ),
          ],
        ),
      ),
      throwsA(isA<AppFailure>()),
    );
    expect(inserted, isFalse);
  });
}
