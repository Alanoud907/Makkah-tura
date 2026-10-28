// ============================================================================
// الملف: places_screen.dart
// الوظيفة: عرض قائمة معالم مكة والبحث/العرض البصري.
// الأقسام/المسؤوليات الرئيسية:
// - جلب Places
// - حالات التحميل والخطأ
// - بطاقات المعالم
// - فتح التفاصيل
// ============================================================================
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/app_widgets.dart';

import '../../models/place_model.dart';
import '../../models/place_presentation.dart';
import '../../services/places_service.dart';

import 'place_details_screen.dart';

class PlacesScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const PlacesScreen({super.key, this.onBack});

  @override
  State<PlacesScreen> createState() => _PlacesScreenState();
}

class _PlacesScreenState extends State<PlacesScreen> {
  final TextEditingController _searchController = TextEditingController();

  String searchText = '';

  String selectedCategory = 'الكل';

  List<Place> places = [];

  bool isLoading = true;

  String? errorMessage;

  List<String> get categories {
    final values =
        places
            .map((place) => place.category.trim())
            .where((category) => category.isNotEmpty)
            .toSet()
            .toList()
          ..sort((a, b) => categoryLabel(a).compareTo(categoryLabel(b)));
    return ['الكل', ...values];
  }

  bool get isArabic => context.locale.languageCode == 'ar';

  ui.TextDirection get textDirection =>
      isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr;

  // =========================================================
  // الترجمة
  // =========================================================

  String categoryLabel(String category) {
    final key = placeCategoryTranslationKey(category);
    return key == null ? category : key.tr();
  }

  String placeName(Place place) {
    return place.localizedName(isArabic);
  }

  String placeDescription(Place place) {
    return place.localizedDescription(isArabic);
  }

  // =========================================================
  // تحميل المعالم
  // =========================================================

  @override
  void initState() {
    super.initState();
    loadPlaces();
  }

  Future<void> loadPlaces() async {
    if (mounted) {
      setState(() {
        isLoading = true;
        errorMessage = null;
      });
    }

    try {
      final loadedPlaces = await PlacesService.getPlaces();

      if (!mounted) return;

      setState(() {
        places = loadedPlaces;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
        errorMessage = 'places_load_error_full'.tr();
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // =========================================================
  // البحث والفلترة
  // =========================================================

  List<Place> get filteredPlaces {
    final query = searchText.trim().toLowerCase();

    return places.where((place) {
      final matchesCategory =
          selectedCategory == 'الكل' || place.category == selectedCategory;

      if (!matchesCategory) {
        return false;
      }

      if (query.isEmpty) {
        return true;
      }

      final nameArabic = place.name.toLowerCase();

      final nameEnglish = place.nameEn.toLowerCase();

      final translated = place.localizedName(isArabic).toLowerCase();

      return nameArabic.contains(query) ||
          nameEnglish.contains(query) ||
          translated.contains(query);
    }).toList();
  }

  // =========================================================
  // فتح تفاصيل المعلم
  // =========================================================

  Future<void> openPlaceDetails(Place place) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => PlaceDetailsScreen(place: place)),
    );

    // قد يتغير التقييم داخل صفحة التفاصيل؛ نعيد الجلب حتى تظهر
    // الدرجة وعدد التقييمات الجديدة مباشرة عند الرجوع للقائمة.
    if (mounted) {
      await loadPlaces();
    }
  }

  // =========================================================
  // الواجهة
  // =========================================================

  @override
  Widget build(BuildContext context) {
    final filtered = filteredPlaces;

    return Directionality(
      textDirection: textDirection,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          elevation: 0,
          centerTitle: true,
          leading: AppIconButton(
            icon: isArabic
                ? Icons.arrow_forward_ios_rounded
                : Icons.arrow_back_ios_new_rounded,
            onPressed: () {
              if (widget.onBack != null) {
                widget.onBack!();
              } else if (Navigator.canPop(context)) {
                Navigator.pop(context);
              }
            },
            backgroundColor: Colors.transparent,
            foregroundColor: AppColors.green,
          ),
          title: Text(
            'makkah_landmarks'.tr(),
            textDirection: textDirection,
            style: const TextStyle(
              color: AppColors.green,
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        body: SafeArea(
          child: AppAnimatedSwitcher(
            child: isLoading
                ? KeyedSubtree(
                    key: const ValueKey('places_loading'),
                    child: _buildLoadingState(),
                  )
                : errorMessage != null
                ? KeyedSubtree(
                    key: const ValueKey('places_error'),
                    child: _buildErrorState(),
                  )
                : KeyedSubtree(
                    key: const ValueKey('places_content'),
                    child: RefreshIndicator(
                      color: AppColors.green,
                      onRefresh: loadPlaces,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(20),
                        children: [
                          Text(
                            'discover_makkah_landmarks'.tr(),
                            textDirection: textDirection,
                            textAlign: isArabic
                                ? TextAlign.right
                                : TextAlign.left,
                            style: const TextStyle(
                              color: AppColors.green,
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            'discover_makkah_landmarks_subtitle'.tr(),
                            textDirection: textDirection,
                            textAlign: isArabic
                                ? TextAlign.right
                                : TextAlign.left,
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 14,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 22),

                          // البحث
                          TextField(
                            controller: _searchController,
                            textDirection: textDirection,
                            textAlign: isArabic
                                ? TextAlign.right
                                : TextAlign.left,
                            onChanged: (value) {
                              setState(() {
                                searchText = value;
                              });
                            },
                            decoration: InputDecoration(
                              hintText: 'search_landmark'.tr(),
                              hintTextDirection: textDirection,
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                color: AppColors.green,
                              ),
                              filled: true,
                              fillColor: Colors.white,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(18),
                                borderSide: BorderSide.none,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 16,
                              ),
                            ),
                          ),

                          const SizedBox(height: 18),

                          // الأقسام: تظهر دائمًا أسفل البحث ويمكن الضغط عليها مباشرة.
                          Align(
                            alignment: isArabic
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: Text(
                              'landmark_categories'.tr(),
                              textDirection: textDirection,
                              textAlign: isArabic
                                  ? TextAlign.right
                                  : TextAlign.left,
                              style: const TextStyle(
                                color: AppColors.green,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            alignment: isArabic
                                ? WrapAlignment.end
                                : WrapAlignment.start,
                            spacing: 10,
                            runSpacing: 10,
                            children: categories.map((category) {
                              final selected = selectedCategory == category;
                              return ChoiceChip(
                                selected: selected,
                                showCheckmark: false,
                                onSelected: (_) {
                                  setState(() {
                                    selectedCategory = category;
                                  });
                                },
                                label: Text(
                                  categoryLabel(category),
                                  textDirection: textDirection,
                                  textAlign: isArabic
                                      ? TextAlign.right
                                      : TextAlign.left,
                                ),
                                labelStyle: TextStyle(
                                  color: selected
                                      ? Colors.white
                                      : AppColors.green,
                                  fontWeight: FontWeight.bold,
                                ),
                                selectedColor: AppColors.green,
                                backgroundColor: Colors.white,
                                side: const BorderSide(color: AppColors.border),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                              );
                            }).toList(),
                          ),

                          const SizedBox(height: 22),

                          if (filtered.isEmpty)
                            _buildEmptyState()
                          else
                            ...List.generate(filtered.length, (index) {
                              final place = filtered[index];

                              return Padding(
                                padding: const EdgeInsets.only(bottom: 15),
                                child: _buildPlaceCard(place, index),
                              );
                            }),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  // =========================================================
  // بطاقة المعلم
  // =========================================================

  Widget _buildPlaceCard(Place place, int index) {
    return AppCard(
      onTap: () => openPlaceDetails(place),
      padding: EdgeInsets.zero,
      elevated: true,
      borderRadius: BorderRadius.circular(20),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // الصورة تظهر فقط إذا كانت موجودة
            _buildPlaceImage(place.image),

            Padding(
              padding: const EdgeInsets.all(17),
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
                          placeName(place),
                          textDirection: textDirection,
                          textAlign: isArabic
                              ? TextAlign.right
                              : TextAlign.left,
                          style: const TextStyle(
                            color: AppColors.green,
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.goldSoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            categoryLabel(place.category),
                            textDirection: textDirection,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.green,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 9),

                  Text(
                    placeDescription(place),
                    textDirection: textDirection,
                    textAlign: isArabic ? TextAlign.right : TextAlign.left,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                      height: 1.6,
                    ),
                  ),

                  if (place.rating > 0) ...[
                    const SizedBox(height: 10),
                    Row(
                      textDirection: textDirection,
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          color: AppColors.gold,
                          size: 18,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          place.rating.toStringAsFixed(1),
                          style: const TextStyle(
                            color: AppColors.text,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (place.reviewCount > 0) ...[
                          const SizedBox(width: 5),
                          Text(
                            '(${place.reviewCount})',
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],

                  const SizedBox(height: 13),

                  Row(
                    textDirection: textDirection,
                    children: [
                      Icon(
                        isArabic
                            ? Icons.arrow_back_ios_new_rounded
                            : Icons.arrow_forward_ios_rounded,
                        color: AppColors.green,
                        size: 15,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'view_details'.tr(),
                        textDirection: textDirection,
                        style: const TextStyle(
                          color: AppColors.green,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ).appEnter(delay: Duration(milliseconds: index * 45));
  }

  Widget _buildPlaceImage(String image) {
    final value = image.trim();
    if (value.isEmpty) {
      return Container(
        height: 150,
        color: AppColors.goldSoft,
        alignment: Alignment.center,
        child: const Icon(
          Icons.location_city_rounded,
          color: AppColors.green,
          size: 46,
        ),
      );
    }

    final isNetwork =
        value.startsWith('http://') || value.startsWith('https://');

    if (isNetwork) {
      return Image.network(
        value,
        height: 190,
        width: double.infinity,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _buildPlaceImage(''),
      );
    }

    return Image.asset(
      value,
      height: 190,
      width: double.infinity,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => _buildPlaceImage(''),
    );
  }

  // =========================================================
  // Skeleton
  // =========================================================

  Widget _buildLoadingState() {
    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: 3,
      itemBuilder: (context, index) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 15),
          child: AppSkeleton(
            enabled: true,
            child: AppCard(
              padding: EdgeInsets.zero,
              elevated: true,
              borderRadius: BorderRadius.circular(20),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Column(
                  children: [
                    Container(
                      height: 190,
                      width: double.infinity,
                      color: Colors.white,
                    ),
                    Padding(
                      padding: const EdgeInsets.all(17),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(height: 20, color: Colors.white),
                          const SizedBox(height: 12),
                          Container(height: 45, color: Colors.white),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // =========================================================
  // لا توجد نتائج
  // =========================================================

  Widget _buildEmptyState() {
    return AppEmptyState(
      icon: Icons.search_off_rounded,
      title: 'no_results'.tr(),
      subtitle: 'no_results_subtitle'.tr(),
    );
  }

  // =========================================================
  // حالة الخطأ
  // =========================================================

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              color: AppColors.textMuted,
              size: 60,
            ),
            const SizedBox(height: 18),
            Text(
              'places_load_error'.tr(),
              textDirection: textDirection,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.text,
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'backend_error_subtitle'.tr(),
              textDirection: textDirection,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: loadPlaces,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.green,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text('retry'.tr(), textDirection: textDirection),
            ),
          ],
        ),
      ),
    );
  }
}
