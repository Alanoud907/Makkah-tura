import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../services/auth_service.dart';

class ConnectionSettingsScreen extends StatefulWidget {
  const ConnectionSettingsScreen({super.key});
  @override
  State<ConnectionSettingsScreen> createState() =>
      _ConnectionSettingsScreenState();
}

class _ConnectionSettingsScreenState extends State<ConnectionSettingsScreen> {
  late final TextEditingController _url;
  String? _status;
  bool _busy = false;
  bool get ar => context.locale.languageCode == 'ar';
  @override
  void initState() {
    super.initState();
    _url = TextEditingController(text: ApiConfig.baseUrl);
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _saveAndTest() async {
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      final old = ApiConfig.baseUrl;
      await ApiConfig.setBaseUrl(_url.text);
      if (old != ApiConfig.baseUrl) UserSession.clear();
      final response = await http
          .get(Uri.parse('${ApiConfig.baseUrl}/health'))
          .timeout(const Duration(seconds: 8));
      final data = jsonDecode(response.body) as Map;
      if (response.statusCode != 200 || data['success'] != true) {
        throw Exception('Server unavailable');
      }
      if (!mounted) return;
      setState(() {
        _status = ar
            ? 'تم الاتصال بالخادم. القاعدة: ${data['database_ready'] == true ? 'جاهزة' : 'غير متصلة'}. التعرف: ${data['recognition_ready'] == true ? 'مهيأ' : 'يحتاج مفتاح Gemini'}. إذا تغير الخادم سجلي الدخول مجددًا.'
            : 'Connected. Database: ${data['database_ready'] == true ? 'ready' : 'not connected'}. Recognition: ${data['recognition_ready'] == true ? 'configured' : 'Gemini key needed'}. Sign in again if the server changed.';
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _status =
              '${ar ? 'تعذر الاتصال؛ تأكدي من العنوان والخادم والشبكة' : 'Check server URL, backend and network'}\n$e';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(ar ? 'إعداد اتصال التطبيق' : 'App connection settings'),
    ),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          ar
              ? 'اكتبي عنوان الخادم الذي تريدين اختباره. العنوان يُحفظ على هذا الجهاز.'
              : 'Enter the backend URL to test. It is saved on this device.',
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _url,
          enabled: !_busy,
          textDirection: TextDirection.ltr,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            labelText: 'API URL',
            hintText: 'http://192.168.1.10:5000',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _busy ? null : _saveAndTest,
          child: Text(ar ? 'حفظ وفحص الاتصال' : 'Save and test connection'),
        ),
        TextButton(
          onPressed: _busy
              ? null
              : () {
                  _url.text = ApiConfig.defaultUrl;
                },
          child: Text(ar ? 'العنوان الافتراضي' : 'Default URL'),
        ),
        if (_busy) const Center(child: CircularProgressIndicator()),
        if (_status != null) SelectableText(_status!),
        const SizedBox(height: 20),
        Text(
          ar
              ? 'الجوال الحقيقي: عنوان اللابتوب على شبكة Wi-Fi نفسها. محاكي Android المعتاد: 10.0.2.2. محاكي iOS أو المتصفح على جهاز الخادم: 127.0.0.1. في المحاكيات الأخرى اكتبي عنوان جهاز الخادم أو بوابة المحاكي. للويب على شبكة محلية تعمل الصور؛ الموقع والكاميرا قد يحتاجان HTTPS. الخادم المنشور يجب أن يستخدم HTTPS.'
              : 'Physical phone: laptop IP on the same Wi-Fi. Standard Android emulator: 10.0.2.2. iOS simulator or browser on the backend machine: 127.0.0.1. Other emulators: enter the host address or emulator gateway. Browser camera/location may require HTTPS; gallery upload is available. Hosted APIs should use HTTPS.',
        ),
      ],
    ),
  );
}
