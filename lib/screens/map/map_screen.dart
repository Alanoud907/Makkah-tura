import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../models/place_model.dart';
import '../../services/places_service.dart';
import '../place/place_details_screen.dart';

class MapScreen extends StatefulWidget {
  final Place? initialPlace;

  const MapScreen({super.key, this.initialPlace});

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

      _showMessage('تعذر تحميل المعالم من قاعدة البيانات');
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

        _showMessage('يرجى تشغيل خدمة الموقع من إعدادات الجهاز');

        return;
      }

      // معرفة حالة الصلاحية الحالية
      LocationPermission permission = await Geolocator.checkPermission();

      // طلب الصلاحية إذا لم تكن موجودة
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();

        if (permission == LocationPermission.denied) {
          if (!mounted) return;

          _showMessage('تم رفض صلاحية الوصول إلى الموقع');

          return;
        }
      }

      // إذا تم رفض الصلاحية نهائيًا
      if (permission == LocationPermission.deniedForever) {
        if (!mounted) return;

        _showMessage(
          'تم رفض صلاحية الموقع نهائيًا، يمكنك تفعيلها من إعدادات التطبيق',
        );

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

      _showMessage('تعذر الحصول على موقعك الحالي');
    } finally {
      if (!mounted) return;

      setState(() {
        isLoadingLocation = false;
      });
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message, textDirection: TextDirection.rtl)),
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

    return Scaffold(
      backgroundColor: const Color(0xFFF8F7F2),

      appBar: AppBar(
        backgroundColor: const Color(0xFFF8F7F2),
        elevation: 0,
        centerTitle: true,

        title: const Text(
          'الخريطة',
          textDirection: TextDirection.rtl,
          style: TextStyle(
            color: Color(0xFF287D5A),
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),

        leading: IconButton(
          onPressed: () {
            Navigator.pop(context);
          },
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Color(0xFF287D5A),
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
                          color: Color(0xFF287D5A),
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
                          color: Color(0xFFD8B45A),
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
                child: CircularProgressIndicator(color: Color(0xFF287D5A)),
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
                textDirection: TextDirection.rtl,

                decoration: InputDecoration(
                  hintText: 'ابحث عن معلم أو مكان',
                  hintTextDirection: TextDirection.rtl,

                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: Color(0xFF287D5A),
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
                  textDirection: TextDirection.rtl,

                  child: Row(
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
                              color: const Color(0xFFF0F0F0),
                              child: const Icon(
                                Icons.image_not_supported_outlined,
                                color: Color(0xFF999999),
                              ),
                            );
                          },
                        ),
                      ),

                      const SizedBox(width: 12),

                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,

                          children: [
                            Text(
                              place.name,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),

                            const SizedBox(height: 5),

                            Text(
                              place.category,
                              style: const TextStyle(
                                color: Color(0xFF287D5A),
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),

                            const SizedBox(height: 5),

                            if (currentLocation != null)
                              Text(
                                'يبعد عنك ${calculateDistance(LatLng(place.latitude, place.longitude)).toStringAsFixed(1)} كم',
                                textDirection: TextDirection.rtl,
                                style: const TextStyle(
                                  color: Color(0xFF777777),
                                  fontSize: 12,
                                ),
                              ),

                            const SizedBox(height: 8),

                            GestureDetector(
                              onTap: openPlaceDetails,

                              child: const Text(
                                'عرض التفاصيل',
                                style: TextStyle(
                                  color: Color(0xFF287D5A),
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

              backgroundColor: const Color(0xFF287D5A),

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
    );
  }
}
