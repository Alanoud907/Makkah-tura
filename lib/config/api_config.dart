import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ApiConfig {
  static const _defined = String.fromEnvironment('API_BASE_URL');
  static String? _saved;
  static Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    _saved = prefs.getString('api_base_url');
  }

  static String get defaultUrl {
    if (_defined.isNotEmpty) return _defined.replaceAll(RegExp(r'/+$'), '');
    if (kIsWeb) {
      final host = Uri.base.host.isEmpty ? '127.0.0.1' : Uri.base.host;
      return Uri(
        scheme: Uri.base.scheme == 'https' ? 'https' : 'http',
        host: host,
        port: 5000,
      ).toString();
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:5000';
    }
    return 'http://127.0.0.1:5000';
  }

  static String get baseUrl => _saved ?? defaultUrl;
  static Future<void> setBaseUrl(String value) async {
    final clean = value.trim().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(clean);
    if (uri == null ||
        !['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const FormatException('Enter a valid http or https server URL');
    }
    if (kIsWeb && Uri.base.scheme == 'https' && uri.scheme == 'http') {
      throw const FormatException('HTTPS pages require an HTTPS API');
    }
    await (await SharedPreferences.getInstance()).setString(
      'api_base_url',
      clean,
    );
    _saved = clean;
  }
}
