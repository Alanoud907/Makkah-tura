"""Hotfix copy of the reviewed limiter-key unit tests."""
import unicodedata
import unittest

import auth_rate_limit
from test_place_reviews import APP  # puts backend/ on sys.path and loads the app


class RateLimitKeyTests(unittest.TestCase):
    EMAILS = ['ali@x.com', 'alí@x.com', 'al​i@x.com', 'ALI@X.COM', ' Ali@X.com ', 'al­i@x.com',
              'áli@x.com', 'ａli@x.com']  # accent, ZWSP, case, soft hyphen, combining acute, full-width

    def test_variants_share_one_normalised_key(self):
        keys = {auth_rate_limit.normalize_email({'email': e}) for e in self.EMAILS}
        self.assertEqual(keys, {'ali@x.com'})

    def test_different_addresses_keep_different_keys(self):
        self.assertNotEqual(auth_rate_limit.normalize_email({'email': 'ali@x.com'}),
                            auth_rate_limit.normalize_email({'email': 'ali2@x.com'}))
        self.assertNotEqual(auth_rate_limit.normalize_email({'email': 'ali@x.com'}),
                            auth_rate_limit.normalize_email({'email': 'ali@y.com'}))

    def test_non_string_and_empty_inputs(self):
        for payload in (None, [], {}, {'email': None}, {'email': 5}, {'email': ''}, {'email': '  ​ '}):
            self.assertIsNone(auth_rate_limit.normalize_email(payload))

    def test_collation_ignorable_characters_share_the_key(self):
        # QA مستقل: MariaDB utf8mb4_unicode_ci يعدّ هذه مطابقة (محارف تحكم C1، أرقام هندية، علامات مركبة/محيطة).
        variants = ['ali@x.com', 'a\x7fli@x.com', 'a\x80li@x.com', 'a\x85li@x.com', 'a\x9fli@x.com',
                    'a〮li@x.com', 'aးli@x.com', 'a⃝li@x.com', 'al​i@x.com']
        self.assertEqual({auth_rate_limit.normalize_email({'email': e}) for e in variants}, {'ali@x.com'})
        self.assertEqual(auth_rate_limit.normalize_email({'email': 'ali١@x.com'}),
                         auth_rate_limit.normalize_email({'email': 'ali1@x.com'}))  # رقم هندي ١ = 1
        self.assertEqual(auth_rate_limit.normalize_email({'email': 'ali۲@x.com'}), 'ali2@x.com')

    def test_oversize_input_is_bounded_and_shares_one_bucket(self):
        # انحدار F5: ﷺ (U+FDFA) يتمدد 18 ضعفًا في NFKD؛ جسم 11.7MB كان يكلّف ~13ث و>1GB قبل الاقتطاع.
        import time
        started = time.perf_counter()
        huge = auth_rate_limit.normalize_email({'email': 'ﷺ' * 1_500_000})
        padded = auth_rate_limit.normalize_email({'email': 'ali@x.com' + '​' * 5000})
        elapsed = time.perf_counter() - started
        self.assertLess(elapsed, 1.0, f'oversize e-mail normalisation took {elapsed:.2f}s')
        self.assertEqual(huge, padded)  # كل المفرط الطول يشارك سلة واحدة لا يهرب منها بحشو حروف مُهمَلة
        self.assertNotEqual(huge, 'ali@x.com')
        # أطول بريد معقول (حد العمود 150) ما زال يُطبَّع عاديًا
        self.assertEqual(auth_rate_limit.normalize_email({'email': 'A' * 100 + '@X.com'}), 'a' * 100 + '@x.com')
        # أقصى مدخل مسموح بعد التمدد محدود الحجم (لا يتجاوز 1024 × 18 حرفًا)
        self.assertLessEqual(len(auth_rate_limit.canonical_email('ﷺ' * auth_rate_limit.MAX_EMAIL_INPUT)), 320 * 18 * 4)

    def test_characters_the_collation_equates_with_ascii_sequences_share_the_key(self):
        # œ=oe وʦ=ts وʣ=dz والأرقام المحاطة 10..20 (مولَّدة من مسح MariaDB؛ انظر test_phase1_mariadb_security).
        variants = ['joe10@x.com', 'j\u0153' + '10@x.com', 'jo' + 'e\u277f@x.com', 'J\u0152\u24fe@x.com']
        self.assertEqual({auth_rate_limit.normalize_email({'email': e}) for e in variants}, {'joe10@x.com'})
        self.assertEqual(auth_rate_limit.normalize_email({'email': 'aʦb@x.com'}), 'atsb@x.com')
        self.assertEqual(auth_rate_limit.normalize_email({'email': 'aʣb@x.com'}), 'adzb@x.com')

    def test_supplementary_plane_characters_share_one_key(self):
        # utf8mb4_unicode_ci يساوي كل محرف فوق U+FFFF بغيره (إيموجي وغيره): المهاجم لا يولّد مفاتيح جديدة بتبديلها.
        keys = {auth_rate_limit.normalize_email({'email': f'sp{c}@x.com'}) for c in ('\U0001F600', '\U0001F601', '\U00010348')}
        self.assertEqual(len(keys), 1)

    def test_lone_surrogate_in_email_is_a_normal_key_not_a_crash(self):
        key = auth_rate_limit.normalize_email({'email': 'a\ud800b@x.com'})
        self.assertIsInstance(key, str)
        import hashlib
        hashlib.sha256(key.encode('utf-8', 'surrogatepass')).hexdigest()  # كما يفعل المحدِّد: لا استثناء

    def test_caps_are_unchanged(self):
        self.assertEqual(auth_rate_limit.PROTECTED['forgot_password'], ('FORGOT', 3, 900))
        self.assertEqual(auth_rate_limit.PROTECTED['login'], ('LOGIN', 10, 600))
        self.assertEqual((auth_rate_limit.GLOBAL_LIMIT, auth_rate_limit.GLOBAL_WINDOW), (120, 60))


if __name__ == '__main__':
    unittest.main()
