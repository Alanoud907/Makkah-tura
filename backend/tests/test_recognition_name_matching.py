"""Name normalisation: spelling variants of the same place match; different places and synonyms never do."""
import unittest

import test_optional_gemini as base

LOADER = base.OptionalGeminiTests('test_production_starts_with_missing_empty_or_whitespace_key')
FAKE_KEY = 'AQ.offline-fake-key_0123456789'

NINE = [
    (1, 'موفنبيك برج هاجر مكة', 'Mövenpick Hotel & Residences Hajar Tower Makkah', 'فنادق'),
    (2, 'زمزم بولمان مكة', 'Pullman ZamZam Makkah', 'فنادق'),
    (3, 'فندق ساعة مكة فيرمونت', 'Makkah Clock Royal Tower, A Fairmont Hotel', 'فنادق'),
    (4, 'سويس أوتيل المقام مكة', 'Swissôtel Al Maqam Makkah', 'فنادق'),
    (5, 'رافلز مكة بالاس', 'Raffles Makkah Palace', 'فنادق'),
    (6, 'المسجد الحرام', 'Masjid al-Haram', 'دينية'),
    (7, 'غار حراء', 'Hira Cave', 'تاريخية'),
    (8, 'جبل النور', 'Jabal Al-Nour', 'طبيعية'),
    (9, 'جبل ثور', 'Jabal Thawr', 'طبيعية'),
]
PLACES = [dict(id=i, name=ar, name_en=en, category=category, latitude=21.4, longitude=39.8)
          for i, ar, en, category in NINE]


class NameMatchingTests(unittest.TestCase):
    def setUp(self):
        self.module, *_ = LOADER.load_app(FAKE_KEY)

    def match(self, name_ar='', name_en=''):
        data = dict(is_place=True, city_assessment='makkah', confidence=0.95, name_ar=name_ar, name_en=name_en,
                    summary_ar='', summary_en='')
        block, _ = self.module.evaluate_identity(data, PLACES, [], None, None, None)
        ids = sorted(
            place['id'] for place in PLACES
            if {self.module.normal(name_ar), self.module.normal(name_en)} - {''}
            & {self.module.normal(place['name']), self.module.normal(place['name_en'])} - {''})
        return block['name_match'], ids

    def test_each_current_place_matches_only_itself_by_either_name(self):
        for place_id, name_ar, name_en, _ in NINE:
            with self.subTest(place=place_id):
                self.assertEqual(self.match(name_ar=name_ar), ('exact', [place_id]))
                self.assertEqual(self.match(name_en=name_en), ('exact', [place_id]))

    def test_spelling_variants_still_match_the_same_place(self):
        cases = [
            ('المَسْجِدُ الحَرَامُ', '', 6), ('المسجد  الحرام', '', 6), ('', 'MASJID AL-HARAM', 6),
            ('', 'Al-Masjid al-Haram', 6), ('', 'The Masjid al-Haram', 6), ('', "Masjid al Haram", 6),
            ('', 'Masjid Al‐Haram', 6),  # Unicode hyphen
            ('غار حِراء', '', 7), ('جبل النّور', '', 8), ('', 'Jabal al Nour', 8), ('', 'Jabal Al-Nour', 8),
            ('', 'Movenpick Hotel and Residences Hajar Tower Makkah', 1),
            ('', 'Swissotel Al Maqam Makkah', 4), ('سويس اوتيل المقام مكه', '', 4),
            ('رافلز مكه بالاس', '', 5), ('', 'raffles makkah palace', 5), ('جبل ثور', '', 9),
        ]
        for name_ar, name_en, place_id in cases:
            with self.subTest(ar=name_ar, en=name_en):
                self.assertEqual(self.match(name_ar, name_en), ('exact', [place_id]))

    def test_the_kaaba_is_not_the_mosque_and_synonyms_are_not_unified(self):
        for name in ('الكعبة', 'الكعبة المشرفة', 'كعبة', 'Kaaba', 'The Kaaba', 'Ka\'bah', 'Holy Kaaba', 'Kaaba Masjid al-Haram',
                     'Great Mosque of Mecca', 'Grand Mosque', 'Holy Mosque', 'المسجد الحرام والكعبة', 'بيت الله الحرام'):
            with self.subTest(name=name):
                ar = name if any('؀' <= ch <= 'ۿ' for ch in name) else ''
                self.assertEqual(self.match(ar, '' if ar else name), ('none', []))

    def test_different_places_and_partial_names_never_match(self):
        for ar, en in (('المسجد النبوي', 'Masjid an-Nabawi'), ('الحرم', 'Haram'), ('مسجد', 'Masjid'), ('جبل', 'Jabal'),
                       ('جبل عرفات', 'Jabal Arafat'), ('غار ثور', 'Thawr Cave'), ('', 'Hira'), ('', 'Cave'),
                       ('', 'Makkah'), ('مكة', ''), ('', 'Pullman'), ('', 'Fairmont Hotel'), ('', 'Al'), ('', 'The')):
            with self.subTest(ar=ar, en=en):
                self.assertEqual(self.match(ar, en), ('none', []))

    def test_ambiguous_names_are_not_resolved(self):
        twin = PLACES + [dict(id=60, name='مسجد الحرام', name_en='Haram Mosque', category='دينية', latitude=1, longitude=1),
                         dict(id=61, name='المسجد  الحرام', name_en='x', category='دينية', latitude=1, longitude=1)]
        data = dict(is_place=True, city_assessment='makkah', confidence=0.95, name_ar='المسجد الحرام', name_en='',
                    summary_ar='', summary_en='')
        block, matched = self.module.evaluate_identity(data, twin, [], None, None, None)
        self.assertEqual(block['name_match'], 'ambiguous')
        self.assertEqual(block['reasons'], ['name_ambiguous'])
        self.assertIsNone(matched)

    def test_normal_is_stable_for_empty_and_odd_input(self):
        for value in (None, '', '   ', '-', '&', '٠١٢', 'ی', 'ک'):
            self.assertIsInstance(self.module.normal(value), str)
        self.assertEqual(self.module.normal('٢٠٢٦'), self.module.normal('2026'))
        self.assertEqual(self.module.normal('Tea & Coffee'), self.module.normal('tea and coffee'))
        self.assertEqual(self.module.normal('کتاب'), self.module.normal('كتاب'))

    def test_category_comparison_is_unchanged(self):
        for category in self.module.RECOGNITION_VERIFIABLE_CATEGORIES:
            self.assertEqual(self.module.normal(category), self.module.normal(category + ' '))
        self.assertNotIn(self.module.normal('فنادق'), {self.module.normal(c) for c in self.module.RECOGNITION_VERIFIABLE_CATEGORIES})


if __name__ == '__main__':
    unittest.main()
