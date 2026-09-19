import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';

class LandmarkRecognitionService {
  static String get baseUrl => ApiConfig.baseUrl;

  static Future<String?> recognizeLandmark(File imageFile) async {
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

      return data['landmark']?.toString();
    } catch (e) {
      print('Recognition error: $e');
      return null;
    }
  }
}
