// ============================================================================
// الملف: heritage_model.dart
// الوظيفة: نماذج تصنيفات وعناصر التراث القادمة من Backend.
// الأقسام/المسؤوليات الرئيسية:
// - HeritageCategory
// - HeritageItem
// - تحويل JSON والنصوص المترجمة
// ============================================================================
class HeritageCategory {
  final int id;

  final String nameAr;
  final String nameEn;

  final String descriptionAr;
  final String descriptionEn;

  final String icon;

  HeritageCategory({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.descriptionAr,
    required this.descriptionEn,
    required this.icon,
  });

  factory HeritageCategory.fromJson(Map<String, dynamic> json) {
    return HeritageCategory(
      id: json['id'] is int
          ? json['id']
          : int.tryParse(json['id'].toString()) ?? 0,

      nameAr: json['name_ar']?.toString() ?? '',

      nameEn: json['name_en']?.toString() ?? '',

      descriptionAr: json['description_ar']?.toString() ?? '',

      descriptionEn: json['description_en']?.toString() ?? '',

      icon: json['icon']?.toString() ?? '',
    );
  }

  String localizedName(bool isArabic) {
    return isArabic || nameEn.isEmpty ? nameAr : nameEn;
  }

  String localizedDescription(bool isArabic) {
    return isArabic || descriptionEn.isEmpty ? descriptionAr : descriptionEn;
  }
}

class HeritageItem {
  final int id;
  final int categoryId;

  final String titleAr;
  final String titleEn;

  final String subtitleAr;
  final String subtitleEn;

  final String descriptionAr;
  final String descriptionEn;

  final String materialsAr;
  final String materialsEn;

  final String toolsAr;
  final String toolsEn;

  final String stepsAr;
  final String stepsEn;

  final String image;

  final String sourceName;
  final String sourceUrl;

  HeritageItem({
    required this.id,
    required this.categoryId,
    required this.titleAr,
    required this.titleEn,
    required this.subtitleAr,
    required this.subtitleEn,
    required this.descriptionAr,
    required this.descriptionEn,
    required this.materialsAr,
    required this.materialsEn,
    required this.toolsAr,
    required this.toolsEn,
    required this.stepsAr,
    required this.stepsEn,
    required this.image,
    required this.sourceName,
    required this.sourceUrl,
  });

  factory HeritageItem.fromJson(Map<String, dynamic> json) {
    return HeritageItem(
      id: json['id'] is int
          ? json['id']
          : int.tryParse(json['id'].toString()) ?? 0,

      categoryId: int.tryParse(json['category_id'].toString()) ?? 0,

      titleAr: json['title_ar']?.toString() ?? '',

      titleEn: json['title_en']?.toString() ?? '',

      subtitleAr: json['subtitle_ar']?.toString() ?? '',

      subtitleEn: json['subtitle_en']?.toString() ?? '',

      descriptionAr: json['description_ar']?.toString() ?? '',

      descriptionEn: json['description_en']?.toString() ?? '',

      materialsAr: json['materials_ar']?.toString() ?? '',

      materialsEn: json['materials_en']?.toString() ?? '',

      toolsAr: json['tools_ar']?.toString() ?? '',

      toolsEn: json['tools_en']?.toString() ?? '',

      stepsAr: json['steps_ar']?.toString() ?? '',

      stepsEn: json['steps_en']?.toString() ?? '',

      image: json['image']?.toString() ?? '',

      sourceName: json['source_name']?.toString() ?? '',

      sourceUrl: json['source_url']?.toString() ?? '',
    );
  }

  String localizedTitle(bool isArabic) {
    return isArabic || titleEn.isEmpty ? titleAr : titleEn;
  }

  String localizedSubtitle(bool isArabic) {
    return isArabic || subtitleEn.isEmpty ? subtitleAr : subtitleEn;
  }

  String localizedDescription(bool isArabic) {
    return isArabic || descriptionEn.isEmpty ? descriptionAr : descriptionEn;
  }

  String localizedMaterials(bool isArabic) {
    return isArabic || materialsEn.isEmpty ? materialsAr : materialsEn;
  }

  String localizedTools(bool isArabic) {
    return isArabic || toolsEn.isEmpty ? toolsAr : toolsEn;
  }

  String localizedSteps(bool isArabic) {
    return isArabic || stepsEn.isEmpty ? stepsAr : stepsEn;
  }
}
