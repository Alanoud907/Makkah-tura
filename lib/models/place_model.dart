// ============================================================================
// الملف: place_model.dart
// الوظيفة: نموذج بيانات المعالم وتحويل بيانات API إلى كائنات Flutter.
// الأقسام/المسؤوليات الرئيسية:
// - Place وتحويل JSON
// - الدعم الثنائي للغة
// - العنوان الوطني والتقييم والصور المتعددة
// - الشخصيات المرتبطة بالمعلم
// ============================================================================
class Place {
  final int id;

  final String name;
  final String nameEn;

  final String description;
  final String descriptionEn;

  final String image;

  final String category;

  final double latitude;
  final double longitude;

  final String address;
  final String addressEn;

  final String nationalAddress;
  final String nationalAddressEn;
  final String buildingNumber;
  final String district;
  final String districtEn;
  final String city;
  final String cityEn;
  final String postalCode;
  final String additionalNumber;

  final String historicalInfo;
  final String historicalInfoEn;

  final double rating;
  final int reviewCount;

  // الصور الإضافية فقط
  // الصورة الرئيسية موجودة في image
  final List<String> images;

  Place({
    required this.id,
    required this.name,
    required this.nameEn,
    required this.description,
    required this.descriptionEn,
    required this.image,
    required this.category,
    required this.latitude,
    required this.longitude,
    required this.address,
    required this.addressEn,
    required this.nationalAddress,
    required this.nationalAddressEn,
    required this.buildingNumber,
    required this.district,
    required this.districtEn,
    required this.city,
    required this.cityEn,
    required this.postalCode,
    required this.additionalNumber,
    required this.historicalInfo,
    required this.historicalInfoEn,
    required this.rating,
    required this.reviewCount,
    required this.images,
  });

  factory Place.fromJson(Map<String, dynamic> json) {
    // الصورة الرئيسية
    final String primaryImage = json['image']?.toString().trim() ?? '';

    // الصور الإضافية القادمة من API
    final dynamic rawImages = json['images'];

    final List<String> parsedImages = [];

    if (rawImages is List) {
      for (final item in rawImages) {
        final String image = item.toString().trim();

        // نضيف الصورة فقط إذا:
        // 1) ليست فارغة
        // 2) ليست الصورة الرئيسية
        // 3) ليست مكررة
        if (image.isNotEmpty &&
            image != primaryImage &&
            !parsedImages.contains(image)) {
          parsedImages.add(image);
        }
      }
    }

    return Place(
      id: json['id'] is int
          ? json['id']
          : int.tryParse(json['id'].toString()) ?? 0,

      name: json['name']?.toString() ?? '',

      nameEn: json['name_en']?.toString() ?? '',

      description: json['description']?.toString() ?? '',

      descriptionEn: json['description_en']?.toString() ?? '',

      image: primaryImage,

      category: json['category']?.toString() ?? '',

      latitude: double.tryParse(json['latitude'].toString()) ?? 0,

      longitude: double.tryParse(json['longitude'].toString()) ?? 0,

      address: json['address']?.toString() ?? '',

      addressEn: json['address_en']?.toString() ?? '',

      nationalAddress: json['national_address']?.toString() ?? '',

      nationalAddressEn: json['national_address_en']?.toString() ?? '',

      buildingNumber: json['building_number']?.toString() ?? '',

      district: json['district']?.toString() ?? '',

      districtEn: json['district_en']?.toString() ?? '',

      city: json['city']?.toString() ?? '',

      cityEn: json['city_en']?.toString() ?? '',

      postalCode: json['postal_code']?.toString() ?? '',

      additionalNumber: json['additional_number']?.toString() ?? '',

      historicalInfo: json['historical_info']?.toString() ?? '',

      historicalInfoEn: json['historical_info_en']?.toString() ?? '',

      rating: double.tryParse(json['rating'].toString()) ?? 0,

      reviewCount: int.tryParse(json['review_count'].toString()) ?? 0,

      images: parsedImages,
    );
  }

  // =========================================
  // الاسم حسب اللغة
  // =========================================

  String localizedName(bool isArabic) {
    if (isArabic || nameEn.isEmpty) {
      return name;
    }

    return nameEn;
  }

  // =========================================
  // الوصف حسب اللغة
  // =========================================

  String localizedDescription(bool isArabic) {
    if (isArabic || descriptionEn.isEmpty) {
      return description;
    }

    return descriptionEn;
  }

  // =========================================
  // العنوان حسب اللغة
  // =========================================

  String localizedAddress(bool isArabic) {
    if (isArabic || addressEn.isEmpty) {
      return address;
    }

    return addressEn;
  }

  // =========================================
  // العنوان الوطني
  // =========================================

  String localizedNationalAddress(bool isArabic) {
    final preferred = isArabic
        ? nationalAddress.trim()
        : nationalAddressEn.trim();

    if (preferred.isNotEmpty) {
      return preferred;
    }

    final fallback = nationalAddress.trim();
    if (fallback.isNotEmpty) {
      return fallback;
    }

    final localizedDistrict = (!isArabic && districtEn.trim().isNotEmpty)
        ? districtEn.trim()
        : district.trim();
    final localizedCity = (!isArabic && cityEn.trim().isNotEmpty)
        ? cityEn.trim()
        : city.trim();

    final parts = [
      buildingNumber.trim(),
      localizedDistrict,
      localizedCity,
      postalCode.trim(),
      additionalNumber.trim(),
    ].where((part) => part.isNotEmpty).toList();

    return parts.join(' - ');
  }

  String localizedDistrict(bool isArabic) {
    if (!isArabic && districtEn.trim().isNotEmpty) {
      return districtEn.trim();
    }
    return district.trim();
  }

  String localizedCity(bool isArabic) {
    if (!isArabic && cityEn.trim().isNotEmpty) {
      return cityEn.trim();
    }
    return city.trim();
  }

  // =========================================
  // المعلومات التاريخية حسب اللغة
  // =========================================

  String localizedHistoricalInfo(bool isArabic) {
    if (isArabic || historicalInfoEn.isEmpty) {
      return historicalInfo;
    }

    return historicalInfoEn;
  }
}

// =========================================================
// نموذج الشخصيات المرتبطة بالمعلم
// =========================================================
// بقي داخل نفس ملف Place لأنه نموذج صغير تابع لنطاق المعالم.

class PlacePerson {
  final int id;
  final String nameAr;
  final String nameEn;
  final String roleAr;
  final String roleEn;
  final String descriptionAr;
  final String descriptionEn;
  final String sourceName;
  final String sourceUrl;

  const PlacePerson({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.roleAr,
    required this.roleEn,
    required this.descriptionAr,
    required this.descriptionEn,
    required this.sourceName,
    required this.sourceUrl,
  });

  factory PlacePerson.fromJson(Map<String, dynamic> json) {
    return PlacePerson(
      id: json['id'] is int
          ? json['id'] as int
          : int.tryParse(json['id']?.toString() ?? '') ?? 0,
      nameAr: json['name_ar']?.toString() ?? '',
      nameEn: json['name_en']?.toString() ?? '',
      roleAr: json['role_ar']?.toString() ?? '',
      roleEn: json['role_en']?.toString() ?? '',
      descriptionAr: json['description_ar']?.toString() ?? '',
      descriptionEn: json['description_en']?.toString() ?? '',
      sourceName: json['source_name']?.toString() ?? '',
      sourceUrl: json['source_url']?.toString() ?? '',
    );
  }

  String localizedName(bool isArabic) {
    if (isArabic || nameEn.trim().isEmpty) {
      return nameAr;
    }
    return nameEn;
  }

  String localizedRole(bool isArabic) {
    if (isArabic || roleEn.trim().isEmpty) {
      return roleAr;
    }
    return roleEn;
  }

  String localizedDescription(bool isArabic) {
    if (isArabic || descriptionEn.trim().isEmpty) {
      return descriptionAr;
    }
    return descriptionEn;
  }
}

// =========================================================
// نموذج تقييم المعلم
// =========================================================

class PlaceReview {
  final int id;
  final int userId;
  final String userName;
  final double rating;
  final String comment;
  final String createdAt;

  const PlaceReview({
    required this.id,
    required this.userId,
    required this.userName,
    required this.rating,
    required this.comment,
    required this.createdAt,
  });

  factory PlaceReview.fromJson(Map<String, dynamic> json) {
    return PlaceReview(
      id: json['id'] is int
          ? json['id'] as int
          : int.tryParse(json['id']?.toString() ?? '') ?? 0,
      userId: json['user_id'] is int
          ? json['user_id'] as int
          : int.tryParse(json['user_id']?.toString() ?? '') ?? 0,
      userName: json['user_name']?.toString() ?? '',
      rating: double.tryParse(json['rating']?.toString() ?? '') ?? 0,
      comment: json['comment']?.toString() ?? '',
      createdAt: json['created_at']?.toString() ?? '',
    );
  }
}

// =========================================================
// تقييم المستخدم داخل صفحة "تقييماتي"
// =========================================================

class UserPlaceReview {
  final int id;
  final int placeId;
  final String placeName;
  final String placeNameEn;
  final String placeImage;
  final String placeCategory;
  final double rating;
  final String comment;
  final String createdAt;

  const UserPlaceReview({
    required this.id,
    required this.placeId,
    required this.placeName,
    required this.placeNameEn,
    required this.placeImage,
    required this.placeCategory,
    required this.rating,
    required this.comment,
    required this.createdAt,
  });

  factory UserPlaceReview.fromJson(Map<String, dynamic> json) {
    return UserPlaceReview(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      placeId: int.tryParse(json['place_id']?.toString() ?? '') ?? 0,
      placeName: json['place_name']?.toString() ?? '',
      placeNameEn: json['place_name_en']?.toString() ?? '',
      placeImage: json['place_image']?.toString() ?? '',
      placeCategory: json['place_category']?.toString() ?? '',
      rating: double.tryParse(json['rating']?.toString() ?? '') ?? 0,
      comment: json['comment']?.toString() ?? '',
      createdAt: json['created_at']?.toString() ?? '',
    );
  }

  String localizedPlaceName(bool isArabic) {
    if (isArabic || placeNameEn.trim().isEmpty) {
      return placeName;
    }
    return placeNameEn;
  }
}
