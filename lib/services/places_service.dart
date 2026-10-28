// ============================================================================
// الملف: places_service.dart
// الوظيفة: خدمات المعالم والشخصيات والتقييمات والمفضلة المرتبطة بقاعدة البيانات.
// الأقسام/المسؤوليات الرئيسية:
// - جلب المعالم
// - جلب الشخصيات المرتبطة بالمعلم
// - قراءة التقييمات وإرسال/تحديث تقييم المستخدم
// - مزامنة المفضلة مع MySQL
// ============================================================================
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/place_model.dart';
import 'auth_service.dart';

class PlacesService {
  static String get baseUrl => ApiConfig.baseUrl;

  static Future<List<Place>> getPlaces() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/places'));
      final data = jsonDecode(response.body);

      if (response.statusCode != 200 || data['success'] != true) {
        throw Exception(data['error']?.toString() ?? 'Failed to load places');
      }

      final List placesJson = data['places'] ?? [];
      return placesJson
          .map((place) => Place.fromJson(Map<String, dynamic>.from(place)))
          .toList();
    } catch (e) {
      throw Exception('Places API error: $e');
    }
  }
}

class PlacePeopleService {
  static String get baseUrl => ApiConfig.baseUrl;

  static Future<List<PlacePerson>> getPeople(int placeId) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/places/$placeId/people'),
      );
      final data = jsonDecode(response.body);

      if (response.statusCode != 200 || data['success'] != true) {
        throw Exception(data['error']?.toString() ?? 'Failed to load people');
      }

      final List peopleJson = data['people'] ?? [];
      return peopleJson
          .map((item) => PlacePerson.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (e) {
      throw Exception('Place people API error: $e');
    }
  }
}

class PlaceReviewSummary {
  final double rating;
  final int reviewCount;
  final double? currentUserRating;
  final String currentUserComment;
  final List<PlaceReview> reviews;

  const PlaceReviewSummary({
    required this.rating,
    required this.reviewCount,
    required this.currentUserRating,
    required this.currentUserComment,
    required this.reviews,
  });
}

class PlaceReviewService {
  static String get baseUrl => ApiConfig.baseUrl;

  static PlaceReviewSummary _summaryFromData(Map<String, dynamic> data) {
    final List rawReviews = data['reviews'] is List
        ? data['reviews']
        : const [];
    final dynamic userReview = data['user_review'];

    return PlaceReviewSummary(
      rating: double.tryParse(data['rating']?.toString() ?? '') ?? 0,
      reviewCount: int.tryParse(data['review_count']?.toString() ?? '') ?? 0,
      currentUserRating: userReview is Map && userReview['rating'] != null
          ? double.tryParse(userReview['rating'].toString())
          : null,
      currentUserComment: userReview is Map
          ? userReview['comment']?.toString() ?? ''
          : '',
      reviews: rawReviews
          .map((item) => PlaceReview.fromJson(Map<String, dynamic>.from(item)))
          .toList(),
    );
  }

  static Future<PlaceReviewSummary> getReviews({required int placeId}) async {
    try {
      final uri = Uri.parse('$baseUrl/places/$placeId/reviews');
      final response = await http.get(uri, headers: UserSession.authHeaders);
      final data = Map<String, dynamic>.from(jsonDecode(response.body));

      if (response.statusCode != 200 || data['success'] != true) {
        throw Exception(data['error']?.toString() ?? 'Failed to load reviews');
      }

      return _summaryFromData(data);
    } catch (e) {
      throw Exception('Reviews API error: $e');
    }
  }

  static Future<PlaceReviewSummary> submitReview({
    required int placeId,
    required double rating,
    String comment = '',
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/places/$placeId/reviews'),
        headers: UserSession.authHeaders,
        body: jsonEncode({'rating': rating, 'comment': comment.trim()}),
      );
      final data = Map<String, dynamic>.from(jsonDecode(response.body));

      if (response.statusCode != 200 || data['success'] != true) {
        throw Exception(data['error']?.toString() ?? 'Failed to save review');
      }

      // الخادم يعيد القسم كاملًا بعد الحفظ، لذلك تتحدث الصفحة فورًا
      // ولا نعتبر الحفظ فاشلًا بسبب طلب GET ثانٍ.
      return _summaryFromData(data);
    } catch (e) {
      throw Exception('Submit review error: $e');
    }
  }
}

class MyRatingsService {
  static String get baseUrl => ApiConfig.baseUrl;

  static Future<List<UserPlaceReview>> getMyReviews() async {
    if (!UserSession.isLoggedIn) {
      throw Exception('Login session is required');
    }

    try {
      // نعتمد على الـToken نفسه لتحديد صاحب الحساب. هذا يمنع أي اختلاف
      // بين userId المحلي وهوية المستخدم الموجودة داخل الـToken.
      var response = await http.get(
        Uri.parse('$baseUrl/me/reviews'),
        headers: UserSession.authHeaders,
      );

      // توافق فقط مع نسخة Backend أقدم لا تحتوي /me/reviews.
      if (response.statusCode == 404 && UserSession.userId != null) {
        response = await http.get(
          Uri.parse('$baseUrl/users/${UserSession.userId}/reviews'),
          headers: UserSession.authHeaders,
        );
      }

      final dynamic decoded = jsonDecode(response.body);
      final data = decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : <String, dynamic>{};

      if (response.statusCode != 200 || data['success'] != true) {
        if (response.statusCode == 401) {
          throw Exception('SESSION_EXPIRED');
        }
        throw Exception(data['error']?.toString() ?? 'Failed to load ratings');
      }

      final List rawReviews = data['reviews'] is List
          ? data['reviews'] as List
          : const [];
      return rawReviews
          .whereType<Map>()
          .map(
            (item) => UserPlaceReview.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList();
    } catch (e) {
      throw Exception('My ratings API error: $e');
    }
  }
}

class FavoritesService {
  static String get baseUrl => ApiConfig.baseUrl;

  static final Set<int> _favoritePlaceIds = {};
  static int? _loadedUserId;

  static bool isFavorite(int placeId) => _favoritePlaceIds.contains(placeId);
  static List<int> get favoritePlaceIds => _favoritePlaceIds.toList();

  static Future<void> loadForUser(int userId) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/users/$userId/favorites'),
        headers: UserSession.authHeaders,
      );
      final data = jsonDecode(response.body);

      if (response.statusCode != 200 || data['success'] != true) {
        throw Exception(
          data['error']?.toString() ?? 'Failed to load favorites',
        );
      }

      final List ids = data['favorite_ids'] ?? [];
      _favoritePlaceIds
        ..clear()
        ..addAll(
          ids
              .map((id) => int.tryParse(id.toString()) ?? 0)
              .where((id) => id > 0),
        );
      _loadedUserId = userId;
    } catch (e) {
      throw Exception('Favorites API error: $e');
    }
  }

  static Future<void> ensureLoaded(int userId) async {
    if (_loadedUserId != userId) {
      await loadForUser(userId);
    }
  }

  static Future<bool> toggleFavorite({
    required int userId,
    required int placeId,
  }) async {
    await ensureLoaded(userId);
    final shouldRemove = _favoritePlaceIds.contains(placeId);
    final uri = Uri.parse('$baseUrl/users/$userId/favorites/$placeId');

    final response = shouldRemove
        ? await http.delete(uri, headers: UserSession.authHeaders)
        : await http.post(uri, headers: UserSession.authHeaders);
    final data = jsonDecode(response.body);

    if (response.statusCode != 200 || data['success'] != true) {
      throw Exception(data['error']?.toString() ?? 'Failed to update favorite');
    }

    if (shouldRemove) {
      _favoritePlaceIds.remove(placeId);
    } else {
      _favoritePlaceIds.add(placeId);
    }
    return !shouldRemove;
  }

  static Future<void> removeFavorite({
    required int userId,
    required int placeId,
  }) async {
    await ensureLoaded(userId);
    if (!_favoritePlaceIds.contains(placeId)) return;

    final response = await http.delete(
      Uri.parse('$baseUrl/users/$userId/favorites/$placeId'),
      headers: UserSession.authHeaders,
    );
    final data = jsonDecode(response.body);

    if (response.statusCode != 200 || data['success'] != true) {
      throw Exception(data['error']?.toString() ?? 'Failed to remove favorite');
    }
    _favoritePlaceIds.remove(placeId);
  }

  static void clearCache() {
    _favoritePlaceIds.clear();
    _loadedUserId = null;
  }
}
