// ============================================================================
// الملف: landmark_recognition_service.dart
// الوظيفة: رفع الصورة إلى Backend واستقبال نتيجة التعرف وبيانات المعلم الكاملة.
// الأقسام/المسؤوليات الرئيسية:
// - Multipart upload
// - معالجة استجابة /recognize
// - تحويل بيانات المعلم إلى Place
// - تمرير العنوان الوطني والتقييم والصور إلى شاشة النتيجة
// ============================================================================
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/place_model.dart';

class LandmarkRecognitionResult {
  final String landmark;
  final int? placeId;
  final Place? place;

  const LandmarkRecognitionResult({
    required this.landmark,
    required this.placeId,
    required this.place,
  });
}

class LandmarkRecognitionService {
  static String get baseUrl => ApiConfig.baseUrl;

  static Future<LandmarkRecognitionResult?> recognizeLandmark(
    File imageFile,
  ) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/recognize'),
      );

      request.files.add(
        await http.MultipartFile.fromPath('image', imageFile.path),
      );

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode != 200) {
        return null;
      }

      final data = jsonDecode(response.body);

      if (data['success'] != true) {
        return null;
      }

      final landmark = data['landmark']?.toString().trim() ?? '';
      final rawPlaceId = data['place_id'];
      final placeId = rawPlaceId is int
          ? rawPlaceId
          : int.tryParse(rawPlaceId?.toString() ?? '');

      Place? place;
      final rawPlace = data['place'];

      if (rawPlace is Map) {
        place = Place.fromJson(Map<String, dynamic>.from(rawPlace));
      }

      return LandmarkRecognitionResult(
        landmark: landmark,
        placeId: placeId,
        place: place,
      );
    } catch (_) {
      return null;
    }
  }
}
