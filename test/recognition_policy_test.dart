import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makkah_tura1/screens/camera/camera_screen.dart';
import 'package:makkah_tura1/services/landmark_recognition_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> unsafeResult(String status) => {
  'status': status,
  'identity_verified': true,
  'landmark': 'UNVERIFIED_NAME',
  'landmark_en': 'UNVERIFIED_NAME',
  'description_ar': 'UNVERIFIED_NAME invented services',
  'description_en': 'UNVERIFIED_NAME invented services',
  'message_ar': 'UNVERIFIED_NAME',
  'message_en': 'UNVERIFIED_NAME',
  'place': {'id': 7, 'name': 'UNVERIFIED_NAME'},
  'source': 'database',
  'photo_location': {'latitude': 21.422487, 'longitude': 39.826206},
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  for (final status in ['recognized', 'makkah_scene']) {
    test('legacy $status is decoded only as an unverified general scene', () {
      final result = LandmarkRecognitionResult.fromJson(unsafeResult(status));
      expect(result.accepted, isTrue);
      expect(result.status, 'makkah_scene');
      expect(result.source, 'unverified');
      expect(result.place, isNull);
      expect(result.placeId, isNull);
      expect(result.landmark, 'مكان غير محدد');
      expect(result.landmarkEn, 'Unidentified place');
      expect(result.descriptionAr, contains('غير مؤكد'));
      expect(result.descriptionEn, contains('Unverified'));
      for (final text in [
        result.landmark, result.landmarkEn, result.descriptionAr,
        result.descriptionEn, result.messageAr, result.messageEn,
      ]) {
        expect(text, isNot(contains('UNVERIFIED_NAME')));
      }
      expect(result.latitude, 21.422487);
      expect(result.longitude, 39.826206);
    });
  }

  test('non-display response statuses remain rejected', () {
    for (final status in [
      'needs_location', 'not_a_place', 'outside_makkah', 'unknown',
    ]) {
      final result = LandmarkRecognitionResult.fromJson(unsafeResult(status));
      expect(result.accepted, isFalse);
      expect(result.status, status);
      expect(result.place, isNull);
      expect(result.landmark, isEmpty);
    }
  });

  test('unknown payload and malformed photo location fail safely', () {
    final result = LandmarkRecognitionResult.fromJson({'photo_location': 'bad'});
    expect(result.accepted, isFalse);
    expect(result.status, 'needs_location');
    expect(result.latitude, isNull);
    expect(result.longitude, isNull);
  });

  testWidgets('result screen shows uncertainty without a guessed name or details link', (
    tester,
  ) async {
    final result = LandmarkRecognitionResult.fromJson(unsafeResult('recognized'));
    final image = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aZ1kAAAAASUVORK5CYII=',
    );
    await tester.pumpWidget(EasyLocalization(
      supportedLocales: const [Locale('ar'), Locale('en')],
      path: 'assets/translations',
      startLocale: const Locale('ar'),
      saveLocale: false,
      child: Builder(builder: (context) => MaterialApp(
        locale: context.locale,
        supportedLocales: context.supportedLocales,
        localizationsDelegates: context.localizationDelegates,
        home: LandmarkResultScreen(result: result, image: image),
      )),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('مكان غير محدد'), findsOneWidget);
    expect(find.textContaining('وصف عام غير مؤكد'), findsWidgets);
    expect(find.textContaining('UNVERIFIED_NAME'), findsNothing);
    expect(find.text('تفاصيل المعلم'), findsNothing);
    expect(find.text('موقع الصورة على الخريطة'), findsOneWidget);
  });
}
