import 'dart:io';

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
        return 'المسجد الحرام هو أعظم مسجد في الإسلام، ويحتضن الكعبة المشرفة في مكة المكرمة.';

      case 'غار حراء':
        return 'غار حراء يقع في جبل النور، وهو المكان الذي كان النبي محمد ﷺ يتعبد فيه قبل نزول الوحي.';

      case 'جبل النور':
        return 'جبل النور من المعالم التاريخية في مكة المكرمة، ويقع فيه غار حراء.';

      case 'جبل ثور':
        return 'جبل ثور من المعالم التاريخية في مكة المكرمة، ويقع فيه غار ثور.';

      default:
        return 'لم يتم العثور على معلومات لهذا المعلم ضمن المعالم المدعومة حاليًا.';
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
          'نتيجة الاكتشاف',
          textDirection: TextDirection.rtl,
          style: TextStyle(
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

                    const Text(
                      'تم التعرف على المعلم',
                      textDirection: TextDirection.rtl,
                      style: TextStyle(color: Color(0xFF777777), fontSize: 14),
                    ),

                    const SizedBox(height: 8),

                    Text(
                      landmarkName,
                      textDirection: TextDirection.rtl,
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
                      textDirection: TextDirection.rtl,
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
                  label: const Text(
                    'تصوير معلم آخر',
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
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
    );
  }
}
