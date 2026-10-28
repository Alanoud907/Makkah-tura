import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/place_model.dart';
import 'location_service.dart';

class LandmarkRecognitionResult {
  final String status,
      landmark,
      landmarkEn,
      descriptionAr,
      descriptionEn,
      messageAr,
      messageEn,
      source;
  final Place? place;
  final double? latitude, longitude;
  const LandmarkRecognitionResult({
    required this.status,
    required this.landmark,
    required this.landmarkEn,
    required this.descriptionAr,
    required this.descriptionEn,
    required this.messageAr,
    required this.messageEn,
    required this.source,
    this.place,
    this.latitude,
    this.longitude,
  });
  int? get placeId => place?.id;
  // This phase can display an unverified scene, never a verified identity.
  bool get accepted => status == 'makkah_scene';

  factory LandmarkRecognitionResult.fromJson(Map<String, dynamic> data) {
    final rawStatus = data['status']?.toString() ?? 'needs_location';
    final scene = rawStatus == 'recognized' || rawStatus == 'makkah_scene';
    final position = data['photo_location'] is Map
        ? data['photo_location'] as Map
        : null;
    // Fail closed for older backends too: neither their names nor catalog
    // records are independent visual identity evidence. Do not expose them.
    return LandmarkRecognitionResult(
      status: scene ? 'makkah_scene' : rawStatus,
      landmark: scene ? 'مكان غير محدد' : '',
      landmarkEn: scene ? 'Unidentified place' : '',
      descriptionAr: scene
          ? 'وصف عام غير مؤكد: لم يمكن التحقق من هوية المكان المصوّر.'
          : '',
      descriptionEn: scene
          ? 'Unverified general description: the photographed place identity could not be verified.'
          : '',
      messageAr: scene
          ? 'لم يتم التحقق من هوية المكان. موقع التصوير لا يثبت اسم المكان أو الفرع.'
          : data['message_ar']?.toString() ?? '',
      messageEn: scene
          ? 'The place identity is unverified. Capture location does not establish its name or branch.'
          : data['message_en']?.toString() ?? '',
      source: 'unverified',
      place: null,
      latitude: double.tryParse(position?['latitude']?.toString() ?? ''),
      longitude: double.tryParse(position?['longitude']?.toString() ?? ''),
    );
  }
}

class LandmarkRecognitionService {
  static Map<String, String> buildLocationFields({
    double? latitude,
    double? longitude,
    String? locationSource,
    double? locationAccuracyMeters,
    DateTime? locationTimestamp,
    AppLocationPrecision? locationPrecision,
    String? captureMode,
  }) {
    final fields = <String, String>{};
    if (captureMode != null) {
      fields.addAll({'metadata_version': '2', 'capture_mode': captureMode});
    }
    if (latitude == null || longitude == null) return fields;
    fields.addAll({
      'photo_latitude': '$latitude',
      'photo_longitude': '$longitude',
      'location_source': locationSource ?? 'photo_location',
    });
    if (locationAccuracyMeters != null &&
        locationAccuracyMeters.isFinite &&
        locationAccuracyMeters > 0) {
      fields['location_accuracy_m'] = '$locationAccuracyMeters';
    }
    if (locationTimestamp != null) {
      fields['location_timestamp'] = locationTimestamp
          .toUtc()
          .toIso8601String();
    }
    if (locationPrecision != null) {
      fields['location_precision'] = locationPrecision.name;
    }
    return fields;
  }

  static Future<LandmarkRecognitionResult> recognizeLandmark(
    Uint8List bytes, {
    double? latitude,
    double? longitude,
    String? locationSource,
    double? locationAccuracyMeters,
    DateTime? locationTimestamp,
    AppLocationPrecision? locationPrecision,
    String? captureMode,
  }) async {
    if (bytes.length > 10 * 1024 * 1024) {
      throw Exception('حجم الصورة يتجاوز 10 MB / Image exceeds 10 MB');
    }
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('${ApiConfig.baseUrl}/recognize'),
    );
    request.files.add(
      http.MultipartFile.fromBytes('image', bytes, filename: 'photo.jpg'),
    );
    request.fields.addAll(
      buildLocationFields(
        latitude: latitude,
        longitude: longitude,
        locationSource: locationSource,
        locationAccuracyMeters: locationAccuracyMeters,
        locationTimestamp: locationTimestamp,
        locationPrecision: locationPrecision,
        captureMode: captureMode,
      ),
    );
    final response = await http.Response.fromStream(
      await request.send().timeout(const Duration(seconds: 90)),
    ).timeout(const Duration(seconds: 90));
    final data = Map<String, dynamic>.from(jsonDecode(response.body) as Map);
    if (response.statusCode != 200 || data['success'] != true) {
      throw Exception(data['error'] ?? 'Recognition unavailable');
    }
    return LandmarkRecognitionResult.fromJson(data);
  }
}
