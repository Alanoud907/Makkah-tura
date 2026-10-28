import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:makkah_tura1/models/place_model.dart';
import 'package:makkah_tura1/screens/home/home_screen.dart';
import 'package:makkah_tura1/screens/map/map_screen.dart';
import 'package:makkah_tura1/screens/place/place_details_screen.dart';
import 'package:makkah_tura1/screens/place/places_screen.dart';
import 'package:makkah_tura1/services/auth_service.dart';
import 'package:makkah_tura1/services/places_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class P1AssetLoader extends AssetLoader {
  const P1AssetLoader();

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

Widget p1LocalizedApp(Widget child, Locale locale) {
  return EasyLocalization(
    key: UniqueKey(),
    supportedLocales: const [Locale('ar'), Locale('en')],
    path: 'assets/translations',
    assetLoader: const P1AssetLoader(),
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

Map<String, dynamic> placeJson({
  int id = 42,
  String name = 'فندق اختبار مكة',
  String nameEn = 'Makkah Test Hotel',
  String category = 'فنادق',
}) {
  return {
    'id': id,
    'name': name,
    'name_en': nameEn,
    'description': 'وصف عربي تجريبي',
    'description_en': 'Test English description',
    'image': '',
    'category': category,
    'latitude': 21.4225,
    'longitude': 39.8262,
    'address': 'مكة المكرمة',
    'address_en': 'Makkah',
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
  };
}

MockClient p1PlacesClient(List<Map<String, dynamic>> places) {
  const transparentPixel =
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

  http.Response jsonResponse(Map<String, dynamic> body) => http.Response(
    jsonEncode(body),
    200,
    headers: const {'content-type': 'application/json'},
  );

  return MockClient((request) async {
    if (request.url.host == 'tile.openstreetmap.org') {
      return http.Response.bytes(
        base64Decode(transparentPixel),
        200,
        headers: const {'content-type': 'image/png'},
      );
    }

    final path = request.url.path;
    if (request.method == 'GET' && path == '/places') {
      return jsonResponse({'success': true, 'places': places});
    }
    if (request.method == 'GET' && path.endsWith('/reviews')) {
      return jsonResponse({
        'success': true,
        'rating': 0.0,
        'review_count': 0,
        'reviews': const [],
        'user_review': null,
      });
    }
    if (request.method == 'GET' && path.endsWith('/people')) {
      return jsonResponse({'success': true, 'people': const []});
    }
    if (request.method == 'GET' && path.endsWith('/research')) {
      return jsonResponse({'success': true, 'research': null});
    }
    return http.Response(
      jsonEncode({'success': false, 'error': 'Unexpected mock request'}),
      404,
      headers: const {'content-type': 'application/json'},
    );
  });
}

void configurePhoneSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> disposeTestApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  setUp(() {
    UserSession.clear();
    FavoritesService.clearCache();
  });

  tearDown(() {
    UserSession.clear();
    FavoritesService.clearCache();
  });

  testWidgets(
    'Arabic places list opens details with empty image and reviews safely',
    (tester) async {
      configurePhoneSurface(tester);
      final places = [placeJson()];

      await http.runWithClient(() async {
        await tester.pumpWidget(
          p1LocalizedApp(const PlacesScreen(), const Locale('ar')),
        );
        await tester.pumpAndSettle();

        expect(find.text('فندق اختبار مكة'), findsOneWidget);
        expect(find.text('فنادق'), findsWidgets);
        expect(find.byIcon(Icons.location_city_rounded), findsOneWidget);

        await tester.tap(find.text('فندق اختبار مكة'));
        await tester.pumpAndSettle();

        expect(find.byType(PlaceDetailsScreen), findsOneWidget);
        expect(find.text('وصف عربي تجريبي'), findsOneWidget);
        expect(find.text('0.0 / 5 (0)'), findsOneWidget);
        expect(
          find.text('لا توجد تقييمات بعد. كن أول من يقيّم هذا المكان.'),
          findsOneWidget,
        );
        expect(
          find.text(
            'لا توجد شخصيات مرتبطة بهذا المعلم في قاعدة البيانات حاليًا.',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await disposeTestApp(tester);
      }, () => p1PlacesClient(places));
    },
  );

  testWidgets('English places list uses English content and category', (
    tester,
  ) async {
    configurePhoneSurface(tester);
    final places = [placeJson()];

    await http.runWithClient(() async {
      await tester.pumpWidget(
        p1LocalizedApp(const PlacesScreen(), const Locale('en')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Makkah Test Hotel'), findsOneWidget);
      expect(find.text('Test English description'), findsOneWidget);
      expect(find.text('Hotels'), findsWidgets);
      expect(find.text('فندق اختبار مكة'), findsNothing);
      expect(tester.takeException(), isNull);
      await disposeTestApp(tester);
    }, () => p1PlacesClient(places));
  });

  testWidgets('map displays an empty-image place without crashing', (
    tester,
  ) async {
    configurePhoneSurface(tester);
    final rawPlace = placeJson();
    final place = Place.fromJson(rawPlace);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        p1LocalizedApp(MapScreen(initialPlace: place), const Locale('en')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Makkah Test Hotel'), findsOneWidget);
      expect(find.text('Hotels'), findsOneWidget);
      expect(find.byIcon(Icons.image_not_supported_outlined), findsOneWidget);
      expect(tester.takeException(), isNull);
      await disposeTestApp(tester);
    }, () => p1PlacesClient([rawPlace]));
  });

  testWidgets('home landmark card opens the matching record by identity', (
    tester,
  ) async {
    configurePhoneSurface(tester);
    final landmark = placeJson(
      id: 99,
      name: 'المسجد الحرام',
      nameEn: 'Masjid al-Haram',
      category: 'دينية',
    );

    await http.runWithClient(() async {
      await tester.pumpWidget(
        p1LocalizedApp(const HomeScreen(), const Locale('ar')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('المسجد الحرام').first);
      await tester.pumpAndSettle();

      expect(find.byType(PlaceDetailsScreen), findsOneWidget);
      expect(find.text('المسجد الحرام'), findsWidgets);
      expect(find.text('فندق اختبار مكة'), findsNothing);
      expect(tester.takeException(), isNull);
      await disposeTestApp(tester);
    }, () => p1PlacesClient([landmark]));
  });
}
