// ============================================================================
// الملف: favorites_screen.dart
// الوظيفة: عرض المعالم المحفوظة في مفضلة المستخدم.
// الأقسام/المسؤوليات الرئيسية:
// - تحميل المفضلة من قاعدة البيانات حسب المستخدم المسجل
// - عرض اسم المعلم ووصف مختصر وصورته
// - إزالة المعلم من المفضلة
// - فتح تفاصيل المعلم وإعادة مزامنة الحالة عند الرجوع
// ============================================================================
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../models/place_model.dart';
import '../../services/auth_service.dart';
import '../../services/places_service.dart';
import '../place/place_details_screen.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  bool get isArabic => context.locale.languageCode == 'ar';

  ui.TextDirection get textDirection =>
      isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr;

  List<Place> places = [];
  bool isLoading = true;
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    loadPlaces();
  }

  Future<void> loadPlaces() async {
    final userId = UserSession.userId;

    if (mounted) {
      setState(() {
        isLoading = true;
        errorMessage = null;
      });
    }

    if (userId == null) {
      if (!mounted) return;
      setState(() {
        isLoading = false;
        errorMessage = 'login_required_for_favorite'.tr();
      });
      return;
    }

    try {
      final loadedPlaces = await PlacesService.getPlaces();
      await FavoritesService.loadForUser(userId);

      if (!mounted) return;

      setState(() {
        places = loadedPlaces;
        isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
        errorMessage = 'places_load_error'.tr();
      });
    }
  }

  String categoryName(String category) {
    switch (category) {
      case 'دينية':
        return 'category_religious'.tr();
      case 'تاريخية':
        return 'category_historical'.tr();
      case 'طبيعية':
        return 'category_natural'.tr();
      case 'تراثية':
        return 'category_heritage'.tr();
      default:
        return category;
    }
  }

  List<Place> get favoritePlaces {
    final favoriteIds = FavoritesService.favoritePlaceIds.toSet();
    return places.where((place) => favoriteIds.contains(place.id)).toList();
  }

  Future<void> openPlaceDetails(Place place) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => PlaceDetailsScreen(place: place)),
    );

    if (mounted) {
      await loadPlaces();
    }
  }

  Future<void> removeFavorite(Place place) async {
    final userId = UserSession.userId;
    if (userId == null) return;

    try {
      await FavoritesService.removeFavorite(userId: userId, placeId: place.id);

      if (!mounted) return;
      setState(() {});

      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Directionality(
            textDirection: textDirection,
            child: Text(
              'favorite_removed'.tr(),
              textDirection: textDirection,
              textAlign: isArabic ? TextAlign.right : TextAlign.left,
            ),
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('favorite_update_error'.tr())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final favorites = favoritePlaces;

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
            'favorites'.tr(),
            textDirection: textDirection,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.green,
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        body: SafeArea(
          child: isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: AppColors.green),
                )
              : errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          errorMessage!,
                          textDirection: textDirection,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            height: 1.6,
                          ),
                        ),
                        const SizedBox(height: 14),
                        OutlinedButton.icon(
                          onPressed: loadPlaces,
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text('retry'.tr()),
                        ),
                      ],
                    ),
                  ),
                )
              : favorites.isEmpty
              ? _buildEmptyState()
              : RefreshIndicator(
                  color: AppColors.green,
                  onRefresh: loadPlaces,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.goldSoft,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          textDirection: textDirection,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.bookmark_added_outlined,
                              color: AppColors.green,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'favorites_saved_note'.tr(),
                                textDirection: textDirection,
                                textAlign: isArabic
                                    ? TextAlign.right
                                    : TextAlign.left,
                                style: const TextStyle(
                                  color: AppColors.textSecondary,
                                  height: 1.55,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      ...favorites.map(
                        (place) => Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _buildFavoriteCard(place),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                color: AppColors.goldSoft,
                borderRadius: BorderRadius.circular(28),
              ),
              child: const Icon(
                Icons.favorite_border_rounded,
                color: AppColors.green,
                size: 48,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'favorites_empty'.tr(),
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
              'favorites_empty_description'.tr(),
              textDirection: textDirection,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
                height: 1.6,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFavoriteCard(Place place) {
    return InkWell(
      onTap: () => openPlaceDetails(place),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          textDirection: textDirection,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: place.image.trim().isEmpty
                  ? Container(
                      width: 85,
                      height: 85,
                      color: AppColors.goldSoft,
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.location_city_outlined,
                        color: AppColors.green,
                      ),
                    )
                  : Image.asset(
                      place.image,
                      width: 85,
                      height: 85,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        width: 85,
                        height: 85,
                        color: AppColors.goldSoft,
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.image_not_supported_outlined,
                          color: AppColors.green,
                        ),
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: isArabic
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  Text(
                    place.localizedName(isArabic),
                    textDirection: textDirection,
                    textAlign: isArabic ? TextAlign.right : TextAlign.left,
                    style: const TextStyle(
                      color: AppColors.text,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: isArabic
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.goldSoft,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        categoryName(place.category),
                        textDirection: textDirection,
                        style: const TextStyle(
                          color: AppColors.green,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    place.localizedDescription(isArabic),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textDirection: textDirection,
                    textAlign: isArabic ? TextAlign.right : TextAlign.left,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => removeFavorite(place),
              tooltip: 'favorite_removed'.tr(),
              icon: const Icon(Icons.favorite_rounded, color: AppColors.green),
            ),
          ],
        ),
      ),
    );
  }
}
