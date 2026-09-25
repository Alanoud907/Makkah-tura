// ============================================================================
// الملف: camera_screen.dart
// الوظيفة: التقاط/اختيار صورة والتعرف على المعلم ثم عرض النتيجة.
// الأقسام/المسؤوليات الرئيسية:
// - الكاميرا والاستديو
// - LandmarkRecognitionService
// - حالات التعرف
// - LandmarkResultScreen المدمجة
// ============================================================================
import 'dart:io';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/app_theme.dart';

import 'package:image_picker/image_picker.dart';

import '../../models/place_model.dart';
import '../../services/landmark_recognition_service.dart';
import '../place/place_details_screen.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  final ImagePicker _picker = ImagePicker();

  File? selectedImage;

  bool isRecognizing = false;

  bool get isArabic => context.locale.languageCode == 'ar';

  ui.TextDirection get textDirection =>
      isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr;

  // التقاط صورة من الكاميرا
  Future<void> takePhoto() async {
    final XFile? image = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 85,
    );

    if (image == null) {
      return;
    }

    setState(() {
      selectedImage = File(image.path);
    });
  }

  // اختيار صورة من المعرض
  Future<void> pickFromGallery() async {
    final XFile? image = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );

    if (image == null) {
      return;
    }

    setState(() {
      selectedImage = File(image.path);
    });
  }

  // إعادة التصوير
  Future<void> retakePhoto() async {
    await takePhoto();
  }

  // التعرف على المعلم باستخدام الذكاء الاصطناعي
  Future<void> recognizeLandmark() async {
    if (selectedImage == null) {
      return;
    }

    setState(() {
      isRecognizing = true;
    });

    final result = await LandmarkRecognitionService.recognizeLandmark(
      selectedImage!,
    );

    if (!mounted) {
      return;
    }

    setState(() {
      isRecognizing = false;
    });

    if (result == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Directionality(
            textDirection: textDirection,
            child: Text(
              'recognition_error'.tr(),
              textAlign: isArabic ? TextAlign.right : TextAlign.left,
            ),
          ),
        ),
      );

      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            LandmarkResultScreen(result: result, image: selectedImage!),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: textDirection,
      child: Scaffold(
        backgroundColor: AppColors.background,

        appBar: AppBar(
          backgroundColor: AppColors.background,
          elevation: 0,
          centerTitle: true,

          leading: IconButton(
            icon: Icon(
              isArabic ? Icons.arrow_back_ios_new : Icons.arrow_forward_ios,
              color: AppColors.green,
            ),
            onPressed: () {
              Navigator.pop(context);
            },
          ),

          title: Text(
            'camera_discover'.tr(),
            textDirection: textDirection,
            style: const TextStyle(
              color: AppColors.green,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),

        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: selectedImage == null
                ? _buildCameraIntro()
                : _buildCapturedImage(),
          ),
        ),
      ),
    );
  }

  // الشاشة الأولى
  Widget _buildCameraIntro() {
    return Column(
      children: [
        const SizedBox(height: 30),

        Text(
          'camera_title'.tr(),
          textDirection: textDirection,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.bold,
            color: AppColors.text,
          ),
        ),

        const SizedBox(height: 12),

        Text(
          'camera_subtitle'.tr(),
          textDirection: textDirection,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 15,
            color: AppColors.textSecondary,
            height: 1.5,
          ),
        ),

        const SizedBox(height: 45),

        Expanded(
          child: Container(
            width: double.infinity,

            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(25),
              border: Border.all(color: AppColors.gold, width: 1.5),
            ),

            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.camera_alt_outlined,
                  size: 90,
                  color: AppColors.green,
                ),

                const SizedBox(height: 20),

                Text(
                  'camera_ready'.tr(),
                  textDirection: textDirection,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: AppColors.green,
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 25),

        // أزرار الكاميرا والمعرض
        Row(
          textDirection: textDirection,
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: takePhoto,

                icon: const Icon(Icons.camera_alt_rounded, color: Colors.white),

                label: Text(
                  'capture_photo'.tr(),
                  textDirection: textDirection,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),

                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.green,
                  minimumSize: const Size(double.infinity, 55),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),

            const SizedBox(width: 12),

            Expanded(
              child: OutlinedButton.icon(
                onPressed: pickFromGallery,

                icon: const Icon(
                  Icons.photo_library_outlined,
                  color: AppColors.green,
                ),

                label: Text(
                  'from_gallery'.tr(),
                  textDirection: textDirection,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.green,
                  ),
                ),

                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 55),
                  side: const BorderSide(color: AppColors.green),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  backgroundColor: Colors.white,
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 10),
      ],
    );
  }

  // شاشة الصورة بعد التقاطها أو اختيارها
  Widget _buildCapturedImage() {
    return Column(
      children: [
        const SizedBox(height: 10),

        Text(
          'photo_captured'.tr(),
          textDirection: textDirection,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: AppColors.text,
          ),
        ),

        const SizedBox(height: 15),

        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),

            child: Image.file(
              selectedImage!,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
          ),
        ),

        const SizedBox(height: 20),

        Row(
          textDirection: textDirection,
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: retakePhoto,

                icon: const Icon(Icons.refresh_rounded, color: AppColors.green),

                label: Text(
                  'retake_photo'.tr(),
                  textDirection: textDirection,
                  style: const TextStyle(
                    color: AppColors.green,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 52),
                  side: const BorderSide(color: AppColors.green),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
              ),
            ),

            const SizedBox(width: 12),

            Expanded(
              child: ElevatedButton(
                onPressed: isRecognizing ? null : recognizeLandmark,

                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.gold,
                  minimumSize: const Size(double.infinity, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),

                child: isRecognizing
                    ? const SizedBox(
                        width: 24,
                        height: 24,

                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Colors.white,
                          ),
                        ),
                      )
                    : Text(
                        'discover_landmark'.tr(),
                        textDirection: textDirection,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 10),
      ],
    );
  }
}

// =========================================================
// شاشة نتيجة التعرف على المعلم
// =========================================================
// هذه الشاشة خاصة بميزة الكاميرا فقط، لذلك تم دمجها في نفس ملف CameraScreen
// لتقليل الملفات بدون دمج منطق الذكاء الاصطناعي نفسه؛ الخدمة بقيت مستقلة.

class LandmarkResultScreen extends StatelessWidget {
  final LandmarkRecognitionResult result;
  final File image;

  const LandmarkResultScreen({
    super.key,
    required this.result,
    required this.image,
  });

  Place? get place => result.place;

  String _translatedLandmarkName(bool arabic) {
    if (place != null) {
      return place!.localizedName(arabic);
    }

    switch (result.landmark.trim()) {
      case 'المسجد الحرام':
        return 'masjid_haram'.tr();
      case 'غار حراء':
        return 'ghaar_hiraa'.tr();
      case 'جبل النور':
        return 'jabal_alnoor'.tr();
      case 'جبل ثور':
        return 'jabal_thawr'.tr();
      case 'مسجد التنعيم':
        return 'masjid_al_taneem'.tr();
      case 'مسجد الجن':
        return 'masjid_al_jinn'.tr();
      case 'جبل أبي قبيس':
        return 'jabal_abu_qubais'.tr();
      case 'مقبرة المعلاة':
        return 'jannat_al_mualla'.tr();
      case 'مسجد البيعة':
        return 'al_bayah_mosque'.tr();
      default:
        return result.landmark;
    }
  }

  String _description(bool arabic) {
    if (place != null &&
        place!.localizedDescription(arabic).trim().isNotEmpty) {
      return place!.localizedDescription(arabic);
    }

    switch (result.landmark.trim()) {
      case 'المسجد الحرام':
        return 'masjid_haram_ai_description'.tr();
      case 'غار حراء':
        return 'ghaar_hiraa_ai_description'.tr();
      case 'جبل النور':
        return 'jabal_alnoor_ai_description'.tr();
      case 'جبل ثور':
        return 'jabal_thawr_ai_description'.tr();
      default:
        return 'unknown_landmark_description'.tr();
    }
  }

  IconData get landmarkIcon {
    switch (result.landmark.trim()) {
      case 'المسجد الحرام':
      case 'مسجد التنعيم':
      case 'مسجد الجن':
      case 'مسجد البيعة':
        return Icons.mosque_outlined;
      case 'غار حراء':
      case 'جبل النور':
      case 'جبل ثور':
      case 'جبل أبي قبيس':
        return Icons.landscape_outlined;
      default:
        return Icons.place_outlined;
    }
  }

  Widget _buildImage(String value, {double? width, double? height}) {
    final isNetwork =
        value.startsWith('http://') || value.startsWith('https://');

    if (isNetwork) {
      return Image.network(
        value,
        width: width,
        height: height,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      );
    }

    return Image.asset(
      value,
      width: width,
      height: height,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
  }

  Widget _infoRow({
    required IconData icon,
    required String title,
    required String value,
    required ui.TextDirection direction,
    required bool arabic,
  }) {
    if (value.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        textDirection: direction,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.green, size: 21),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: arabic
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  textDirection: direction,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  textDirection: direction,
                  textAlign: arabic ? TextAlign.right : TextAlign.left,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool arabic = context.locale.languageCode == 'ar';
    final ui.TextDirection direction = arabic
        ? ui.TextDirection.rtl
        : ui.TextDirection.ltr;

    final recognizedPlace = place;
    final additionalImages =
        recognizedPlace?.images
            .where((item) => item.trim().isNotEmpty)
            .toSet()
            .toList() ??
        const <String>[];

    return Directionality(
      textDirection: direction,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: Icon(
              arabic ? Icons.arrow_back_ios_new : Icons.arrow_forward_ios,
              color: AppColors.green,
            ),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(
            'recognition_result'.tr(),
            textDirection: direction,
            style: const TextStyle(
              color: AppColors.green,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: Image.file(
                    image,
                    width: double.infinity,
                    height: 260,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: 25),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 70,
                        height: 70,
                        decoration: BoxDecoration(
                          color: AppColors.goldSoft,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Icon(
                          landmarkIcon,
                          color: AppColors.green,
                          size: 38,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'recognized_landmark'.tr(),
                        textDirection: direction,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _translatedLandmarkName(arabic),
                        textDirection: direction,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.green,
                          fontSize: 25,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        _description(arabic),
                        textDirection: direction,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 15,
                          height: 1.7,
                        ),
                      ),
                      if (recognizedPlace != null) ...[
                        const Divider(height: 30),
                        _infoRow(
                          icon: Icons.home_work_outlined,
                          title: 'national_address'.tr(),
                          value: recognizedPlace.localizedNationalAddress(
                            arabic,
                          ),
                          direction: direction,
                          arabic: arabic,
                        ),
                        _infoRow(
                          icon: Icons.star_rounded,
                          title: 'rating'.tr(),
                          value:
                              '${recognizedPlace.rating.toStringAsFixed(1)} / 5 (${recognizedPlace.reviewCount})',
                          direction: direction,
                          arabic: arabic,
                        ),
                        if (recognizedPlace
                            .localizedHistoricalInfo(arabic)
                            .trim()
                            .isNotEmpty)
                          _infoRow(
                            icon: Icons.history_edu_outlined,
                            title: 'historical_information'.tr(),
                            value: recognizedPlace.localizedHistoricalInfo(
                              arabic,
                            ),
                            direction: direction,
                            arabic: arabic,
                          ),
                      ],
                    ],
                  ),
                ),
                if (additionalImages.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(
                    'additional_images'.tr(),
                    textDirection: direction,
                    textAlign: arabic ? TextAlign.right : TextAlign.left,
                    style: const TextStyle(
                      color: AppColors.green,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 100,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      reverse: arabic,
                      itemCount: additionalImages.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (_, index) {
                        return ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: _buildImage(
                            additionalImages[index],
                            width: 115,
                            height: 100,
                          ),
                        );
                      },
                    ),
                  ),
                ],
                if (recognizedPlace != null) ...[
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 54,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                PlaceDetailsScreen(place: recognizedPlace),
                          ),
                        );
                      },
                      icon: const Icon(
                        Icons.info_outline,
                        color: AppColors.green,
                      ),
                      label: Text(
                        'view_full_details'.tr(),
                        textDirection: direction,
                        style: const TextStyle(
                          color: AppColors.green,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.green),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                SizedBox(
                  height: 54,
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.camera_alt_outlined,
                      color: Colors.white,
                    ),
                    label: Text(
                      'capture_another_landmark'.tr(),
                      textDirection: direction,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.green,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
