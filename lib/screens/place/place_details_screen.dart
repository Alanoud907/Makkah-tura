import 'package:flutter/material.dart';

import '../../models/place_model.dart';
import '../../services/favorites_service.dart';
import '../map/map_screen.dart';

class PlaceDetailsScreen extends StatefulWidget {
  final Place? place;

  // القيم القديمة نخليها مؤقتًا حتى لا نكسر الشاشات
  // التي لم نربطها بعد بقاعدة البيانات.
  final String? placeName;
  final String? description;
  final String? image;
  final String? category;

  const PlaceDetailsScreen({
    super.key,
    this.place,
    this.placeName,
    this.description,
    this.image,
    this.category,
  });

  String get displayName => place?.name ?? placeName ?? '';
  String get displayDescription => place?.description ?? description ?? '';
  String get displayImage => place?.image ?? image ?? '';
  String get displayCategory => place?.category ?? category ?? '';

  @override
  State<PlaceDetailsScreen> createState() => _PlaceDetailsScreenState();
}

class _PlaceDetailsScreenState extends State<PlaceDetailsScreen> {
  bool get isFavorite {
    return FavoritesService.isFavorite(widget.displayName);
  }

  void toggleFavorite() {
    setState(() {
      FavoritesService.toggleFavorite(widget.displayName);
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isFavorite
              ? 'تمت إضافة المعلم إلى المفضلة'
              : 'تمت إزالة المعلم من المفضلة',
          textDirection: TextDirection.rtl,
        ),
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

        title: const Text(
          'تفاصيل المعلم',
          textDirection: TextDirection.rtl,
          style: TextStyle(
            color: Color(0xFF287D5A),
            fontSize: 21,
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

        actions: [
          IconButton(
            onPressed: toggleFavorite,
            icon: Icon(
              isFavorite
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              color: const Color(0xFF287D5A),
              size: 27,
            ),
          ),
        ],
      ),

      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // صورة المعلم
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Image.asset(
                widget.displayImage,
                width: double.infinity,
                height: 230,
                fit: BoxFit.cover,
              ),
            ),

            const SizedBox(height: 22),

            // اسم المعلم
            Text(
              widget.displayName,
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: Color(0xFF287D5A),
                fontSize: 25,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 10),

            // الوصف
            Text(
              widget.displayDescription,
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: Color(0xFF666666),
                fontSize: 15,
                height: 1.7,
              ),
            ),

            const SizedBox(height: 25),

            // المعلومات
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  _buildInfoRow(
                    icon: Icons.location_on_outlined,
                    title: 'الموقع',
                    value: 'مكة المكرمة',
                  ),

                  const Divider(height: 25),

                  _buildInfoRow(
                    icon: Icons.info_outline_rounded,
                    title: 'التصنيف',
                    value: widget.displayCategory,
                  ),

                  const Divider(height: 25),

                  _buildInfoRow(
                    icon: Icons.explore_outlined,
                    title: 'الخدمة',
                    value: 'استكشاف المعلم',
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // عرض المعلم على الخريطة
            SizedBox(
              height: 55,
              child: ElevatedButton.icon(
                onPressed: () {
                  if (widget.place == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'لا تتوفر بيانات الموقع لهذا المعلم',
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
                          MapScreen(initialPlace: widget.place),
                    ),
                  );
                },
                icon: const Icon(Icons.map_outlined, color: Colors.white),
                label: const Text(
                  'عرض على الخريطة',
                  textDirection: TextDirection.rtl,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF287D5A),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 25),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Row(
      textDirection: TextDirection.rtl,
      children: [
        Container(
          width: 45,
          height: 45,
          decoration: BoxDecoration(
            color: const Color(0xFFF7F0DC),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(icon, color: const Color(0xFF287D5A)),
        ),

        const SizedBox(width: 12),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                title,
                textDirection: TextDirection.rtl,
                style: const TextStyle(color: Color(0xFF999999), fontSize: 12),
              ),

              const SizedBox(height: 3),

              Text(
                value,
                textDirection: TextDirection.rtl,
                style: const TextStyle(
                  color: Color(0xFF333333),
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
