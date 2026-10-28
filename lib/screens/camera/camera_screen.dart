import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_theme.dart';
import '../../services/landmark_recognition_service.dart';
import '../../services/location_service.dart';
import '../place/place_details_screen.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});
  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  Uint8List? image;
  double? latitude, longitude;
  double? locationAccuracyMeters;
  DateTime? locationTimestamp;
  AppLocationPrecision? locationPrecision;
  String? locationSource, captureMode, message;
  bool busy = false, attachCaptureLocation = false;
  bool get ar => context.locale.languageCode == 'ar';
  bool get cameraAvailable =>
      kIsWeb ||
      [
        TargetPlatform.android,
        TargetPlatform.iOS,
      ].contains(defaultTargetPlatform);
  Future<AppLocationReading?> captureLocation() async {
    final result = await AppLocationService.shared.current();
    if (!mounted) return null;
    final reading = result.reading;
    if (result.hasLocation && reading != null) {
      if (reading.quality != AppLocationQuality.precise) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ar
                  ? 'تم إرفاق الموقع مع دقته الفعلية؛ قد يكون تقريبيًا أو منخفض الدقة.'
                  : 'Location was attached with its reported accuracy; it may be approximate or low accuracy.',
            ),
          ),
        );
      }
      return reading;
    }
    final denied = result.status == AppLocationStatus.permissionDenied ||
        result.status == AppLocationStatus.permissionDeniedForever;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ar
              ? (denied
                    ? 'لم يُمنح إذن الموقع؛ يمكنك إرفاق موقع الصورة يدويًا.'
                    : 'تعذر جلب موقع حديث؛ يمكنك إرفاق موقع الصورة يدويًا.')
              : (denied
                    ? 'Location permission was not granted; attach the photo location manually.'
                    : 'A recent location was unavailable; attach the photo location manually.'),
        ),
      ),
    );
    return null;
  }

  Future<void> pick(ImageSource source) async {
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final photo = await ImagePicker().pickImage(
        source: source,
        maxWidth: 3000,
        maxHeight: 3000,
        imageQuality: 90,
      );
      if (photo == null) return;
      final bytes = await photo.readAsBytes();
      if (bytes.length > 10 * 1024 * 1024) {
        throw Exception('Image exceeds 10 MB');
      }
      final location = source == ImageSource.camera && attachCaptureLocation
          ? await captureLocation()
          : null;
      if (!mounted) return;
      setState(() {
        image = bytes;
        captureMode = source == ImageSource.camera ? 'camera' : 'gallery';
        latitude = location?.latitude;
        longitude = location?.longitude;
        locationAccuracyMeters = location?.accuracyMeters;
        locationTimestamp = location?.measuredAt;
        locationPrecision = location?.precision;
        locationSource = location == null ? null : 'capture_gps';
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          message =
              '${ar ? 'تعذر فتح الصورة أو الكاميرا' : 'Unable to open image or camera'}: $e';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  Future<void> photoLocation() async {
    final lat = TextEditingController(text: latitude?.toString() ?? '');
    final lon = TextEditingController(text: longitude?.toString() ?? '');
    final form = GlobalKey<FormState>();
    final selected = await showDialog<(double, double)>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ar ? 'موقع تصوير الصورة' : 'Photo capture location'),
        content: SizedBox(
          width: 420,
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  ar
                      ? 'أدخلي إحداثيات المكان الذي التُقطت فيه الصورة من دبوس الخريطة. موقعك الحالي لا يثبت مكان صورة قديمة.'
                      : 'Enter the capture location coordinates from a map pin. Your current location does not establish where an old photo was taken.',
                ),
                TextFormField(
                  controller: lat,
                  textDirection: ui.TextDirection.ltr,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Latitude'),
                  validator: (v) {
                    final n = double.tryParse(v ?? '');
                    return n == null || !n.isFinite || n < -90 || n > 90
                        ? 'Invalid latitude'
                        : null;
                  },
                ),
                TextFormField(
                  controller: lon,
                  textDirection: ui.TextDirection.ltr,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Longitude'),
                  validator: (v) {
                    final n = double.tryParse(v ?? '');
                    return n == null || !n.isFinite || n < -180 || n > 180
                        ? 'Invalid longitude'
                        : null;
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(ar ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(ctx, (
                  double.parse(lat.text),
                  double.parse(lon.text),
                ));
              }
            },
            child: Text(ar ? 'إرفاق موقع الصورة' : 'Attach photo location'),
          ),
        ],
      ),
    );
    lat.dispose();
    lon.dispose();
    if (selected != null && mounted) {
      setState(() {
        latitude = selected.$1;
        longitude = selected.$2;
        locationAccuracyMeters = null;
        locationTimestamp = null;
        locationPrecision = null;
        locationSource = 'photo_location';
        message = null;
      });
    }
  }

  Future<void> recognize() async {
    if (busy || image == null) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final result = await LandmarkRecognitionService.recognizeLandmark(
        image!,
        latitude: latitude,
        longitude: longitude,
        locationSource: locationSource,
        locationAccuracyMeters: locationAccuracyMeters,
        locationTimestamp: locationTimestamp,
        locationPrecision: locationPrecision,
        captureMode: captureMode,
      );
      if (!mounted) return;
      if (result.accepted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => LandmarkResultScreen(result: result, image: image!),
          ),
        );
      } else {
        setState(() {
          message = ar ? result.messageAr : result.messageEn;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          message = '${ar ? 'تعذر التعرف' : 'Recognition failed'}: $e';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppBar(
      title: Text(ar ? 'اكتشفي أماكن مكة' : 'Discover Makkah places'),
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          ar
              ? 'صوري مكانًا في مكة أو اختاري صورة له. المعالم الموجودة في القاعدة لها تفاصيل موثقة، ويمكن عرض أماكن أخرى بحسب الصورة وموقع تصويرها.'
              : 'Take or select a photo of a Makkah place. Database landmarks have curated details; other places can be shown using the image and its capture location.',
          style: const TextStyle(height: 1.7),
        ),
        const SizedBox(height: 16),
        if (image != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Image.memory(image!, height: 280, fit: BoxFit.cover),
          ),
        if (cameraAvailable)
          SwitchListTile(
            value: attachCaptureLocation,
            onChanged: busy
                ? null
                : (v) => setState(() {
                    attachCaptureLocation = v;
                  }),
            title: Text(
              ar
                  ? 'إرفاق موقعي عند تصوير صورة جديدة'
                  : 'Attach location when taking a new photo',
            ),
          ),
        if (cameraAvailable)
          FilledButton.icon(
            onPressed: busy ? null : () => pick(ImageSource.camera),
            icon: const Icon(Icons.camera_alt),
            label: Text(ar ? 'تصوير' : 'Take photo'),
          ),
        OutlinedButton.icon(
          onPressed: busy ? null : () => pick(ImageSource.gallery),
          icon: const Icon(Icons.photo_library),
          label: Text(ar ? 'اختيار صورة' : 'Choose photo'),
        ),
        if (!cameraAvailable)
          Text(
            ar
                ? 'التصوير المباشر غير مدعوم افتراضيًا على سطح المكتب؛ اختاري صورة من جهازك.'
                : 'Desktop camera capture is not supported by the default picker; choose a photo from your device.',
          ),
        if (image != null) ...[
          TextButton.icon(
            onPressed: busy ? null : photoLocation,
            icon: const Icon(Icons.location_on),
            label: Text(
              ar ? 'إضافة أو تعديل موقع الصورة' : 'Add or edit photo location',
            ),
          ),
          if (latitude != null)
            Text(
              'Photo location: $latitude, $longitude',
              textDirection: ui.TextDirection.ltr,
            ),
          if (latitude != null)
            TextButton(
              onPressed: busy
                  ? null
                  : () => setState(() {
                      latitude = null;
                      longitude = null;
                      locationAccuracyMeters = null;
                      locationTimestamp = null;
                      locationPrecision = null;
                      locationSource = null;
                    }),
              child: Text(
                ar ? 'إزالة الموقع المرفق' : 'Remove attached location',
              ),
            ),
          FilledButton(
            onPressed: busy ? null : recognize,
            child: Text(ar ? 'تحليل الصورة' : 'Analyse image'),
          ),
        ],
        if (busy)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: CircularProgressIndicator(),
            ),
          ),
        if (message != null)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(message!, style: const TextStyle(height: 1.6)),
          ),
      ],
    ),
  );
}

class LandmarkResultScreen extends StatelessWidget {
  final LandmarkRecognitionResult result;
  final Uint8List image;
  const LandmarkResultScreen({
    super.key,
    required this.result,
    required this.image,
  });
  @override
  Widget build(BuildContext context) {
    final ar = context.locale.languageCode == 'ar';
    final place = result.place;
    final name =
        place?.localizedName(ar) ??
        (ar || result.landmarkEn.isEmpty ? result.landmark : result.landmarkEn);
    final description =
        place?.localizedDescription(ar) ??
        (ar ? result.descriptionAr : result.descriptionEn);
    return Scaffold(
      appBar: AppBar(title: Text(ar ? 'نتيجة التعرف' : 'Recognition result')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Image.memory(image, height: 280, fit: BoxFit.cover),
          ),
          const SizedBox(height: 20),
          Text(
            name,
            style: const TextStyle(
              color: AppColors.green,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Text(description, style: const TextStyle(height: 1.7)),
          const SizedBox(height: 16),
          Text(ar ? result.messageAr : result.messageEn),
          Text(
            ar
                ? (place == null
                      ? 'لم يتم التحقق من هوية المكان. هذا وصف عام غير مؤكد، وموقع الصورة ليس موقع وجهة مؤكدة.'
                      : 'المعلم مرتبط بقاعدة التطبيق؛ افتحي التفاصيل لعرض الملخص ومراجعه.')
                : (place == null
                      ? 'The place identity is unverified. This is a general, unverified description; the photo location is not a verified destination.'
                      : 'This landmark is linked to the app database; open details for its curated summary and sources.'),
          ),
          if (place != null)
            FilledButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PlaceDetailsScreen(place: place),
                ),
              ),
              child: Text(ar ? 'تفاصيل المعلم' : 'Place details'),
            ),
          if (place == null &&
              result.latitude != null &&
              result.longitude != null)
            OutlinedButton.icon(
              icon: const Icon(Icons.map),
              label: Text(
                ar ? 'موقع الصورة على الخريطة' : 'Photo location on map',
              ),
              onPressed: () async {
                final uri = Uri.https('www.google.com', '/maps/search/', {
                  'api': '1',
                  'query': '${result.latitude},${result.longitude}',
                });
                try {
                  final ok = await launchUrl(
                    uri,
                    mode: LaunchMode.externalApplication,
                  );
                  if (!ok && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ar ? 'تعذر فتح الخريطة' : 'Unable to open map',
                        ),
                      ),
                    );
                  }
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ar ? 'تعذر فتح الخريطة' : 'Unable to open map',
                        ),
                      ),
                    );
                  }
                }
              },
            ),
        ],
      ),
    );
  }
}
