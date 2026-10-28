import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:makkah_tura1/models/place_model.dart';
import 'package:makkah_tura1/models/place_presentation.dart';
import 'package:makkah_tura1/screens/home/home_screen.dart';
import 'package:makkah_tura1/screens/map/map_screen.dart';
import 'package:makkah_tura1/screens/place/place_details_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TestAssetLoader extends AssetLoader {
  const TestAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async {
    return Map<String, dynamic>.from(
      jsonDecode(
        File('assets/translations/${locale.languageCode}.json')
            .readAsStringSync(),
      ) as Map,
    );
  }
}

Widget localizedApp(Widget child, Locale locale) {
  return EasyLocalization(
    key: UniqueKey(),
    supportedLocales: const [Locale('ar'), Locale('en')],
    path: 'assets/translations',
    assetLoader: const TestAssetLoader(),
    startLocale: locale,
    saveLocale: false,
    child: Builder(
      builder: (context) => MaterialApp(
        locale: context.locale,
        supportedLocales: context.supportedLocales,
        localizationsDelegates: context.localizationDelegates,
        home: child,
      ),
    ),
  );
}

MockClient placesClient(String placesPayload) {
  const transparentPixel =
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

  return MockClient((request) async {
    if (request.url.host == 'tile.openstreetmap.org') {
      return http.Response.bytes(
        base64Decode(transparentPixel),
        200,
        headers: const {'content-type': 'image/png'},
      );
    }
    return http.Response(
      placesPayload,
      200,
      headers: const {'content-type': 'application/json'},
    );
  });
}

Place place({
  required int id,
  required String name,
  required String nameEn,
  String category = 'فنادق',
}) {
  return Place.fromJson({
    'id': id,
    'name': name,
    'name_en': nameEn,
    'description': '',
    'description_en': '',
    'image': '',
    'category': category,
    'latitude': 21.4,
    'longitude': 39.8,
    'address': '',
    'address_en': '',
    'national_address': '',
    'national_address_en': '',
    'building_number': '',
    'district': '',
    'district_en': '',
    'city': 'مكة المكرمة',
    'city_en': 'Makkah',
    'postal_code': '',
    'additional_number': '',
    'historical_info': '',
    'historical_info_en': '',
    'rating': 0,
    'review_count': 0,
    'images': const [],
  });
}

void main() {
  final importedHotels = <Place>[
    place(
      id: 1,
      name: 'موفنبيك برج هاجر مكة',
      nameEn: 'Mövenpick Hotel & Residences Hajar Tower Makkah',
    ),
    place(id: 2, name: 'زمزم بولمان مكة', nameEn: 'Pullman ZamZam Makkah'),
    place(
      id: 3,
      name: 'فندق ساعة مكة فيرمونت',
      nameEn: 'Makkah Clock Royal Tower, A Fairmont Hotel',
    ),
    place(
      id: 4,
      name: 'سويس أوتيل المقام مكة',
      nameEn: 'Swissôtel Al Maqam Makkah',
    ),
    place(id: 5, name: 'رافلز مكة بالاس', nameEn: 'Raffles Makkah Palace'),
  ];

  final placesPayload = jsonEncode({
    'success': true,
    'places': importedHotels
        .map(
          (hotel) => {
            'id': hotel.id,
            'name': hotel.name,
            'name_en': hotel.nameEn,
            'description': '',
            'description_en': '',
            'image': '',
            'category': hotel.category,
            'latitude': hotel.latitude,
            'longitude': hotel.longitude,
            'address': '',
            'address_en': '',
            'national_address': '',
            'national_address_en': '',
            'building_number': '',
            'district': '',
            'district_en': '',
            'city': 'مكة المكرمة',
            'city_en': 'Makkah',
            'postal_code': '',
            'additional_number': '',
            'historical_info': '',
            'historical_info_en': '',
            'rating': 0,
            'review_count': 0,
            'images': const [],
          },
        )
        .toList(),
  });

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  test(
    'featured cards never resolve imported hotels by reused numeric ids',
    () {
      for (final aliases in featuredPlaceAliases.values) {
        expect(findFeaturedPlace(importedHotels, aliases), isNull);
      }
    },
  );

  test(
    'featured card resolves the intended identity regardless of database id',
    () {
      final intended = place(
        id: 99,
        name: 'الْمَسْجِدُ الْحَرَامُ',
        nameEn: 'Masjid al-Haram',
        category: 'دينية',
      );

      expect(
        findFeaturedPlace([
          ...importedHotels,
          intended,
        ], featuredPlaceAliases['masjid_haram']!),
        same(intended),
      );
    },
  );

  test('hotel category has Arabic and English presentation labels', () {
    expect(placeCategoryTranslationKey('فنادق'), 'category_hotels');

    final ar = jsonDecode(
      File('assets/translations/ar.json').readAsStringSync(),
    );
    final en = jsonDecode(
      File('assets/translations/en.json').readAsStringSync(),
    );
    expect(ar['category_hotels'], 'فنادق');
    expect(en['category_hotels'], 'Hotels');
  });

  test('all supported category keys remain centralized', () {
    expect(placeCategoryTranslationKey('تراثية'), 'category_heritage');
    expect(placeCategoryTranslationKey('معمارية'), 'category_architectural');
    expect(placeCategoryTranslationKey('غير معروف'), isNull);
  });

  test('place model selects the English name for the map in English', () {
    final hotel = importedHotels.first;
    expect(hotel.localizedName(true), 'موفنبيك برج هاجر مكة');
    expect(
      hotel.localizedName(false),
      'Mövenpick Hotel & Residences Hajar Tower Makkah',
    );
  });

  testWidgets('home landmark card does not open a hotel with the same id', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        localizedApp(const HomeScreen(), const Locale('ar')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('المسجد الحرام'));
      await tester.pumpAndSettle();

      expect(find.byType(PlaceDetailsScreen), findsNothing);
      expect(find.text('لا توجد نتائج'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }, () => placesClient(placesPayload));
  });

  testWidgets('map renders the selected hotel name and category in English', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        localizedApp(
          MapScreen(initialPlace: importedHotels.first),
          const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Mövenpick Hotel & Residences Hajar Tower Makkah'),
        findsOneWidget,
      );
      expect(find.text('Hotels'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }, () => placesClient(placesPayload));
  });
}
