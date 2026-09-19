import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';

class AuthService {
  static String get baseUrl => ApiConfig.baseUrl;

  // =========================================
  // تسجيل مستخدم جديد
  // =========================================

  static Future<Map<String, dynamic>> register({
    required String name,
    required String email,
    required String password,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/register'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'name': name,
          'email': email,
          'password': password,
          'user_type': 'غير محدد',
        }),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 201 && data['success'] == true) {
        return data;
      }

      throw Exception(
        data['error']?.toString() ?? 'حدث خطأ أثناء إنشاء الحساب',
      );
    } catch (e) {
      throw Exception('Register error: $e');
    }
  }

  // =========================================
  // تسجيل الدخول
  // =========================================

  static Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'password': password}),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['success'] == true) {
        return data;
      }

      throw Exception(
        data['error']?.toString() ??
            'البريد الإلكتروني أو كلمة المرور غير صحيحة',
      );
    } catch (e) {
      throw Exception('Login error: $e');
    }
  }

  // =========================================
  // تحديث بيانات المستخدم
  // =========================================

  static Future<Map<String, dynamic>> updateUser({
    required int userId,
    String? name,
    String? email,
    String? userType,
  }) async {
    try {
      final Map<String, dynamic> body = {};

      if (name != null) {
        body['name'] = name;
      }

      if (email != null) {
        body['email'] = email;
      }

      if (userType != null) {
        body['user_type'] = userType;
      }

      final response = await http.put(
        Uri.parse('$baseUrl/users/$userId'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['success'] == true) {
        return data;
      }

      throw Exception(
        data['error']?.toString() ?? 'حدث خطأ أثناء تحديث بيانات المستخدم',
      );
    } catch (e) {
      throw Exception('Update user error: $e');
    }
  }
}
