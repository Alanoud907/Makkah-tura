import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:makkah_tura1/services/landmark_recognition_service.dart';
import 'package:makkah_tura1/services/location_service.dart';

class FakeLocationPlatform implements LocationPlatformAdapter {
  bool serviceEnabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission requestedPermission = LocationPermission.whileInUse;
  LocationAccuracyStatus precision = LocationAccuracyStatus.precise;
  int permissionRequests = 0;
  int positionRequests = 0;
  int settingsRequests = 0;
  Position position = testPosition();

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationAccuracyStatus> getLocationAccuracy() async => precision;

  @override
  Future<Position> getCurrentPosition(LocationSettings settings) async {
    positionRequests++;
    return position;
  }

  @override
  Future<bool> isLocationServiceEnabled() async => serviceEnabled;

  @override
  Future<bool> openAppSettings() async {
    settingsRequests++;
    return true;
  }

  @override
  Future<LocationPermission> requestPermission() async {
    permissionRequests++;
    permission = requestedPermission;
    return permission;
  }
}

Position testPosition({
  double accuracy = 8.5,
  bool hasAccuracy = true,
  DateTime? timestamp,
}) => Position(
  latitude: 21.422487,
  longitude: 39.826206,
  timestamp: timestamp ?? DateTime.utc(2026, 10, 22, 1, 2, 3),
  accuracy: accuracy,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
  hasAccuracy: hasAccuracy,
);

AppLocationService testService(FakeLocationPlatform platform) =>
    AppLocationService(
      platform: platform,
      clock: () => DateTime.utc(2026, 10, 22, 1, 2, 10),
    );

void main() {
  test(
    'granted while-in-use permission is reused without requesting again',
    () async {
      final platform = FakeLocationPlatform();
      final service = testService(platform);

      expect((await service.current()).hasLocation, isTrue);
      expect((await service.current()).hasLocation, isTrue);
      expect(platform.permissionRequests, 0);
      expect(platform.positionRequests, 2);
    },
  );

  test('a denied permission prompt is not repeated automatically', () async {
    final platform = FakeLocationPlatform()
      ..permission = LocationPermission.denied
      ..requestedPermission = LocationPermission.denied;
    final service = testService(platform);

    expect(
      (await service.current()).status,
      AppLocationStatus.permissionDenied,
    );
    expect(
      (await service.current()).status,
      AppLocationStatus.permissionDenied,
    );
    expect(platform.permissionRequests, 1);
    expect(platform.positionRequests, 0);
  });

  test(
    'an explicit retry may request a previously denied permission',
    () async {
      final platform = FakeLocationPlatform()
        ..permission = LocationPermission.denied
        ..requestedPermission = LocationPermission.denied;
      final service = testService(platform);

      await service.current();
      platform.requestedPermission = LocationPermission.whileInUse;
      final result = await service.current(retryDeniedPermission: true);

      expect(result.hasLocation, isTrue);
      expect(platform.permissionRequests, 2);
    },
  );

  test('reduced precision and reported accuracy stay explicit', () async {
    final platform = FakeLocationPlatform()
      ..precision = LocationAccuracyStatus.reduced
      ..position = testPosition(accuracy: 850);
    final result = await testService(platform).current();

    expect(result.reading!.precision, AppLocationPrecision.reduced);
    expect(result.reading!.accuracyMeters, 850);
    expect(result.reading!.quality, AppLocationQuality.approximate);
  });

  test(
    'missing reported accuracy is unknown rather than zero metres',
    () async {
      final platform = FakeLocationPlatform()
        ..precision = LocationAccuracyStatus.unknown
        ..position = testPosition(accuracy: 0, hasAccuracy: false);
      final result = await testService(platform).current();

      expect(result.reading!.accuracyMeters, isNull);
      expect(result.reading!.quality, AppLocationQuality.unknown);
    },
  );

  test('an old position is rejected instead of described as current', () async {
    final platform = FakeLocationPlatform()
      ..position = testPosition(timestamp: DateTime.utc(2026, 10, 22, 1));
    final result = await testService(platform).current();

    expect(result.status, AppLocationStatus.stale);
    expect(result.reading, isNull);
  });

  test('camera request fields include measurement accuracy and UTC time', () {
    final fields = LandmarkRecognitionService.buildLocationFields(
      latitude: 21.422487,
      longitude: 39.826206,
      locationSource: 'capture_gps',
      locationAccuracyMeters: 8.5,
      locationTimestamp: DateTime.parse('2026-10-22T01:02:03+03:00'),
      locationPrecision: AppLocationPrecision.precise,
      captureMode: 'camera',
    );

    expect(fields['metadata_version'], '2');
    expect(fields['capture_mode'], 'camera');
    expect(fields['location_accuracy_m'], '8.5');
    expect(fields['location_timestamp'], '2026-10-21T22:02:03.000Z');
    expect(fields['location_precision'], 'precise');
  });

  test('gallery request does not inherit current phone coordinates', () {
    final fields = LandmarkRecognitionService.buildLocationFields(
      captureMode: 'gallery',
    );

    expect(fields, {'metadata_version': '2', 'capture_mode': 'gallery'});
    expect(fields, isNot(contains('photo_latitude')));
    expect(fields, isNot(contains('location_timestamp')));
  });

  test(
    'legacy coordinates remain compatible when v2 capture mode is absent',
    () {
      final fields = LandmarkRecognitionService.buildLocationFields(
        latitude: 21.422487,
        longitude: 39.826206,
        locationSource: 'photo_location',
      );

      expect(fields['photo_latitude'], '21.422487');
      expect(fields['photo_longitude'], '39.826206');
      expect(fields['location_source'], 'photo_location');
      expect(fields, isNot(contains('metadata_version')));
    },
  );
}
