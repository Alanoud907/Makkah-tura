// ============================================================================
// الملف: onboarding_screen.dart
// الوظيفة: الشاشات التعريفية الأولى قبل الدخول.
// الأقسام/المسؤوليات الرئيسية:
// - بيانات صفحات التعريف
// - PageView والتنقل
// - الانتقال إلى تسجيل الدخول
// ============================================================================
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/app_theme.dart';

import '../auth/login_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();

  int _currentPage = 0;

  final List<OnboardingData> _pages = [
    const OnboardingData(
      icon: Icons.location_city_rounded,
      titleKey: 'onboarding.discover_title',
      descriptionKey: 'onboarding.discover_description',
    ),
    const OnboardingData(
      icon: Icons.camera_alt_rounded,
      titleKey: 'onboarding.capture_title',
      descriptionKey: 'onboarding.capture_description',
    ),
    const OnboardingData(
      icon: Icons.map_rounded,
      titleKey: 'onboarding.explore_title',
      descriptionKey: 'onboarding.explore_description',
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _nextPage() {
    if (_currentPage < _pages.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    } else {
      _goToLogin();
    }
  }

  void _skip() {
    _goToLogin();
  }

  void _goToLogin() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isArabic = context.locale.languageCode == 'ar';

    return Directionality(
      textDirection: isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(
            children: [
              // =========================
              // زر التخطي
              // =========================
              Align(
                alignment: AlignmentDirectional.topEnd,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                  child: TextButton(
                    onPressed: _skip,
                    child: Text(
                      'skip'.tr(),
                      style: const TextStyle(
                        color: AppColors.green,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),

              // =========================
              // صفحات Onboarding
              // =========================
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _pages.length,
                  onPageChanged: (index) {
                    setState(() {
                      _currentPage = index;
                    });
                  },
                  itemBuilder: (context, index) {
                    final page = _pages[index];

                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 35),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          // =========================
                          // الرسم / الأيقونة
                          // =========================
                          Container(
                            width: 250,
                            height: 250,
                            decoration: BoxDecoration(
                              color: AppColors.green,
                              borderRadius: BorderRadius.circular(80),
                            ),
                            child: Icon(
                              page.icon,
                              size: 110,
                              color: AppColors.gold,
                            ),
                          ),

                          const SizedBox(height: 45),

                          // =========================
                          // العنوان
                          // =========================
                          Text(
                            page.titleKey.tr(),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.bold,
                              color: AppColors.green,
                            ),
                          ),

                          const SizedBox(height: 18),

                          // =========================
                          // الوصف
                          // =========================
                          Text(
                            page.descriptionKey.tr(),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 17,
                              height: 1.7,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),

              // =========================
              // مؤشرات الصفحات
              // =========================
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_pages.length, (index) {
                  final isActive = index == _currentPage;

                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: isActive ? 25 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: isActive ? AppColors.gold : AppColors.border,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  );
                }),
              ),

              const SizedBox(height: 25),

              // =========================
              // زر التالي / ابدأ الآن
              // =========================
              Padding(
                padding: const EdgeInsets.fromLTRB(25, 0, 25, 25),
                child: SizedBox(
                  width: double.infinity,
                  height: 55,
                  child: ElevatedButton(
                    onPressed: _nextPage,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.green,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    child: Text(
                      _currentPage == _pages.length - 1
                          ? 'start_now'.tr()
                          : 'next'.tr(),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class OnboardingData {
  final IconData icon;
  final String titleKey;
  final String descriptionKey;

  const OnboardingData({
    required this.icon,
    required this.titleKey,
    required this.descriptionKey,
  });
}
