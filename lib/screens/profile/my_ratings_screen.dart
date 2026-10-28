// ============================================================================
// الملف: my_ratings_screen.dart
// الوظيفة: عرض جميع تقييمات المستخدم الحالي المرتبطة بحسابه.
// المسؤوليات:
// - جلب تقييمات الحساب من /me/reviews
// - دعم العربية RTL والإنجليزية LTR
// - عرض المكان والدرجة والتعليق وتاريخ آخر تحديث
// ============================================================================
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../models/place_model.dart';
import '../../services/places_service.dart';

class MyRatingsScreen extends StatefulWidget {
  const MyRatingsScreen({super.key});

  @override
  State<MyRatingsScreen> createState() => _MyRatingsScreenState();
}

class _MyRatingsScreenState extends State<MyRatingsScreen> {
  bool isLoading = true;
  String? errorMessage;
  List<UserPlaceReview> ratings = [];

  bool get isArabic => context.locale.languageCode == 'ar';
  ui.TextDirection get textDirection =>
      isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr;

  @override
  void initState() {
    super.initState();
    _loadRatings();
  }

  Future<void> _loadRatings() async {
    if (mounted) {
      setState(() {
        isLoading = true;
        errorMessage = null;
      });
    }

    try {
      final loaded = await MyRatingsService.getMyReviews();
      if (!mounted) return;
      setState(() {
        ratings = loaded;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final raw = e.toString();
      setState(() {
        isLoading = false;
        errorMessage = raw.contains('SESSION_EXPIRED')
            ? 'session_expired_login_again'.tr()
            : 'my_ratings_load_error'.tr();
      });
    }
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
          leading: IconButton(
            onPressed: () => Navigator.pop(context),
            icon: Icon(
              isArabic
                  ? Icons.arrow_forward_ios_rounded
                  : Icons.arrow_back_ios_new_rounded,
              color: AppColors.green,
            ),
          ),
          title: Text(
            'my_ratings'.tr(),
            textDirection: textDirection,
            style: const TextStyle(
              color: AppColors.green,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        body: SafeArea(
          child: RefreshIndicator(
            color: AppColors.green,
            onRefresh: _loadRatings,
            child: isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.green),
                  )
                : errorMessage != null
                ? ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      const SizedBox(height: 100),
                      Icon(
                        Icons.error_outline_rounded,
                        size: 54,
                        color: AppColors.textMuted,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        errorMessage!,
                        textAlign: TextAlign.center,
                        textDirection: textDirection,
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                      const SizedBox(height: 14),
                      Center(
                        child: OutlinedButton(
                          onPressed: _loadRatings,
                          child: Text('retry'.tr()),
                        ),
                      ),
                    ],
                  )
                : ratings.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      const SizedBox(height: 110),
                      const Icon(
                        Icons.star_border_rounded,
                        size: 60,
                        color: AppColors.gold,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'no_my_ratings'.tr(),
                        textAlign: TextAlign.center,
                        textDirection: textDirection,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(20),
                    itemCount: ratings.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final item = ratings[index];
                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: isArabic
                              ? CrossAxisAlignment.end
                              : CrossAxisAlignment.start,
                          children: [
                            Row(
                              textDirection: textDirection,
                              children: [
                                Expanded(
                                  child: Text(
                                    item.localizedPlaceName(isArabic),
                                    textDirection: textDirection,
                                    textAlign: isArabic
                                        ? TextAlign.right
                                        : TextAlign.left,
                                    style: const TextStyle(
                                      color: AppColors.green,
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                const Icon(
                                  Icons.star_rounded,
                                  color: AppColors.gold,
                                ),
                                Text(
                                  item.rating.toStringAsFixed(1),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 17,
                                  ),
                                ),
                              ],
                            ),
                            if (item.comment.trim().isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(
                                item.comment,
                                textDirection: textDirection,
                                textAlign: isArabic
                                    ? TextAlign.right
                                    : TextAlign.left,
                                style: const TextStyle(
                                  color: AppColors.textSecondary,
                                  height: 1.5,
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Text(
                              '${'last_updated'.tr()}: ${item.createdAt}',
                              textDirection: textDirection,
                              textAlign: isArabic
                                  ? TextAlign.right
                                  : TextAlign.left,
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }
}
