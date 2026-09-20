import 'dart:io';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

class LandmarkResultScreen extends StatelessWidget {
  final String landmarkName;
  final File image;

  const LandmarkResultScreen({
    super.key,
    required this.landmarkName,
    required this.image,
  });

  String get description {
    switch (landmarkName.trim()) {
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

  String get translatedLandmarkName {
    switch (landmarkName.trim()) {
      case 'المسجد الحرام':
        return 'masjid_haram'.tr();

      case 'غار حراء':
        return 'ghaar_hiraa'.tr();

      case 'جبل النور':
        return 'jabal_alnoor'.tr();

      case 'جبل ثور':
        return 'jabal_thawr'.tr();

      default:
        return landmarkName;
    }
  }

  IconData get landmarkIcon {
    switch (landmarkName.trim()) {
      case 'المسجد الحرام':
        return Icons.mosque_outlined;

      case 'غار حراء':
      case 'جبل النور':
      case 'جبل ثور':
        return Icons.landscape_outlined;

      default:
        return Icons.place_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool arabic = context.locale.languageCode == 'ar';

    final ui.TextDirection direction = arabic
        ? ui.TextDirection.rtl
        : ui.TextDirection.ltr;

    return Directionality(
      textDirection: direction,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8F7F2),

        appBar: AppBar(
          backgroundColor: const Color(0xFFF8F7F2),
          elevation: 0,
          centerTitle: true,

          leading: IconButton(
            icon: Icon(
              arabic ? Icons.arrow_back_ios_new : Icons.arrow_forward_ios,
              color: const Color(0xFF287D5A),
            ),
            onPressed: () {
              Navigator.pop(context);
            },
          ),

          title: Text(
            'recognition_result'.tr(),
            textDirection: direction,
            style: const TextStyle(
              color: Color(0xFF287D5A),
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),

        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),

            child: Column(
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
                          color: const Color(0xFFF7F0DC),
                          borderRadius: BorderRadius.circular(20),
                        ),

                        child: Icon(
                          landmarkIcon,
                          color: const Color(0xFF287D5A),
                          size: 38,
                        ),
                      ),

                      const SizedBox(height: 18),

                      Text(
                        'recognized_landmark'.tr(),
                        textDirection: direction,
                        textAlign: arabic ? TextAlign.right : TextAlign.left,
                        style: const TextStyle(
                          color: Color(0xFF777777),
                          fontSize: 14,
                        ),
                      ),

                      const SizedBox(height: 8),

                      Text(
                        translatedLandmarkName,
                        textDirection: direction,
                        textAlign: TextAlign.center,

                        style: const TextStyle(
                          color: Color(0xFF287D5A),
                          fontSize: 25,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 20),

                      Text(
                        description,
                        textDirection: direction,
                        textAlign: TextAlign.center,

                        style: const TextStyle(
                          color: Color(0xFF555555),
                          fontSize: 15,
                          height: 1.7,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                SizedBox(
                  width: double.infinity,
                  height: 54,

                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                    },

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
                      backgroundColor: const Color(0xFF287D5A),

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
