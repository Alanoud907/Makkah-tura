// ============================================================================
// الملف: auth_service.dart
// الوظيفة: خدمات المصادقة وإدارة جلسة المستخدم الحالية.
// الأقسام/المسؤوليات الرئيسية:
// - التسجيل والدخول
// - استعادة كلمة المرور
// - تحديث الحساب
// - UserSession
// ============================================================================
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
        body: jsonEncode({'name': name, 'email': email, 'password': password}),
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
  // طلب رمز استعادة كلمة المرور
  // =========================================

  static Future<Map<String, dynamic>> requestPasswordReset({
    required String email,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/forgot-password'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email.trim().toLowerCase()}),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['success'] == true) {
        return data;
      }

      throw Exception(
        data['error']?.toString() ?? 'تعذر إرسال رمز استعادة كلمة المرور',
      );
    } catch (e) {
      throw Exception('Password reset request error: $e');
    }
  }

  // =========================================
  // التحقق من رمز الاستعادة
  // =========================================

  static Future<Map<String, dynamic>> verifyResetCode({
    required String email,
    required String code,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/verify-reset-code'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email.trim().toLowerCase(),
          'code': code.trim(),
        }),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['success'] == true) {
        return data;
      }

      throw Exception(
        data['error']?.toString() ?? 'رمز التحقق غير صحيح أو منتهي الصلاحية',
      );
    } catch (e) {
      throw Exception('Verify reset code error: $e');
    }
  }

  // =========================================
  // إعادة تعيين كلمة المرور
  // =========================================

  static Future<Map<String, dynamic>> resetPassword({
    required String email,
    required String resetToken,
    required String newPassword,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/reset-password'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email.trim().toLowerCase(),
          'reset_token': resetToken,
          'new_password': newPassword,
        }),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['success'] == true) {
        return data;
      }

      throw Exception(data['error']?.toString() ?? 'تعذر تغيير كلمة المرور');
    } catch (e) {
      throw Exception('Reset password error: $e');
    }
  }

  // =========================================
  // تحديث بيانات المستخدم
  // =========================================

  static Future<Map<String, dynamic>> updateUser({
    required int userId,
    String? name,
    String? email,
    String? currentPassword,
    String? newPassword,
  }) async {
    try {
      final Map<String, dynamic> body = {};

      if (name != null) body['name'] = name;
      if (email != null) body['email'] = email;
      if (currentPassword != null && currentPassword.isNotEmpty) {
        body['current_password'] = currentPassword;
      }
      if (newPassword != null && newPassword.isNotEmpty) {
        body['new_password'] = newPassword;
      }

      final response = await http.put(
        Uri.parse('$baseUrl/users/$userId'),
        headers: UserSession.authHeaders,
        body: jsonEncode(body),
      );

      final dynamic decoded = jsonDecode(response.body);
      final data = decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : <String, dynamic>{};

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

// =========================================================
// جلسة المستخدم المحلية
// =========================================================
// تحفظ بيانات المستخدم الحالي في الذاكرة أثناء تشغيل التطبيق.
// تم دمجها هنا لأنها مرتبطة مباشرة بعملية المصادقة والحساب.

class UserSession {
  static int? userId;
  static String userName = '';
  static String userEmail = '';
  static String userRole = 'user';
  static String authToken = '';

  static bool get isLoggedIn => userId != null && authToken.isNotEmpty;
  static bool get isAdmin => userRole.toLowerCase() == 'admin';

  static Map<String, String> get authHeaders => {
    'Content-Type': 'application/json',
    if (authToken.isNotEmpty) 'Authorization': 'Bearer $authToken',
  };

  static void setUser({
    required int id,
    required String name,
    required String email,
    required String role,
    required String token,
  }) {
    userId = id;
    userName = name;
    userEmail = email;
    userRole = role.trim().isEmpty ? 'user' : role.trim().toLowerCase();
    authToken = token.trim();
  }

  static void updateUser({String? name, String? email}) {
    if (name != null) {
      userName = name;
    }

    if (email != null) {
      userEmail = email;
    }
  }

  static void clear() {
    userId = null;
    userName = '';
    userEmail = '';
    userRole = 'user';
    authToken = '';
  }
}
