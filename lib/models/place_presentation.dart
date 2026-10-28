// Shared presentation rules for place categories.
//
// Database values stay stable in Arabic. Screens use the returned translation
// key to render the label in the active locale.
String? placeCategoryTranslationKey(String category) {
  switch (category.trim()) {
    case 'الكل':
      return 'category_all';
    case 'دينية':
      return 'category_religious';
    case 'تاريخية':
      return 'category_historical';
    case 'طبيعية':
      return 'category_natural';
    case 'تراثية':
      return 'category_heritage';
    case 'معمارية':
      return 'category_architectural';
    case 'فنادق':
      return 'category_hotels';
    default:
      return null;
  }
}
