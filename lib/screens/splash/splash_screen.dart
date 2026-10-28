// ============================================================================
// الملف: splash_screen.dart
// الوظيفة: شاشة البداية وتحديد الانتقال الأول داخل التطبيق.
// الأقسام/المسؤوليات الرئيسية:
// - عرض الهوية
// - الانتظار/الانتقال
// - تغيير اللغة داخل Splash ثم الانتقال إلى Onboarding
// ============================================================================
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/app_theme.dart';

import '../onboarding/onboarding_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Future<void> _changeLanguage(Locale locale) async {
    await context.setLocale(locale);

    if (!mounted) return;

    setState(() {});
  }

  void _goToOnboarding() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const OnboardingScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isArabic = context.locale.languageCode == 'ar';

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Stack(
          children: [
            // =========================
            // زر اللغة
            // =========================
            Align(
              alignment: AlignmentDirectional.topEnd,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(top: 14, end: 18),
                child: PopupMenuButton<Locale>(
                  tooltip: 'language'.tr(),
                  onSelected: _changeLanguage,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  color: Colors.white,
                  elevation: 6,
                  offset: const Offset(0, 8),
                  itemBuilder: (context) => [
                    PopupMenuItem<Locale>(
                      value: const Locale('ar'),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isArabic
                                ? Icons.check_circle_rounded
                                : Icons.language_rounded,
                            color: isArabic ? AppColors.gold : AppColors.green,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          const Text(
                            'العربية',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem<Locale>(
                      value: const Locale('en'),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            !isArabic
                                ? Icons.check_circle_rounded
                                : Icons.language_rounded,
                            color: !isArabic ? AppColors.gold : AppColors.green,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          const Text(
                            'English',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ],
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.language_rounded,
                          size: 18,
                          color: AppColors.green,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          isArabic ? 'العربية' : 'English',
                          style: const TextStyle(
                            color: AppColors.green,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 3),
                        const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: AppColors.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // =========================
            // محتوى Splash
            // =========================
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 150,
                    height: 150,
                    decoration: BoxDecoration(
                      color: AppColors.green,
                      borderRadius: BorderRadius.circular(40),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.12),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.location_on,
                      size: 75,
                      color: AppColors.gold,
                    ),
                  ),

                  const SizedBox(height: 30),

                  Text(
                    'app_name'.tr(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 38,
                      fontWeight: FontWeight.bold,
                      color: AppColors.green,
                    ),
                  ),

                  const SizedBox(height: 10),

                  Text(
                    'app_tagline'.tr(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 17,
                      color: AppColors.textSecondary,
                    ),
                  ),

                  const SizedBox(height: 40),

                  // =========================
                  // زر ابدأ الآن
                  // =========================
                  SizedBox(
                    width: 220,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _goToOnboarding,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.green,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(
                        'start_now'.tr(),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
