import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/place_model.dart';

class PlacesService {
  static String get baseUrl => ApiConfig.baseUrl;

  static Future<List<Place>> getPlaces() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/places'));

      if (response.statusCode != 200) {
        throw Exception('Failed to load places: ${response.statusCode}');
      }

      final data = jsonDecode(response.body);

      if (data['success'] != true) {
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
