// ============================================================================
// الملف: heritage_details_screen.dart
// الوظيفة: عرض التفاصيل الكاملة لعنصر تراثي.
// الأقسام/المسؤوليات الرئيسية:
// - الوصف
// - المواد والأدوات والخطوات
// - المصدر الخارجي
// ============================================================================
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_theme.dart';
import '../../core/app_widgets.dart';
import '../../models/heritage_model.dart';
import '../../services/reviewed_content_section.dart';

class HeritageDetailsScreen extends StatelessWidget {
  final HeritageItem item;

  const HeritageDetailsScreen({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final isArabic = context.locale.languageCode == 'ar';

    final direction = isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr;

    return Directionality(
      textDirection: direction,
      child: Scaffold(
        backgroundColor: AppColors.background,

        appBar: AppBar(
          backgroundColor: AppColors.background,
          elevation: 0,
          centerTitle: true,
          title: Text(
            'heritage_details'.tr(),
            style: const TextStyle(
              color: AppColors.green,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          leading: AppIconButton(
            icon: isArabic
                ? Icons.arrow_forward_ios_rounded
                : Icons.arrow_back_ios_new_rounded,
            onPressed: () {
              Navigator.pop(context);
            },
            backgroundColor: Colors.transparent,
            foregroundColor: AppColors.green,
          ),
        ),

        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(context, isArabic),

              const SizedBox(height: 20),

              _infoCard(
                context,
                title: 'heritage_description'.tr(),
                value: item.localizedDescription(isArabic),
                icon: Icons.menu_book_rounded,
              ),

              const SizedBox(height: 14),

              if (item.localizedMaterials(isArabic).trim().isNotEmpty)
                _infoCard(
                  context,
                  title: 'heritage_materials'.tr(),
                  value: item.localizedMaterials(isArabic),
                  icon: Icons.inventory_2_outlined,
                ),

              if (item.localizedTools(isArabic).trim().isNotEmpty) ...[
                const SizedBox(height: 14),
                _infoCard(
                  context,
                  title: 'heritage_tools'.tr(),
                  value: item.localizedTools(isArabic),
                  icon: Icons.construction_outlined,
                ),
              ],

              if (item.localizedSteps(isArabic).trim().isNotEmpty) ...[
                const SizedBox(height: 14),
                _infoCard(
                  context,
                  title: 'heritage_steps'.tr(),
                  value: item.localizedSteps(isArabic),
                  icon: Icons.format_list_numbered_rounded,
                ),
              ],

              const SizedBox(height: 20),
              ReviewedContentSection(id: item.id, shops: true),

              if (item.sourceUrl.trim().isNotEmpty) ...[
                const SizedBox(height: 20),
                AppPrimaryButton(
                  label: 'heritage_source'.tr(),
                  icon: const Icon(
                    Icons.open_in_new_rounded,
                    color: Colors.white,
                  ),
                  onPressed: () async {
                    final uri = Uri.tryParse(item.sourceUrl);

                    if (uri == null) {
                      return;
                    }

                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  },
                ),
              ],

              const SizedBox(height: 25),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool isArabic) {
    return AppCard(
      padding: const EdgeInsets.all(20),
      elevated: true,
      borderRadius: BorderRadius.circular(22),
      child: Column(
        crossAxisAlignment: isArabic
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (item.image.trim().isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: item.image.startsWith('http')
                  ? Image.network(
                      item.image,
                      height: 180,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Icon(Icons.broken_image),
                    )
                  : Image.asset(
                      item.image,
                      height: 180,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Icon(Icons.broken_image),
                    ),
            ),

          const SizedBox(height: 16),

          Text(
            item.localizedTitle(isArabic),
            textAlign: isArabic ? TextAlign.right : TextAlign.left,
            style: const TextStyle(
              color: AppColors.green,
              fontSize: 26,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 7),

          Text(
            item.localizedSubtitle(isArabic),
            textAlign: isArabic ? TextAlign.right : TextAlign.left,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.5,
            ),
          ),
        ],
      ),
    ).appEnter();
  }

  Widget _infoCard(
    BuildContext context, {
    required String title,
    required String value,
    required IconData icon,
  }) {
    final isArabic = context.locale.languageCode == 'ar';

    return AppCard(
      padding: const EdgeInsets.all(18),
      elevated: true,
      borderRadius: BorderRadius.circular(20),
      child: Column(
        crossAxisAlignment: isArabic
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Row(
            textDirection: isArabic
                ? ui.TextDirection.rtl
                : ui.TextDirection.ltr,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.goldSoft,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: AppColors.green),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  textAlign: isArabic ? TextAlign.right : TextAlign.left,
                  style: const TextStyle(
                    color: AppColors.green,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          Text(
            value,
            textAlign: isArabic ? TextAlign.right : TextAlign.left,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 14,
              height: 1.8,
            ),
          ),
        ],
      ),
    );
  }
}
