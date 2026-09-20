import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../place/place_details_screen.dart';
import '../../services/favorites_service.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  final List<Map<String, dynamic>> places = const [
    {
      'name': 'غار حراء',
      'description': 'غار حراء من المعالم التاريخية المرتبطة بالسيرة النبوية، ويقع في جبل النور بمدينة مكة المكرمة.',
      'image': 'assets/images/places/ghaar_hiraa.png',
      'category': 'تاريخية',
    },
    {
      'name': 'المسجد الحرام',
      'description': 'المسجد الحرام هو أعظم المساجد وأقدس الأماكن في الإسلام، ويقع في قلب مكة المكرمة.',
      'image': 'assets/images/places/masjid_haram.png',
      'category': 'دينية',
    },
    {
      'name': 'جبل النور',
      'description':
          'جبل النور من المعالم المعروفة في مكة المكرمة، ويقع فيه غار حراء.',
      'image': 'assets/images/places/jabal_alnoor.png',
      'category': 'تاريخية',
    },
    {
      'name': 'جبل ثور',
      'description':
          'جبل ثور من المعالم التاريخية في مكة المكرمة، ويضم غار ثور.',
      'image': 'assets/images/places/jabal_thawr.png',
      'category': 'تاريخية',
    },
  ];

  bool get isArabic => context.locale.languageCode == 'ar';

  ui.TextDirection get textDirection =>
      isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr;

  String placeName(String name) {
    switch (name) {
      case 'غار حراء':
        return 'ghaar_hiraa'.tr();

      case 'المسجد الحرام':
        return 'masjid_haram'.tr();

      case 'جبل النور':
        return 'jabal_alnoor'.tr();

      case 'جبل ثور':
        return 'jabal_thawr'.tr();

      default:
        return name;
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

      default:
        return category;
    }
  }

  List<Map<String, dynamic>> get favoritePlaces {
    final favoriteNames = FavoritesService.favoritePlaces;

    return places
        .where((place) => favoriteNames.contains(place['name']))
        .toList();
  }

  Future<void> openPlaceDetails(Map<String, dynamic> place) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PlaceDetailsScreen(
          placeName: place['name'],
          description: place['description'],
          image: place['image'],
          category: place['category'],
        ),
      ),
    );

    if (mounted) {
      setState(() {});
    }
  }

  void removeFavorite(String placeNameValue) {
    setState(() {
      FavoritesService.removeFavorite(placeNameValue);
    });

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
  }

  @override
  Widget build(BuildContext context) {
    final favorites = favoritePlaces;

    return Directionality(
      textDirection: textDirection,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8F7F2),

        appBar: AppBar(
          backgroundColor: const Color(0xFFF8F7F2),
          elevation: 0,
          centerTitle: true,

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

          title: Text(
            'favorites'.tr(),
            textDirection: textDirection,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF287D5A),
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),

        body: SafeArea(
          child: favorites.isEmpty
              ? _buildEmptyState()
              : ListView.builder(
                  padding: const EdgeInsets.all(20),
                  itemCount: favorites.length,
                  itemBuilder: (context, index) {
                    final place = favorites[index];

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _buildFavoriteCard(place),
                    );
                  },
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
                color: const Color(0xFFF7F0DC),
                borderRadius: BorderRadius.circular(28),
              ),
              child: const Icon(
                Icons.favorite_border_rounded,
                color: Color(0xFF287D5A),
                size: 48,
              ),
            ),

            const SizedBox(height: 20),

            Text(
              'favorites_empty'.tr(),
              textDirection: textDirection,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF333333),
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
                color: Color(0xFF888888),
                fontSize: 14,
                height: 1.6,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFavoriteCard(Map<String, dynamic> place) {
    return InkWell(
      onTap: () {
        openPlaceDetails(place);
      },
      borderRadius: BorderRadius.circular(20),

      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
        ),

        child: Row(
          textDirection: textDirection,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),

              child: Image.asset(
                place['image'],
                width: 85,
                height: 85,
                fit: BoxFit.cover,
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
                    placeName(place['name']),
                    textDirection: textDirection,
                    textAlign: isArabic ? TextAlign.right : TextAlign.left,
                    style: const TextStyle(
                      color: Color(0xFF333333),
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 7),

                  Align(
                    alignment: isArabic
                        ? Alignment.centerRight
                        : Alignment.centerLeft,

                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),

                      decoration: BoxDecoration(
                        color: const Color(0xFFF7F0DC),
                        borderRadius: BorderRadius.circular(9),
                      ),

                      child: Text(
                        categoryName(place['category']),
                        textDirection: textDirection,
                        textAlign: isArabic ? TextAlign.right : TextAlign.left,
                        style: const TextStyle(
                          color: Color(0xFF287D5A),
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(width: 8),

            IconButton(
              onPressed: () {
                removeFavorite(place['name']);
              },

              icon: const Icon(
                Icons.favorite_rounded,
                color: Color(0xFF287D5A),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
