// ============================================================================
// الملف: heritage_screen.dart
// الوظيفة: عرض تصنيفات وعناصر التراث المكي.
// الأقسام/المسؤوليات الرئيسية:
// - جلب Heritage
// - التصنيف/العرض
// - فتح تفاصيل العنصر
// ============================================================================
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/app_widgets.dart';
import '../../models/heritage_model.dart';
import '../../services/heritage_service.dart';
import 'heritage_details_screen.dart';

class HeritageScreen extends StatefulWidget {
  const HeritageScreen({super.key});

  @override
  State<HeritageScreen> createState() => _HeritageScreenState();
}

class _HeritageScreenState extends State<HeritageScreen> {
  List<HeritageCategory> categories = [];

  List<HeritageItem> items = [];

  int? selectedCategory;

  bool isLoading = true;

  String? error;

  bool get isArabic => context.locale.languageCode == 'ar';

  ui.TextDirection get textDirection =>
      isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr;

  @override
  void initState() {
    super.initState();

    loadHeritage();
  }

  Future<void> loadHeritage() async {
    setState(() {
      isLoading = true;
      error = null;
    });

    try {
      final result = await HeritageService.getHeritage();

      if (!mounted) return;

      setState(() {
        categories = result.categories;

        items = result.items;

        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
        error = 'heritage_load_error'.tr();
      });
    }
  }

  List<HeritageItem> get filteredItems {
    if (selectedCategory == null) {
      return items;
    }

    return items.where((item) => item.categoryId == selectedCategory).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: textDirection,
      child: Scaffold(
        backgroundColor: AppColors.background,

        appBar: AppBar(
          backgroundColor: AppColors.background,
          elevation: 0,
          centerTitle: true,
          title: Text(
            'heritage_title'.tr(),
            style: const TextStyle(
              color: AppColors.green,
              fontSize: 21,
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

        body: AppAnimatedSwitcher(
          child: isLoading
              ? const Center(
                  key: ValueKey('heritage_loading'),
                  child: CircularProgressIndicator(color: AppColors.green),
                )
              : error != null
              ? _errorState()
              : RefreshIndicator(
                  key: const ValueKey('heritage_content'),
                  color: AppColors.green,
                  onRefresh: loadHeritage,
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      Text(
                        'heritage_title'.tr(),
                        textAlign: isArabic ? TextAlign.right : TextAlign.left,
                        style: const TextStyle(
                          color: AppColors.green,
                          fontSize: 27,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 7),

                      Text(
                        'heritage_subtitle'.tr(),
                        textAlign: isArabic ? TextAlign.right : TextAlign.left,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                          height: 1.6,
                        ),
                      ),

                      const SizedBox(height: 22),

                      _buildCategories(),

                      const SizedBox(height: 22),

                      ...List.generate(filteredItems.length, (index) {
                        final item = filteredItems[index];

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _buildHeritageCard(item, index),
                        );
                      }),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildCategories() {
    return SizedBox(
      height: 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        reverse: isArabic,
        itemCount: categories.length + 1,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          if (index == 0) {
            final selected = selectedCategory == null;

            return AppCard(
              expandWidth: false,
              onTap: () {
                setState(() {
                  selectedCategory = null;
                });
              },
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              backgroundColor: selected ? AppColors.green : Colors.white,
              elevated: selected,
              borderRadius: BorderRadius.circular(14),
              child: Text(
                'heritage_all'.tr(),
                style: TextStyle(
                  color: selected ? Colors.white : AppColors.green,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            );
          }

          final category = categories[index - 1];

          final selected = selectedCategory == category.id;

          return AppCard(
              expandWidth: false,
            onTap: () {
              setState(() {
                selectedCategory = category.id;
              });
            },
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            backgroundColor: selected ? AppColors.green : Colors.white,
            elevated: selected,
            borderRadius: BorderRadius.circular(14),
            child: Text(
              category.localizedName(isArabic),
              style: TextStyle(
                color: selected ? Colors.white : AppColors.green,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeritageCard(HeritageItem item, int index) {
    return AppCard(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => HeritageDetailsScreen(item: item)),
        );
      },
      padding: const EdgeInsets.all(18),
      elevated: true,
      borderRadius: BorderRadius.circular(20),
      child: Row(
        textDirection: textDirection,
        children: [
          Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              color: AppColors.goldSoft,
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              color: AppColors.green,
              size: 30,
            ),
          ),

          const SizedBox(width: 14),

          Expanded(
            child: Column(
              crossAxisAlignment: isArabic
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                Text(
                  item.localizedTitle(isArabic),
                  textAlign: isArabic ? TextAlign.right : TextAlign.left,
                  style: const TextStyle(
                    color: AppColors.green,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 5),

                Text(
                  item.localizedSubtitle(isArabic),
                  textAlign: isArabic ? TextAlign.right : TextAlign.left,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),

                const SizedBox(height: 8),

                Row(
                  textDirection: textDirection,
                  children: [
                    Text(
                      'heritage_read_more'.tr(),
                      style: const TextStyle(
                        color: AppColors.green,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(width: 5),

                    Icon(
                      isArabic
                          ? Icons.arrow_back_rounded
                          : Icons.arrow_forward_rounded,
                      color: AppColors.green,
                      size: 15,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ).appEnter(delay: Duration(milliseconds: index * 45));
  }

  Widget _errorState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.cloud_off_rounded,
            color: AppColors.textMuted,
            size: 55,
          ),
          const SizedBox(height: 16),
          Text(
            error ?? 'heritage_load_error'.tr(),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton(onPressed: loadHeritage, child: Text('retry'.tr())),
        ],
      ),
    );
  }
}
