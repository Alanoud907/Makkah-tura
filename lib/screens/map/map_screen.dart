// ============================================================================
// الملف: map_screen.dart
// الوظيفة: عرض خريطة OpenStreetMap ومواقع المعالم وموقع المستخدم.
// الأقسام/المسؤوليات الرئيسية:
// - صلاحيات الموقع
// - Markers
// - المسافة/التمركز
// - فتح تفاصيل المعلم
// ============================================================================
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/app_theme.dart';

import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../models/place_model.dart';
import '../../services/places_service.dart';
import '../place/place_details_screen.dart';

class MapScreen extends StatefulWidget {
  final Place? initialPlace;
  final VoidCallback? onBack;

  const MapScreen({super.key, this.initialPlace, this.onBack});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapController _mapController = MapController();

  String? selectedPlaceName;

  LatLng? currentLocation;

  bool isLoadingLocation = false;

  bool isLoadingPlaces = true;

  final LatLng makkahCenter = const LatLng(21.422487, 39.826206);

  // المعالم القادمة من قاعدة البيانات
  List<Place> places = [];

  bool get isArabic => context.locale.languageCode == 'ar';

  ui.TextDirection get textDirection =>
      isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr;

  // ترجمة أسماء المعالم القادمة من قاعدة البيانات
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

  // ترجمة تصنيف المعلم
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

  @override
  void initState() {
    super.initState();
    loadPlaces();
  }

  // تحميل المعالم من MySQL عن طريق Flask API
  Future<void> loadPlaces() async {
    try {
      final loadedPlaces = await PlacesService.getPlaces();

      if (!mounted) return;

      setState(() {
        places = loadedPlaces;
        isLoadingPlaces = false;
      });

      // إذا تم فتح الخريطة من زر "عرض على الخريطة"
      // نحدد المعلم المطلوب وننتقل إلى موقعه.
      if (widget.initialPlace != null) {
        final targetPlace = loadedPlaces.firstWhere(
          (place) => place.id == widget.initialPlace!.id,
          orElse: () => widget.initialPlace!,
        );

        final targetLocation = LatLng(
          targetPlace.latitude,
          targetPlace.longitude,
        );

        setState(() {
          selectedPlaceName = targetPlace.name;
        });

        _mapController.move(targetLocation, 15);
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoadingPlaces = false;
      });

      _showMessage('places_load_error'.tr());
    }
  }

  // المعلم المحدد
  Place? get selectedPlace {
    if (selectedPlaceName == null) {
      return null;
    }

    for (final place in places) {
      if (place.name == selectedPlaceName) {
        return place;
      }
    }

    return null;
  }

  // حساب المسافة بين موقع المستخدم والمعلم
  double calculateDistance(LatLng placeLocation) {
    if (currentLocation == null) {
      return 0;
    }

    const Distance distance = Distance();

    return distance.as(LengthUnit.Kilometer, currentLocation!, placeLocation);
  }

  // الحصول على الموقع الحالي
  Future<void> getCurrentLocation() async {
    if (isLoadingLocation) {
      return;
    }

    setState(() {
      isLoadingLocation = true;
    });

    try {
      // التأكد من تشغيل خدمة الموقع
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();

      if (!serviceEnabled) {
        if (!mounted) return;

        _showMessage('location_service_disabled'.tr());

        return;
      }

      // معرفة حالة الصلاحية الحالية
      LocationPermission permission = await Geolocator.checkPermission();

      // طلب الصلاحية إذا لم تكن موجودة
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();

        if (permission == LocationPermission.denied) {
          if (!mounted) return;

          _showMessage('location_permission_denied'.tr());

          return;
        }
      }

      // إذا تم رفض الصلاحية نهائيًا
      if (permission == LocationPermission.deniedForever) {
        if (!mounted) return;

        _showMessage('location_permission_denied_forever'.tr());

        await Geolocator.openAppSettings();

        return;
      }

      // الحصول على الموقع الحالي
      final Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      final LatLng location = LatLng(position.latitude, position.longitude);

      if (!mounted) return;

      setState(() {
        currentLocation = location;
        selectedPlaceName = null;
      });

      // نقل الخريطة إلى موقع المستخدم
      _mapController.move(location, 16);
    } catch (e) {
      if (!mounted) return;

      _showMessage('current_location_error'.tr());
    } finally {
      if (!mounted) return;

      setState(() {
        isLoadingLocation = false;
      });
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Directionality(
          textDirection: textDirection,
          child: Text(
            message,
            textAlign: isArabic ? TextAlign.right : TextAlign.left,
          ),
        ),
      ),
    );
  }

  // فتح تفاصيل المعلم
  void openPlaceDetails() {
    final place = selectedPlace;

    if (place == null) {
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => PlaceDetailsScreen(place: place)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final place = selectedPlace;

    return Directionality(
      textDirection: textDirection,
      child: Scaffold(
        backgroundColor: AppColors.background,

        appBar: AppBar(
          backgroundColor: AppColors.background,
          elevation: 0,
          centerTitle: true,

          title: Text(
            'map'.tr(),
            textDirection: textDirection,
            style: const TextStyle(
              color: AppColors.green,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),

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
                  ? Icons.arrow_forward_ios_rounded
                  : Icons.arrow_back_ios_new_rounded,
              color: AppColors.green,
            ),
          ),
        ),

        body: Stack(
          children: [
            // الخريطة
            FlutterMap(
              mapController: _mapController,

              options: MapOptions(
                initialCenter: makkahCenter,
                initialZoom: 13.5,

                onTap: (_, _) {
                  setState(() {
                    selectedPlaceName = null;
                  });
                },
              ),

              children: [
                // OpenStreetMap
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.makkah_tura',
                ),

                // علامات المعالم
                MarkerLayer(
                  markers: [
                    ...places.map((place) {
                      final placeLocation = LatLng(
                        place.latitude,
                        place.longitude,
                      );

                      return Marker(
                        point: placeLocation,
                        width: 55,
                        height: 55,

                        child: GestureDetector(
                          onTap: () {
                            setState(() {
                              selectedPlaceName = place.name;
                            });

                            _mapController.move(placeLocation, 15);
                          },

                          child: const Icon(
                            Icons.location_on_rounded,
                            size: 45,
                            color: AppColors.green,
                          ),
                        ),
                      );
                    }),

                    // موقع المستخدم
                    if (currentLocation != null)
                      Marker(
                        point: currentLocation!,
                        width: 60,
                        height: 60,

                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.2),
                                blurRadius: 8,
                              ),
                            ],
                          ),

                          child: const Icon(
                            Icons.my_location_rounded,
                            color: AppColors.gold,
                            size: 32,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),

            // مؤشر تحميل المعالم
            if (isLoadingPlaces)
              const Positioned(
                top: 80,
                left: 0,
                right: 0,
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.green),
                ),
              ),

            // البحث
            Positioned(
              top: 16,
              left: 16,
              right: 16,

              child: Material(
                elevation: 4,
                borderRadius: BorderRadius.circular(16),

                child: TextField(
                  textDirection: textDirection,
                  textAlign: isArabic ? TextAlign.right : TextAlign.left,

                  decoration: InputDecoration(
                    hintText: 'map_search_hint'.tr(),
                    hintTextDirection: textDirection,

                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: AppColors.green,
                    ),

                    filled: true,
                    fillColor: Colors.white,

                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),

                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                ),
              ),
            ),

            // بطاقة المعلم
            if (place != null)
              Positioned(
                bottom: 24,
                left: 16,
                right: 16,

                child: Container(
                  width: double.infinity,

                  padding: const EdgeInsets.all(16),

                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),

                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),

                  child: Directionality(
                    textDirection: textDirection,

                    child: Row(
                      textDirection: textDirection,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),

                          child: Image.asset(
                            place.image,
                            width: 70,
                            height: 70,
                            fit: BoxFit.cover,

                            errorBuilder: (context, error, stackTrace) {
                              return Container(
                                width: 70,
                                height: 70,
                                color: AppColors.surfaceSoft,
                                child: const Icon(
                                  Icons.image_not_supported_outlined,
                                  color: AppColors.textMuted,
                                ),
                              );
                            },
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
                                placeName(place.name),
                                textDirection: textDirection,
                                textAlign: isArabic
                                    ? TextAlign.right
                                    : TextAlign.left,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),

                              const SizedBox(height: 5),

                              Text(
                                categoryLabel(place.category),
                                textDirection: textDirection,
                                textAlign: isArabic
                                    ? TextAlign.right
                                    : TextAlign.left,
                                style: const TextStyle(
                                  color: AppColors.green,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),

                              const SizedBox(height: 5),

                              if (currentLocation != null)
                                Text(
                                  isArabic
                                      ? 'distance_away'.tr(
                                          args: [
                                            calculateDistance(
                                              LatLng(
                                                place.latitude,
                                                place.longitude,
                                              ),
                                            ).toStringAsFixed(1),
                                          ],
                                        )
                                      : 'distance_away'.tr(
                                          args: [
                                            calculateDistance(
                                              LatLng(
                                                place.latitude,
                                                place.longitude,
                                              ),
                                            ).toStringAsFixed(1),
                                          ],
                                        ),
                                  textDirection: textDirection,
                                  textAlign: isArabic
                                      ? TextAlign.right
                                      : TextAlign.left,
                                  style: const TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),

                              const SizedBox(height: 8),

                              GestureDetector(
                                onTap: openPlaceDetails,

                                child: Text(
                                  'view_details'.tr(),
                                  textDirection: textDirection,
                                  textAlign: isArabic
                                      ? TextAlign.right
                                      : TextAlign.left,
                                  style: const TextStyle(
                                    color: AppColors.green,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        IconButton(
                          onPressed: () {
                            setState(() {
                              selectedPlaceName = null;
                            });
                          },

                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // زر الموقع
            Positioned(
              bottom: 24,
              left: 16,

              child: FloatingActionButton(
                heroTag: 'mapLocationButton',

                backgroundColor: AppColors.green,

                foregroundColor: Colors.white,

                onPressed: getCurrentLocation,

                child: isLoadingLocation
                    ? const SizedBox(
                        width: 24,
                        height: 24,

                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.5,
                        ),
                      )
                    : const Icon(Icons.my_location_rounded),
              ),
            ),

            // حقوق OpenStreetMap
            Positioned(
              bottom: 5,
              right: 8,

              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),

                color: Colors.white.withValues(alpha: 0.85),

                child: const Text(
                  '© OpenStreetMap contributors',
                  style: TextStyle(fontSize: 10, color: Colors.black87),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
