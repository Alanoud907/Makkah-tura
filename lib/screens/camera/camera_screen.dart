import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/landmark_recognition_service.dart';
import 'landmark_result_screen.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  final ImagePicker _picker = ImagePicker();

  File? selectedImage;

  bool isRecognizing = false;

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

    final landmark = await LandmarkRecognitionService.recognizeLandmark(
      selectedImage!,
    );

    if (!mounted) {
      return;
    }

    setState(() {
      isRecognizing = false;
    });

    if (landmark == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'حدث خطأ أثناء التعرف على المعلم.',
            textDirection: TextDirection.rtl,
          ),
        ),
      );

      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            LandmarkResultScreen(landmarkName: landmark, image: selectedImage!),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F7F2),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF8F7F2),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Color(0xFF287D5A)),
          onPressed: () {
            Navigator.pop(context);
          },
        ),
        title: const Text(
          'صوّر واكتشف',
          textDirection: TextDirection.rtl,
          style: TextStyle(
            color: Color(0xFF287D5A),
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
    );
  }

  // الشاشة الأولى
  Widget _buildCameraIntro() {
    return Column(
      children: [
        const SizedBox(height: 30),

        const Text(
          'صوّر أحد معالم مكة',
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.bold,
            color: Color(0xFF333333),
          ),
        ),

        const SizedBox(height: 12),

        const Text(
          'التقط صورة للمعلم لاكتشاف معلوماته والتعرف عليه.',
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 15, color: Color(0xFF777777), height: 1.5),
        ),

        const SizedBox(height: 45),

        Expanded(
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(25),
              border: Border.all(color: const Color(0xFFD8B45A), width: 1.5),
            ),
            child: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.camera_alt_outlined,
                  size: 90,
                  color: Color(0xFF287D5A),
                ),
                SizedBox(height: 20),
                Text(
                  'الكاميرا جاهزة',
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF287D5A),
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 25),

        // أزرار الكاميرا والمعرض
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: takePhoto,
                icon: const Icon(Icons.camera_alt_rounded, color: Colors.white),
                label: const Text(
                  'التقاط صورة',
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF287D5A),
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
                  color: Color(0xFF287D5A),
                ),
                label: const Text(
                  'من المعرض',
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF287D5A),
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 55),
                  side: const BorderSide(color: Color(0xFF287D5A)),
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

        const Text(
          'تم التقاط الصورة',
          textDirection: TextDirection.rtl,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: Color(0xFF333333),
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
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: retakePhoto,
                icon: const Icon(
                  Icons.refresh_rounded,
                  color: Color(0xFF287D5A),
                ),
                label: const Text(
                  'إعادة التصوير',
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    color: Color(0xFF287D5A),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 52),
                  side: const BorderSide(color: Color(0xFF287D5A)),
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
                  backgroundColor: const Color(0xFFD8B45A),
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
                    : const Text(
                        'اكتشف المعلم',
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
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
