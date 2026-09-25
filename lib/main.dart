// ============================================================================
// الملف: main.dart
// الوظيفة: نقطة تشغيل تطبيق Flutter وتهيئة الترجمة والثيم والشاشة الأولى.
// الأقسام/المسؤوليات الرئيسية:
// - تهيئة EasyLocalization
// - إنشاء MaterialApp
// - ربط الثيم وشاشة Splash
// ============================================================================
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import 'core/app_theme.dart';

import 'screens/splash/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await EasyLocalization.ensureInitialized();

  runApp(
    EasyLocalization(
      supportedLocales: const [Locale('ar'), Locale('en')],
      path: 'assets/translations',
      fallbackLocale: const Locale('ar'),
      startLocale: const Locale('ar'),
      saveLocale: true,
      child: const MakkahTuraApp(),
    ),
  );
}

class MakkahTuraApp extends StatelessWidget {
  const MakkahTuraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'مكة تُرى',
      theme: AppTheme.light,

      localizationsDelegates: context.localizationDelegates,
      supportedLocales: context.supportedLocales,
      locale: context.locale,

      builder: (context, child) {
        final isArabic = context.locale.languageCode == 'ar';

        return Directionality(
          textDirection: isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr,
          child: child!,
        );
      },

      home: const SplashScreen(),
    );
  }
}
