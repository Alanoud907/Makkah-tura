import 'package:geolocator/geolocator.dart';

enum AppLocationStatus {
  available,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  permissionUndetermined,
  stale,
  unavailable,
}

enum AppLocationPrecision { precise, reduced, unknown }

enum AppLocationQuality { precise, approximate, lowAccuracy, unknown }

class AppLocationReading {
  static const double lowAccuracyThresholdMeters = 50;

  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final DateTime measuredAt;
  final AppLocationPrecision precision;
  final bool isMocked;

  const AppLocationReading({
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    required this.measuredAt,
    required this.precision,
    required this.isMocked,
  });

  AppLocationQuality get quality {
    if (precision == AppLocationPrecision.reduced) {
      return AppLocationQuality.approximate;
    }
    final accuracy = accuracyMeters;
    if (accuracy == null) return AppLocationQuality.unknown;
    if (accuracy > lowAccuracyThresholdMeters) {
      return AppLocationQuality.lowAccuracy;
    }
    return precision == AppLocationPrecision.precise
        ? AppLocationQuality.precise
        : AppLocationQuality.unknown;
  }
}

class AppLocationResult {
  final AppLocationStatus status;
  final AppLocationReading? reading;

  const AppLocationResult(this.status, {this.reading});

  bool get hasLocation =>
      status == AppLocationStatus.available && reading != null;
}

abstract interface class LocationPlatformAdapter {
  Future<bool> isLocationServiceEnabled();

  Future<LocationPermission> checkPermission();

  Future<LocationPermission> requestPermission();

  Future<LocationAccuracyStatus> getLocationAccuracy();

  Future<Position> getCurrentPosition(LocationSettings settings);

  Future<bool> openAppSettings();
}

class GeolocatorLocationPlatform implements LocationPlatformAdapter {
  const GeolocatorLocationPlatform();

  @override
  Future<LocationPermission> checkPermission() => Geolocator.checkPermission();

  @override
  Future<LocationAccuracyStatus> getLocationAccuracy() =>
      Geolocator.getLocationAccuracy();

  @override
  Future<Position> getCurrentPosition(LocationSettings settings) =>
      Geolocator.getCurrentPosition(locationSettings: settings);

  @override
  Future<bool> isLocationServiceEnabled() =>
      Geolocator.isLocationServiceEnabled();

  @override
  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  @override
  Future<LocationPermission> requestPermission() =>
      Geolocator.requestPermission();
}

class AppLocationService {
  static final AppLocationService shared = AppLocationService();

  final LocationPlatformAdapter _platform;
  final DateTime Function() _clock;
  bool _permissionRequestedThisRun = false;

  AppLocationService({
    LocationPlatformAdapter? platform,
    DateTime Function()? clock,
  }) : _platform = platform ?? const GeolocatorLocationPlatform(),
       _clock = clock ?? DateTime.now;

  Future<bool> openAppSettings() => _platform.openAppSettings();

  Future<AppLocationResult> current({
    bool allowPermissionRequest = true,
    bool retryDeniedPermission = false,
    Duration timeout = const Duration(seconds: 12),
    Duration maximumAge = const Duration(seconds: 30),
  }) async {
    try {
      if (!await _platform.isLocationServiceEnabled()) {
        return const AppLocationResult(AppLocationStatus.serviceDisabled);
      }

      var permission = await _platform.checkPermission();
      if (permission == LocationPermission.denied) {
        if (!allowPermissionRequest ||
            (_permissionRequestedThisRun && !retryDeniedPermission)) {
          return const AppLocationResult(AppLocationStatus.permissionDenied);
        }
        _permissionRequestedThisRun = true;
        permission = await _platform.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        return const AppLocationResult(AppLocationStatus.permissionDenied);
      }
      if (permission == LocationPermission.deniedForever) {
        return const AppLocationResult(
          AppLocationStatus.permissionDeniedForever,
        );
      }
      if (permission == LocationPermission.unableToDetermine) {
        return const AppLocationResult(
          AppLocationStatus.permissionUndetermined,
        );
      }

      var precision = AppLocationPrecision.unknown;
      try {
        precision = switch (await _platform.getLocationAccuracy()) {
          LocationAccuracyStatus.precise => AppLocationPrecision.precise,
          LocationAccuracyStatus.reduced => AppLocationPrecision.reduced,
          LocationAccuracyStatus.unknown => AppLocationPrecision.unknown,
        };
      } catch (_) {
        // The platform may not expose precise/reduced status. Keep it unknown.
      }

      final position = await _platform.getCurrentPosition(
        LocationSettings(accuracy: LocationAccuracy.high, timeLimit: timeout),
      );
      if (!position.latitude.isFinite ||
          !position.longitude.isFinite ||
          position.latitude < -90 ||
          position.latitude > 90 ||
          position.longitude < -180 ||
          position.longitude > 180) {
        return const AppLocationResult(AppLocationStatus.unavailable);
      }
      final measuredAt = position.timestamp.toUtc();
      final age = _clock().toUtc().difference(measuredAt);
      if (age > maximumAge || age < const Duration(minutes: -5)) {
        return const AppLocationResult(AppLocationStatus.stale);
      }
      final reportedAccuracy =
          position.hasAccuracy &&
              position.accuracy.isFinite &&
              position.accuracy > 0
          ? position.accuracy
          : null;
      return AppLocationResult(
        AppLocationStatus.available,
        reading: AppLocationReading(
          latitude: position.latitude,
          longitude: position.longitude,
          accuracyMeters: reportedAccuracy,
          measuredAt: measuredAt,
          precision: precision,
          isMocked: position.isMocked,
        ),
      );
    } catch (_) {
      return const AppLocationResult(AppLocationStatus.unavailable);
    }
  }
}
