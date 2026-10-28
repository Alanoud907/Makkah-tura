import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:makkah_tura1/services/auth_service.dart';
import 'package:makkah_tura1/services/places_service.dart';

http.Response jsonResponse(Map<String, dynamic> body, {int statusCode = 200}) {
  return http.Response(
    jsonEncode(body),
    statusCode,
    headers: const {'content-type': 'application/json'},
  );
}

void setSyntheticSession() {
  UserSession.setUser(
    id: 9001,
    name: 'Synthetic Tester',
    email: 'synthetic@example.invalid',
    role: 'user',
    token: 'test-token-not-real',
  );
}

void main() {
  setUp(() {
    UserSession.clear();
    FavoritesService.clearCache();
  });

  tearDown(() {
    UserSession.clear();
    FavoritesService.clearCache();
  });

  test(
    'registration and login use the expected contracts with mock data',
    () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        final body = Map<String, dynamic>.from(jsonDecode(request.body) as Map);

        if (request.url.path == '/register') {
          expect(request.method, 'POST');
          expect(body, {
            'name': 'Synthetic Tester',
            'email': 'synthetic@example.invalid',
            'password': 'not-a-real-password',
          });
          return jsonResponse({
            'success': true,
            'message': 'created',
          }, statusCode: 201);
        }

        if (request.url.path == '/login') {
          expect(request.method, 'POST');
          expect(body, {
            'email': 'synthetic@example.invalid',
            'password': 'not-a-real-password',
          });
          return jsonResponse({
            'success': true,
            'token': 'test-token-not-real',
            'user': {
              'id': 9001,
              'name': 'Synthetic Tester',
              'email': 'synthetic@example.invalid',
              'role': 'user',
            },
          });
        }

        return jsonResponse({'success': false}, statusCode: 404);
      });

      await http.runWithClient(() async {
        final registration = await AuthService.register(
          name: 'Synthetic Tester',
          email: 'synthetic@example.invalid',
          password: 'not-a-real-password',
        );
        expect(registration['success'], isTrue);

        final login = await AuthService.login(
          email: 'synthetic@example.invalid',
          password: 'not-a-real-password',
        );
        expect(login['success'], isTrue);
        expect(login['user']['id'], 9001);
      }, () => client);

      expect(requests, hasLength(2));
      expect(UserSession.isLoggedIn, isFalse);
    },
  );

  test(
    'favorites load, remove, and add with a synthetic authenticated session',
    () async {
      setSyntheticSession();
      final methods = <String>[];
      final client = MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer test-token-not-real');
        methods.add('${request.method} ${request.url.path}');

        if (request.method == 'GET') {
          return jsonResponse({
            'success': true,
            'favorite_ids': [42],
          });
        }
        return jsonResponse({'success': true});
      });

      await http.runWithClient(() async {
        await FavoritesService.loadForUser(9001);
        expect(FavoritesService.isFavorite(42), isTrue);

        final afterRemove = await FavoritesService.toggleFavorite(
          userId: 9001,
          placeId: 42,
        );
        expect(afterRemove, isFalse);
        expect(FavoritesService.isFavorite(42), isFalse);

        final afterAdd = await FavoritesService.toggleFavorite(
          userId: 9001,
          placeId: 42,
        );
        expect(afterAdd, isTrue);
        expect(FavoritesService.isFavorite(42), isTrue);
      }, () => client);

      expect(methods, [
        'GET /users/9001/favorites',
        'DELETE /users/9001/favorites/42',
        'POST /users/9001/favorites/42',
      ]);
    },
  );

  test(
    'empty reviews and review submission preserve the API contract',
    () async {
      setSyntheticSession();
      final methods = <String>[];
      final client = MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer test-token-not-real');
        methods.add('${request.method} ${request.url.path}');

        if (request.method == 'GET') {
          return jsonResponse({
            'success': true,
            'rating': 0.0,
            'review_count': 0,
            'reviews': const [],
            'user_review': null,
          });
        }

        expect(Map<String, dynamic>.from(jsonDecode(request.body) as Map), {
          'rating': 4.0,
          'comment': 'Synthetic review',
        });
        return jsonResponse({
          'success': true,
          'rating': 4.0,
          'review_count': 1,
          'reviews': [
            {
              'id': 7001,
              'user_id': 9001,
              'user_name': 'Synthetic Tester',
              'rating': 4.0,
              'comment': 'Synthetic review',
              'created_at': '2026-10-24T00:00:00Z',
            },
          ],
          'user_review': {
            'id': 7001,
            'user_id': 9001,
            'user_name': 'Synthetic Tester',
            'rating': 4.0,
            'comment': 'Synthetic review',
            'created_at': '2026-10-24T00:00:00Z',
          },
        });
      });

      await http.runWithClient(() async {
        final empty = await PlaceReviewService.getReviews(placeId: 42);
        expect(empty.rating, 0.0);
        expect(empty.reviewCount, 0);
        expect(empty.reviews, isEmpty);
        expect(empty.currentUserRating, isNull);

        final saved = await PlaceReviewService.submitReview(
          placeId: 42,
          rating: 4.0,
          comment: '  Synthetic review  ',
        );
        expect(saved.rating, 4.0);
        expect(saved.reviewCount, 1);
        expect(saved.currentUserRating, 4.0);
        expect(saved.currentUserComment, 'Synthetic review');
        expect(saved.reviews, hasLength(1));
      }, () => client);

      expect(methods, ['GET /places/42/reviews', 'POST /places/42/reviews']);
    },
  );

  test('my ratings requires a session before making any request', () async {
    var called = false;
    final client = MockClient((_) async {
      called = true;
      return jsonResponse({'success': true, 'reviews': const []});
    });

    await http.runWithClient(() async {
      await expectLater(MyRatingsService.getMyReviews(), throwsException);
    }, () => client);
    expect(called, isFalse);
  });
}
