import 'package:flutter/foundation.dart';

class ApiConfig {
  static String get baseUrl {
    // Flutter Web - Chrome
    if (kIsWeb) {
      return 'http://127.0.0.1:5000';
    }

    // Android
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:5000';
    }

    // iOS Simulator
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return 'http://127.0.0.1:5000';
    }

    // أي منصة أخرى
    return 'http://127.0.0.1:5000';
  }
}
