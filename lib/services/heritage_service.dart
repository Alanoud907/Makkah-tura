// ============================================================================
// الملف: heritage_service.dart
// الوظيفة: الاتصال بـBackend لجلب بيانات التراث.
// الأقسام/المسؤوليات الرئيسية:
// - جلب جميع التصنيفات والعناصر
// - جلب عنصر تراث مفرد
// ============================================================================
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/heritage_model.dart';

class HeritageService {
  static String get baseUrl => ApiConfig.baseUrl;

  static Future<({List<HeritageCategory> categories, List<HeritageItem> items})>
  getHeritage() async {
    final response = await http.get(Uri.parse('$baseUrl/heritage'));

    if (response.statusCode != 200) {
      throw Exception('Failed to load heritage');
    }

    final data = jsonDecode(response.body);

    if (data['success'] != true) {
      throw Exception(data['error']?.toString() ?? 'Failed to load heritage');
    }

    final List categoriesJson = data['categories'] ?? [];

    final List itemsJson = data['items'] ?? [];

    return (
      categories: categoriesJson
          .map(
            (item) =>
                HeritageCategory.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(),

      items: itemsJson
          .map((item) => HeritageItem.fromJson(Map<String, dynamic>.from(item)))
          .toList(),
    );
  }

  static Future<HeritageItem> getHeritageItem(int id) async {
    final response = await http.get(Uri.parse('$baseUrl/heritage/$id'));

    if (response.statusCode != 200) {
      throw Exception('Failed to load heritage item');
    }

    final data = jsonDecode(response.body);

    if (data['success'] != true) {
      throw Exception(
        data['error']?.toString() ?? 'Failed to load heritage item',
      );
    }

    return HeritageItem.fromJson(Map<String, dynamic>.from(data['item']));
  }
}
