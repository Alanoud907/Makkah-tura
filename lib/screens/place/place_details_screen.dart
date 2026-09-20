import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../models/place_model.dart';
import '../../services/favorites_service.dart';
import '../map/map_screen.dart';

class PlaceDetailsScreen extends StatefulWidget {
  final Place? place;

  // القيم القديمة نخليها مؤقتًا حتى لا نكسر الشاشات
  // التي لم نربطها بعد بقاعدة البيانات.
  final String? placeName;
  final String? description;
  final String? image;
  final String? category;

  const PlaceDetailsScreen({
    super.key,
    this.place,
    this.placeName,
    this.description,
    this.image,
    this.category,
  });

  String get displayName => place?.name ?? placeName ?? '';
  String get displayDescription => place?.description ?? description ?? '';
  String get displayImage => place?.image ?? image ?? '';
  String get displayCategory => place?.category ?? category ?? '';

  @override
  State<PlaceDetailsScreen> createState() => _PlaceDetailsScreenState();
}

class _PlaceDetailsScreenState extends State<PlaceDetailsScreen> {
  bool get isArabic => context.locale.languageCode == 'ar';

  ui.TextDirection get textDirection =>
      isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr;

  // =========================================================
  // ترجمة بيانات المعلم
  // =========================================================

  String get translatedPlaceName {
    switch (widget.displayName) {
      case 'المسجد الحرام':
        return 'masjid_haram'.tr();

      case 'غار حراء':
        return 'ghaar_hiraa'.tr();

      case 'جبل النور':
        return 'jabal_alnoor'.tr();

      case 'جبل ثور':
        return 'jabal_thawr'.tr();

      default:
        return widget.displayName;
    }
  }

  String get translatedDescription {
    if (isArabic) {
      return widget.displayDescription;
    }

    switch (widget.displayDescription) {
      case 'معلم مكة الأبرز':
        return 'masjid_haram_description'.tr();

      case 'رحلة في التاريخ':
        return 'ghaar_hiraa_description'.tr();

      case 'من معالم مكة':
        return 'jabal_alnoor_description'.tr();

      case 'مَعلم تاريخي':
        return 'jabal_thawr_description'.tr();

      default:
        return widget.displayDescription;
    }
  }

  String get translatedCategory {
    switch (widget.displayCategory) {
      case 'دينية':
        return 'category_religious'.tr();

      case 'تاريخية':
        return 'category_historical'.tr();

      case 'طبيعية':
        return 'category_natural'.tr();

      case 'الكل':
        return 'category_all'.tr();

      default:
        return widget.displayCategory;
    }
  }

  // =========================================================
  // المفضلة
  // =========================================================

  bool get isFavorite {
    return FavoritesService.isFavorite(widget.displayName);
  }

  void toggleFavorite() {
    setState(() {
      FavoritesService.toggleFavorite(widget.displayName);
    });

    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isFavorite ? 'favorite_added'.tr() : 'favorite_removed'.tr(),
          textDirection: textDirection,
          textAlign: isArabic ? TextAlign.right : TextAlign.left,
        ),
      ),
    );
  }

  // =========================================================
  // الواجهة
  // =========================================================

  @override
  Widget build(BuildContext context) {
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

          title: Text(
            'place_details'.tr(),
            textDirection: textDirection,
            style: const TextStyle(
              color: Color(0xFF287D5A),
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),

          leading: IconButton(
            onPressed: () {
              Navigator.pop(context);
            },

            icon: Icon(
              isArabic
                  ? Icons.arrow_back_ios_new_rounded
                  : Icons.arrow_forward_ios_rounded,
              color: const Color(0xFF287D5A),
            ),
          ),

          actions: [
            IconButton(
              onPressed: toggleFavorite,

              icon: Icon(
                isFavorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: const Color(0xFF287D5A),
                size: 27,
              ),
            ),
          ],
        ),

        // =====================================================
        // Body
        // =====================================================
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),

          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,

            children: [
              // =================================================
              // صورة المعلم
              // =================================================

              ClipRRect(
                borderRadius: BorderRadius.circular(24),

                child: Image.asset(
                  widget.displayImage,

                  width: double.infinity,
                  height: 230,

                  fit: BoxFit.cover,

                  errorBuilder: (context, error, stackTrace) {
                    return Container(
                      width: double.infinity,
                      height: 230,
                      color: const Color(0xFFF0F0F0),

                      child: const Icon(
                        Icons.image_not_supported_outlined,
                        color: Color(0xFF999999),
                        size: 50,
                      ),
                    );
                  },
                ),
              ),

              const SizedBox(height: 22),

              // =================================================
              // اسم المعلم
              // =================================================
              Text(
                translatedPlaceName,

                textDirection: textDirection,

                textAlign: isArabic ? TextAlign.right : TextAlign.left,

                style: const TextStyle(
                  color: Color(0xFF287D5A),
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 10),

              // =================================================
              // الوصف
              // =================================================
              Text(
                translatedDescription,

                textDirection: textDirection,

                textAlign: isArabic ? TextAlign.right : TextAlign.left,

                style: const TextStyle(
                  color: Color(0xFF666666),
                  fontSize: 15,
                  height: 1.7,
                ),
              ),

              const SizedBox(height: 25),

              // =================================================
              // المعلومات
              // =================================================
              Container(
                padding: const EdgeInsets.all(18),

                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                ),

                child: Column(
                  children: [
                    _buildInfoRow(
                      icon: Icons.location_on_outlined,
                      title: 'location'.tr(),
                      value: 'makkah_al_mukarramah'.tr(),
                    ),

                    const Divider(height: 25),

                    _buildInfoRow(
                      icon: Icons.info_outline_rounded,
                      title: 'category'.tr(),
                      value: translatedCategory,
                    ),

                    const Divider(height: 25),

                    _buildInfoRow(
                      icon: Icons.explore_outlined,
                      title: 'service'.tr(),
                      value: 'explore_landmark'.tr(),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // =================================================
              // عرض المعلم على الخريطة
              // =================================================
              SizedBox(
                height: 55,

                child: ElevatedButton.icon(
                  onPressed: () {
                    if (widget.place == null) {
                      ScaffoldMessenger.of(context).hideCurrentSnackBar();

                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'location_data_unavailable'.tr(),
                            textDirection: textDirection,
                            textAlign: isArabic
                                ? TextAlign.right
                                : TextAlign.left,
                          ),
                        ),
                      );

                      return;
                    }

                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            MapScreen(initialPlace: widget.place),
                      ),
                    );
                  },

                  icon: const Icon(Icons.map_outlined, color: Colors.white),

                  label: Text(
                    'view_on_map'.tr(),
                    textDirection: textDirection,

                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF287D5A),
                    foregroundColor: Colors.white,
                    elevation: 0,

                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 25),
            ],
          ),
        ),
      ),
    );
  }

  // =========================================================
  // صف المعلومات
  // =========================================================

  Widget _buildInfoRow({
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Row(
      textDirection: textDirection,

      children: [
        Container(
          width: 45,
          height: 45,

          decoration: BoxDecoration(
            color: const Color(0xFFF7F0DC),
            borderRadius: BorderRadius.circular(13),
          ),

          child: Icon(icon, color: const Color(0xFF287D5A)),
        ),

        const SizedBox(width: 12),

        Expanded(
          child: Column(
            crossAxisAlignment: isArabic
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,

            children: [
              Text(
                title,

                textDirection: textDirection,

                textAlign: isArabic ? TextAlign.right : TextAlign.left,

                style: const TextStyle(color: Color(0xFF999999), fontSize: 12),
              ),

              const SizedBox(height: 3),

              Text(
                value,

                textDirection: textDirection,

                textAlign: isArabic ? TextAlign.right : TextAlign.left,

                style: const TextStyle(
                  color: Color(0xFF333333),
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
