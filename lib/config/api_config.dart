// ============================================================================
// الملف: api_config.dart
// الوظيفة: تحديد عنوان Backend حسب منصة التشغيل.
// الأقسام/المسؤوليات الرئيسية:
// - Flutter Web/iOS/desktop
// - Android Emulator
// - إعداد عنوان API المركزي
// ============================================================================
import 'package:flutter/foundation.dart';

class ApiConfig {
  // عناوين Backend المحلية المستخدمة أثناء تشغيل المشروع على الجهاز والمحاكي.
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
