import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../onboarding/onboarding_screen.dart';

class LanguageScreen extends StatelessWidget {
  const LanguageScreen({super.key});

  Future<void> _selectLanguage(BuildContext context, Locale locale) async {
    await context.setLocale(locale);

    if (!context.mounted) return;

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const OnboardingScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isArabic = context.locale.languageCode == 'ar';

    return Scaffold(
      backgroundColor: const Color(0xFFF8F7F2),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(),

              Container(
                width: 90,
                height: 90,
                decoration: BoxDecoration(
                  color: const Color(0xFF287D5A),
                  borderRadius: BorderRadius.circular(28),
                ),
                child: const Icon(
                  Icons.mosque_rounded,
                  color: Color(0xFFD8B45A),
                  size: 48,
                ),
              ),

              const SizedBox(height: 28),

              Text(
                'app_name'.tr(),
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF287D5A),
                ),
              ),

              const SizedBox(height: 10),

              Text(
                'language'.tr(),
                style: const TextStyle(fontSize: 18, color: Color(0xFF777777)),
              ),

              const SizedBox(height: 40),

              _LanguageButton(
                title: 'العربية',
                subtitle: 'Arabic',
                selected: isArabic,
                onTap: () => _selectLanguage(context, const Locale('ar')),
              ),

              const SizedBox(height: 16),

              _LanguageButton(
                title: 'English',
                subtitle: 'English',
                selected: !isArabic,
                onTap: () => _selectLanguage(context, const Locale('en')),
              ),

              const Spacer(),

              Text(
                'app_tagline'.tr(),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: Color(0xFF777777)),
              ),

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _LanguageButton extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _LanguageButton({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF287D5A) : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? const Color(0xFF287D5A) : const Color(0xFFE0DED6),
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.check_circle_rounded : Icons.language_rounded,
              color: selected
                  ? const Color(0xFFD8B45A)
                  : const Color(0xFF287D5A),
            ),

            const SizedBox(width: 14),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: selected ? Colors.white : const Color(0xFF222222),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 13,
                      color: selected
                          ? Colors.white70
                          : const Color(0xFF777777),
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
