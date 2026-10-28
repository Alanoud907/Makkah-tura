// ============================================================================
// الملف: admin_service.dart
// الوظيفة: جميع اتصالات لوحة الإدارة المحمية مع Backend.
// ملاحظة أمنية: الخادم يتحقق من Bearer Token ومن role=admin في كل مسار.
// ============================================================================
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import 'auth_service.dart';

class AdminService {
  static String get baseUrl => ApiConfig.baseUrl;

  static Map<String, String> get _headers => UserSession.authHeaders;

  static Map<String, dynamic> _decode(http.Response response) {
    final data = jsonDecode(response.body);
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        data['success'] != true) {
      throw Exception(data['error']?.toString() ?? 'Admin request failed');
    }
    return Map<String, dynamic>.from(data);
  }

  static Future<Map<String, dynamic>> getDashboard() async {
    final response = await http.get(
      Uri.parse('$baseUrl/admin/dashboard'),
      headers: _headers,
    );
    return _decode(response);
  }

  static Future<List<Map<String, dynamic>>> getUsers() async {
    final response = await http.get(
      Uri.parse('$baseUrl/admin/users'),
      headers: _headers,
    );
    final data = _decode(response);
    final List raw = data['users'] ?? [];
    return raw.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  static Future<void> updateUserRole({
    required int userId,
    required String role,
  }) async {
    final response = await http.patch(
      Uri.parse('$baseUrl/admin/users/$userId/role'),
      headers: _headers,
      body: jsonEncode({'role': role}),
    );
    _decode(response);
  }

  static Future<List<Map<String, dynamic>>> getPlaces() async {
    final response = await http.get(
      Uri.parse('$baseUrl/admin/places'),
      headers: _headers,
    );
    final data = _decode(response);
    final List raw = data['places'] ?? [];
    return raw.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  static Future<int> createPlace(Map<String, dynamic> payload) async {
    final response = await http.post(
      Uri.parse('$baseUrl/admin/places'),
      headers: _headers,
      body: jsonEncode(payload),
    );
    final data = _decode(response);
    return int.tryParse(data['place_id']?.toString() ?? '') ?? 0;
  }

  static Future<void> updatePlace({
    required int placeId,
    required Map<String, dynamic> payload,
  }) async {
    final response = await http.put(
      Uri.parse('$baseUrl/admin/places/$placeId'),
      headers: _headers,
      body: jsonEncode(payload),
    );
    _decode(response);
  }

  static Future<void> deletePlace(int placeId) async {
    final response = await http.delete(
      Uri.parse('$baseUrl/admin/places/$placeId'),
      headers: _headers,
    );
    _decode(response);
  }

  static Future<List<Map<String, dynamic>>> getReviews() async {
    final response = await http.get(
      Uri.parse('$baseUrl/admin/reviews'),
      headers: _headers,
    );
    final data = _decode(response);
    final List raw = data['reviews'] ?? [];
    return raw.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  static Future<void> deleteReview(int reviewId) async {
    final response = await http.delete(
      Uri.parse('$baseUrl/admin/reviews/$reviewId'),
      headers: _headers,
    );
    _decode(response);
  }
}
