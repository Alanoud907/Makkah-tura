// ============================================================================
// الملف: adhkar_screen.dart
// الوظيفة: عرض قسم الأذكار والمحتوى المساند.
// الأقسام/المسؤوليات الرئيسية:
// - قائمة الأذكار
// - التصميم ثنائي اللغة
// ============================================================================
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/app_theme.dart';

class AdhkarScreen extends StatelessWidget {
  const AdhkarScreen({super.key});

  static const green = AppColors.green;
  static const gold = AppColors.gold;
  static const background = AppColors.background;
  static const dark = AppColors.text;
  static const gray = AppColors.textSecondary;

  static const List<Map<String, String>> adhkar = [
    {
      'title': 'سبحان الله',
      'text': 'سبحان الله وبحمده، سبحان الله العظيم.',
      'count': '33 مرة',
      'key': 'subhan_allah',
    },
    {
      'title': 'الحمد لله',
      'text': 'الحمد لله رب العالمين.',
      'count': '33 مرة',
      'key': 'alhamdulillah',
    },
    {
      'title': 'الله أكبر',
      'text': 'الله أكبر، الله أكبر، الله أكبر.',
      'count': '33 مرة',
      'key': 'allahu_akbar',
    },
    {
      'title': 'الاستغفار',
      'text': 'أستغفر الله وأتوب إليه.',
      'count': '100 مرة',
      'key': 'istighfar',
    },
    {
      'title': 'الصلاة على النبي ﷺ',
      'text': 'اللهم صل وسلم على نبينا محمد.',
      'count': '10 مرات',
      'key': 'salawat',
    },
  ];

  @override
  Widget build(BuildContext context) {
    final isArabic = context.locale.languageCode == 'ar';
    final direction = isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr;

    return Directionality(
      textDirection: direction,
      child: Scaffold(
        backgroundColor: background,
        appBar: AppBar(
          backgroundColor: background,
          elevation: 0,
          centerTitle: true,
          title: Text(
            'adhkar'.tr(),
            style: const TextStyle(
              color: dark,
              fontSize: 21,
              fontWeight: FontWeight.w700,
            ),
          ),
          iconTheme: const IconThemeData(color: dark),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
          children: [
            _introCard(context),
            const SizedBox(height: 22),

            Text(
              'selected_adhkar'.tr(),
              style: const TextStyle(
                color: dark,
                fontSize: 23,
                fontWeight: FontWeight.w700,
              ),
            ),

            const SizedBox(height: 5),

            Text(
              'adhkar_subtitle'.tr(),
              style: const TextStyle(color: gray, fontSize: 13),
            ),

            const SizedBox(height: 16),

            ...adhkar.map((dhikr) => _adhkarCard(context, dhikr, isArabic)),
          ],
        ),
      ),
    );
  }

  Widget _introCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: green,
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.auto_awesome_rounded, color: gold, size: 30),
          const SizedBox(height: 14),
          Text(
            'remember_your_lord'.tr(),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 25,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'adhkar_intro_subtitle'.tr(),
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _adhkarCard(
    BuildContext context,
    Map<String, String> dhikr,
    bool isArabic,
  ) {
    final key = dhikr['key']!;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: green.withValues(alpha: .10),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.favorite_border_rounded,
                  color: green,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${key}_title'.tr(),
                  textAlign: isArabic ? TextAlign.right : TextAlign.left,
                  style: const TextStyle(
                    color: dark,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '${key}_count'.tr(),
                textAlign: isArabic ? TextAlign.right : TextAlign.left,
                style: const TextStyle(
                  color: gold,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          Text(
            '${key}_text'.tr(),
            textAlign: isArabic ? TextAlign.right : TextAlign.left,
            style: const TextStyle(color: dark, fontSize: 17, height: 1.9),
          ),
        ],
      ),
    );
  }
}
