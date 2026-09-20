import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../models/place_model.dart';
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

  final List<String> categories = ['الكل', 'دينية', 'تاريخية', 'طبيعية'];

  bool get isArabic => context.locale.languageCode == 'ar';

  ui.TextDirection get textDirection =>
      isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr;

  // =========================================================
  // الترجمة
  // =========================================================

  String categoryLabel(String category) {
    switch (category) {
      case 'الكل':
        return 'category_all'.tr();

      case 'دينية':
        return 'category_religious'.tr();

      case 'تاريخية':
        return 'category_historical'.tr();

      case 'طبيعية':
        return 'category_natural'.tr();

      default:
        return category;
    }
  }

  String placeName(String name) {
    switch (name) {
      case 'المسجد الحرام':
        return 'masjid_haram'.tr();

      case 'غار حراء':
        return 'ghaar_hiraa'.tr();

      case 'جبل النور':
        return 'jabal_alnoor'.tr();

      case 'جبل ثور':
        return 'jabal_thawr'.tr();

      default:
        return name;
    }
  }

  String placeDescription(String description) {
    if (isArabic) {
      return description;
    }

    switch (description) {
      case 'معلم مكة الأبرز':
        return 'masjid_haram_description'.tr();

      case 'رحلة في التاريخ':
        return 'ghaar_hiraa_description'.tr();

      case 'من معالم مكة':
        return 'jabal_alnoor_description'.tr();

      case 'مَعلم تاريخي':
        return 'jabal_thawr_description'.tr();

      default:
        return description;
    }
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
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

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
      if (query.isEmpty) {
        return selectedCategory == 'الكل' || place.category == selectedCategory;
      }

      final arabicName = place.name.toLowerCase();
      final translatedName = placeName(place.name).toLowerCase();

      final matchesSearch =
          arabicName.contains(query) || translatedName.contains(query);

      final matchesCategory =
          selectedCategory == 'الكل' || place.category == selectedCategory;

      return matchesSearch && matchesCategory;
    }).toList();
  }

  // =========================================================
  // فتح تفاصيل المعلم
  // =========================================================

  void openPlaceDetails(Place place) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => PlaceDetailsScreen(place: place)),
    );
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
        backgroundColor: const Color(0xFFF8F7F2),

        // =====================================================
        // AppBar
        // =====================================================
        appBar: AppBar(
          backgroundColor: const Color(0xFFF8F7F2),
          elevation: 0,
          centerTitle: true,

          leading: IconButton(
            onPressed: () {
              if (widget.onBack != null) {
                widget.onBack!();
              } else if (Navigator.canPop(context)) {
                Navigator.pop(context);
              }
            },
            icon: Icon(
              isArabic
                  ? Icons.arrow_back_ios_new_rounded
                  : Icons.arrow_forward_ios_rounded,
              color: const Color(0xFF287D5A),
            ),
          ),

          title: Text(
            'makkah_landmarks'.tr(),
            textDirection: textDirection,
            style: const TextStyle(
              color: Color(0xFF287D5A),
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),

        // =====================================================
        // Body
        // =====================================================
        body: SafeArea(
          child: isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: Color(0xFF287D5A)),
                )
              : errorMessage != null
              ? _buildErrorState()
              : RefreshIndicator(
                  color: const Color(0xFF287D5A),
                  onRefresh: loadPlaces,
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      // =================================================
                      // عنوان الصفحة
                      // =================================================

                      Text(
                        'discover_makkah_landmarks'.tr(),
                        textDirection: textDirection,
                        textAlign: isArabic ? TextAlign.right : TextAlign.left,
                        style: const TextStyle(
                          color: Color(0xFF287D5A),
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 7),

                      Text(
                        'discover_makkah_landmarks_subtitle'.tr(),
                        textDirection: textDirection,
                        textAlign: isArabic ? TextAlign.right : TextAlign.left,
                        style: const TextStyle(
                          color: Color(0xFF777777),
                          fontSize: 14,
                          height: 1.5,
                        ),
                      ),

                      const SizedBox(height: 22),

                      // =================================================
                      // البحث
                      // =================================================
                      TextField(
                        controller: _searchController,

                        textDirection: textDirection,

                        textAlign: isArabic ? TextAlign.right : TextAlign.left,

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
                            color: Color(0xFF287D5A),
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

                      // =================================================
                      // التصنيفات
                      // =================================================
                      SizedBox(
                        height: 45,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,

                          reverse: isArabic,

                          itemCount: categories.length,

                          separatorBuilder: (context, index) =>
                              const SizedBox(width: 10),

                          itemBuilder: (context, index) {
                            final category = categories[index];

                            final isSelected = selectedCategory == category;

                            return GestureDetector(
                              onTap: () {
                                setState(() {
                                  selectedCategory = category;
                                });
                              },

                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 10,
                                ),

                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? const Color(0xFF287D5A)
                                      : Colors.white,

                                  borderRadius: BorderRadius.circular(14),
                                ),

                                child: Text(
                                  categoryLabel(category),

                                  textDirection: textDirection,

                                  style: TextStyle(
                                    color: isSelected
                                        ? Colors.white
                                        : const Color(0xFF287D5A),

                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),

                      const SizedBox(height: 22),

                      // =================================================
                      // النتائج
                      // =================================================
                      if (filtered.isEmpty)
                        _buildEmptyState()
                      else
                        ...filtered.map(
                          (place) => Padding(
                            padding: const EdgeInsets.only(bottom: 15),
                            child: _buildPlaceCard(place),
                          ),
                        ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  // =========================================================
  // بطاقة المعلم
  // =========================================================

  Widget _buildPlaceCard(Place place) {
    return GestureDetector(
      onTap: () {
        openPlaceDetails(place);
      },

      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
        ),

        clipBehavior: Clip.antiAlias,

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ===================================================
            // صورة المعلم
            // ===================================================

            Image.asset(
              place.image,
              height: 190,
              fit: BoxFit.cover,

              errorBuilder: (context, error, stackTrace) {
                return Container(
                  height: 190,
                  color: const Color(0xFFF0F0F0),

                  child: const Icon(
                    Icons.image_not_supported_outlined,
                    color: Color(0xFF999999),
                    size: 45,
                  ),
                );
              },
            ),

            // ===================================================
            // معلومات المعلم
            // ===================================================
            Padding(
              padding: const EdgeInsets.all(17),

              child: Column(
                crossAxisAlignment: isArabic
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,

                children: [
                  // =================================================
                  // الاسم + التصنيف
                  // =================================================

                  Row(
                    textDirection: textDirection,

                    children: [
                      Expanded(
                        child: Text(
                          placeName(place.name),

                          textDirection: textDirection,

                          textAlign: isArabic
                              ? TextAlign.right
                              : TextAlign.left,

                          style: const TextStyle(
                            color: Color(0xFF287D5A),
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),

                      const SizedBox(width: 10),

                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),

                        decoration: BoxDecoration(
                          color: const Color(0xFFF7F0DC),
                          borderRadius: BorderRadius.circular(10),
                        ),

                        child: Text(
                          categoryLabel(place.category),

                          textDirection: textDirection,

                          style: const TextStyle(
                            color: Color(0xFF287D5A),
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 9),

                  // =================================================
                  // الوصف
                  // =================================================
                  Text(
                    placeDescription(place.description),

                    textDirection: textDirection,

                    textAlign: isArabic ? TextAlign.right : TextAlign.left,

                    maxLines: 3,

                    overflow: TextOverflow.ellipsis,

                    style: const TextStyle(
                      color: Color(0xFF777777),
                      fontSize: 13,
                      height: 1.6,
                    ),
                  ),

                  const SizedBox(height: 13),

                  // =================================================
                  // عرض التفاصيل
                  // =================================================
                  Row(
                    textDirection: textDirection,

                    mainAxisAlignment: MainAxisAlignment.start,

                    children: [
                      Icon(
                        isArabic
                            ? Icons.arrow_back_ios_new_rounded
                            : Icons.arrow_forward_ios_rounded,

                        color: const Color(0xFF287D5A),
                        size: 15,
                      ),

                      const SizedBox(width: 5),

                      Text(
                        'view_details'.tr(),

                        textDirection: textDirection,

                        style: const TextStyle(
                          color: Color(0xFF287D5A),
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
    );
  }

  // =========================================================
  // لا توجد نتائج
  // =========================================================

  Widget _buildEmptyState() {
    return Padding(
      padding: const EdgeInsets.only(top: 70),

      child: Column(
        children: [
          const Icon(
            Icons.search_off_rounded,
            color: Color(0xFFAAAAAA),
            size: 55,
          ),

          const SizedBox(height: 15),

          Text(
            'no_results'.tr(),

            textDirection: textDirection,

            textAlign: TextAlign.center,

            style: const TextStyle(
              color: Color(0xFF555555),
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 7),

          Text(
            'no_results_subtitle'.tr(),

            textDirection: textDirection,

            textAlign: TextAlign.center,

            style: const TextStyle(color: Color(0xFF888888), fontSize: 13),
          ),
        ],
      ),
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
              color: Color(0xFF999999),
              size: 60,
            ),

            const SizedBox(height: 18),

            Text(
              'places_load_error'.tr(),

              textDirection: textDirection,

              textAlign: TextAlign.center,

              style: const TextStyle(
                color: Color(0xFF444444),
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 8),

            Text(
              'backend_error_subtitle'.tr(),

              textDirection: textDirection,

              textAlign: TextAlign.center,

              style: const TextStyle(color: Color(0xFF888888), fontSize: 13),
            ),

            const SizedBox(height: 20),

            ElevatedButton(
              onPressed: loadPlaces,

              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF287D5A),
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
