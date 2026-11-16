"""Phase 1 security/privacy on a REAL, isolated MariaDB (real SQL, real Flask routes).

Runs only when the isolated local test database exists (never makkah_tura / production):
  MAKKAH_W11_SOCKET=/tmp/mkp1.sock  MAKKAH_W11_TEST_DB=makkah_tura_w11_test
Synthetic users use <name>-<tag>@phase1.example.com (NOT .invalid, which the public review query
hides on purpose) plus one dedicated .invalid account to prove that exclusion. All rows created
here (users -> reviews, password resets, suggestions via FK cascade; created places) are removed
in tearDownClass. The mailer is patched: no SMTP, no network, no Gemini.

Already covered by test_week11_mariadb_integration.py and therefore not repeated here:
suggestion happy-path lifecycle (create -> pending hidden from /places -> admin approve -> visible),
duplicate/already-exists, 401 without token on POST /suggestions, 403 for a normal user on
GET /admin/suggestions, reject requires a reason + CHECK constraint, approve twice -> 409, photo storage.
"""
import os
import secrets
import socket
import unittest
from unittest.mock import Mock, patch

import mysql.connector

from test_place_reviews import APP

SOCKET = os.getenv('MAKKAH_W11_SOCKET', '/Applications/XAMPP/xamppfiles/var/mysql/mysql.sock')
DB = os.getenv('MAKKAH_W11_TEST_DB', 'makkah_tura_w11_test')
assert DB not in ('makkah_tura', 'makkah_tura_db', 'makkah_tura_staging'), 'refusing a non-test database'

ALLOWED_REVIEW_KEYS = {'id', 'rating', 'comment', 'created_at'}
FORBIDDEN_KEYS = {'user_id', 'user_name', 'name', 'email', 'user_email', 'password', 'password_hash', 'role'}
PLACE_ID = 6  # an existing seeded landmark; only synthetic review rows are added to it and then removed


def connect():
    return mysql.connector.connect(unix_socket=SOCKET, user='root', database=DB)


def available():
    try:
        c = connect()
        cur = c.cursor()
        cur.execute("SELECT COUNT(*) FROM information_schema.tables WHERE table_schema=%s "
                    "AND table_name IN ('place_suggestions','place_reviews','password_resets')", (DB,))
        ok = cur.fetchone()[0] == 3
        c.close()
        return ok
    except Exception:
        return False


def all_keys(node):
    if isinstance(node, dict):
        for key, value in node.items():
            yield key
            yield from all_keys(value)
    elif isinstance(node, list):
        for item in node:
            yield from all_keys(item)


def query(sql, params=()):
    c = connect()
    try:
        cur = c.cursor(dictionary=True)
        cur.execute(sql, params)
        return cur.fetchall()
    finally:
        c.close()


@unittest.skipUnless(os.path.exists(SOCKET) and available(), 'isolated MariaDB test database not available')
class Phase1MariaDBSecurityTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tag = secrets.token_hex(3)
        cls.users, cls.emails = {}, {}
        c = connect()
        cur = c.cursor()
        spec = (('a', 'user', 'example.com'), ('b', 'user', 'example.com'), ('admin', 'admin', 'example.com'),
                ('victim', 'user', 'example.com'), ('padded', ' Admin ', 'example.com'),
                ('hidden', 'user', 'invalid'))
        for key, role, tld in spec:
            email = f'{key}{cls.tag}@phase1.{tld}'
            cur.execute("INSERT INTO users (name, email, password_hash, user_type, role) VALUES (%s,%s,%s,%s,%s)",
                        (f'مراجع-{key}-{cls.tag}', email, 'not-a-real-hash', 'visitor', role))
            cls.users[key], cls.emails[key] = cur.lastrowid, email
        c.commit()
        c.close()
        cls.baseline = cls._summary()

    @classmethod
    def _summary(cls):
        row = query("SELECT COALESCE(ROUND(AVG(pr.rating),2),0) AS a, COUNT(*) AS n FROM place_reviews pr "
                    "JOIN users u ON u.id = pr.user_id WHERE pr.place_id = %s "
                    "AND SUBSTR(LOWER(COALESCE(u.email,'')),-8) <> '.invalid'", (PLACE_ID,))[0]
        return float(row['a']), int(row['n'])

    @classmethod
    def tearDownClass(cls):
        c = connect()
        cur = c.cursor()
        ids = list(cls.users.values())
        marks = ','.join(['%s'] * len(ids))
        cur.execute(f"SELECT approved_place_id FROM place_suggestions WHERE user_id IN ({marks}) "
                    "AND approved_place_id IS NOT NULL", ids)
        for (pid,) in cur.fetchall():
            cur.execute('DELETE FROM places WHERE id = %s', (pid,))
        cur.execute(f"DELETE FROM users WHERE id IN ({marks})", ids)  # cascades reviews, resets, suggestions
        c.commit()
        c.close()

    def setUp(self):
        for guard in (patch.object(APP, 'get_db_connection', connect),
                      patch.object(socket.socket, 'connect_ex', side_effect=AssertionError('Network forbidden')),
                      patch.dict(APP.app.config, {'TESTING': True, 'AUTH_RATE_LIMIT_TEST_SKIP': True})):
            guard.start()
            self.addCleanup(guard.stop)
        APP.app.config['SUGGESTION_LIMITER'].entries.clear()
        ids = list(self.users.values())
        c = connect()
        cur = c.cursor()
        cur.execute(f"DELETE FROM place_reviews WHERE user_id IN ({','.join(['%s'] * len(ids))})", ids)
        c.commit()
        c.close()
        self.client = APP.app.test_client()

    def auth(self, key):
        return {'Authorization': 'Bearer ' + APP._create_auth_token(self.users[key])}

    def rows(self, key):
        return query('SELECT id, rating, comment FROM place_reviews WHERE user_id = %s AND place_id = %s',
                     (self.users[key], PLACE_ID))

    # ----- review privacy with real SQL ------------------------------------
    def assert_public_shape(self, response):
        self.assertEqual(response.status_code, 200, response.get_data(as_text=True))
        payload = response.get_json()
        for item in payload['reviews'] + ([payload['user_review']] if payload['user_review'] else []):
            self.assertEqual(set(item), ALLOWED_REVIEW_KEYS)
        self.assertFalse(FORBIDDEN_KEYS & set(all_keys(payload)))
        body = response.get_data(as_text=True)
        for key in self.users:
            self.assertNotIn(f'مراجع-{key}-{self.tag}', body)
            self.assertNotIn(self.emails[key], body)
        self.assertNotIn('phase1', body)
        self.assertEqual(response.headers.get('Cache-Control'), 'private, no-store')
        self.assertIn('Authorization', response.headers.get('Vary', ''))
        return payload

    def post(self, key, **body):
        return self.client.post(f'/places/{PLACE_ID}/reviews', headers=self.auth(key), json=body)

    def test_reviews_leak_no_identity_and_summary_is_exact(self):
        base_avg, base_count = self.baseline
        self.assertEqual(self.post('a', rating=5, comment='ممتاز').status_code, 200)
        self.assertEqual(self.post('b', rating=2, comment='عادي', user_id=self.users['a'],
                                   user_name='منتحل', email=self.emails['a']).status_code, 200)
        self.assertEqual([r['rating'] for r in self.rows('b')], [2])  # forged identity ignored
        self.assertEqual(len(self.rows('a')), 1)
        hidden = self.post('hidden', rating=1, comment='حساب .invalid')
        self.assertEqual(hidden.status_code, 200)

        expected_count = base_count + 2  # the .invalid review is not counted
        expected_avg = round((base_avg * base_count + 5 + 2) / expected_count, 2)
        anonymous = self.assert_public_shape(self.client.get(f'/places/{PLACE_ID}/reviews'))
        self.assertIsNone(anonymous['user_review'])
        self.assertEqual((anonymous['review_count'], anonymous['rating']), (expected_count, expected_avg))
        self.assertNotIn('حساب .invalid', {r['comment'] for r in anonymous['reviews']})
        self.assertIn('ممتاز', {r['comment'] for r in anonymous['reviews']})

        as_a = self.assert_public_shape(self.client.get(f'/places/{PLACE_ID}/reviews', headers=self.auth('a')))
        self.assertEqual((as_a['user_review']['rating'], as_a['user_review']['comment']), (5.0, 'ممتاز'))
        self.assertEqual(as_a['user_review']['id'], self.rows('a')[0]['id'])
        self.assertEqual((as_a['review_count'], as_a['rating']), (expected_count, expected_avg))

        as_hidden = self.assert_public_shape(self.client.get(f'/places/{PLACE_ID}/reviews', headers=self.auth('hidden')))
        self.assertEqual(as_hidden['user_review']['comment'], 'حساب .invalid')
        self.assertIn('حساب .invalid', {r['comment'] for r in as_hidden['reviews']})
        self.assertEqual(as_hidden['review_count'], expected_count)  # still not counted
        garbage = self.assert_public_shape(self.client.get(f'/places/{PLACE_ID}/reviews',
                                                           headers={'Authorization': 'Bearer garbage'}))
        self.assertIsNone(garbage['user_review'])

    def test_upsert_keeps_one_row_and_stores_integer(self):
        for value, expected in ((4.0, 4), (3, 3), (5.0, 5)):
            response = self.post('a', rating=value, comment='تحديث')
            self.assertEqual(response.status_code, 200, response.get_json())
            self.assertEqual(response.get_json()['user_review']['rating'], float(expected))
            rows = self.rows('a')
            self.assertEqual(len(rows), 1)
            self.assertEqual(rows[0]['rating'], expected)
            self.assertIsInstance(rows[0]['rating'], int)
        self.assertEqual(self._summary()[1], self.baseline[1] + 1)

    def test_invalid_review_input_is_rejected_without_touching_the_database(self):
        self.assertEqual(self.post('a', rating=4, comment='أصلي').status_code, 200)
        before = self.rows('a')
        for body in ({'rating': True}, {'rating': False}, {'rating': '4'}, {'rating': 4.5}, {'rating': 0}, {'rating': 6},
                     {'rating': []}, {'rating': {}}, {'rating': None}, {'comment': 'بلا تقييم'},
                     {'rating': 3, 'comment': 12}, {'rating': 3, 'comment': ['x']}, {'rating': 3, 'comment': 'x' * 1001}):
            with self.subTest(body=body):
                self.assertEqual(self.client.post(f'/places/{PLACE_ID}/reviews', headers=self.auth('a'),
                                                  json=body).status_code, 400)
        for raw in ('[1]', '"4"', 'null', '{"rating": NaN}', '{"rating": Infinity}', '{bad'):
            with self.subTest(raw=raw):
                self.assertEqual(self.client.post(f'/places/{PLACE_ID}/reviews', headers=self.auth('a'), data=raw,
                                                  content_type='application/json').status_code, 400)
        self.assertEqual(self.rows('a'), before)

    # ----- the S-01 collation fact and the forgot-password fix -------------
    def test_database_collation_treats_accented_and_cased_email_as_the_same_row(self):
        stored = self.emails['victim']
        variants = {'upper': stored.upper(), 'accent-local': stored.replace('victim', 'víctim'),
                    'accent-domain': stored.replace('example', 'exámple'),
                    'zero-width': stored.replace('victim', 'vic\u200btim')}
        for label, typed in variants.items():
            with self.subTest(variant=label):
                self.assertNotEqual(typed, stored)
                rows = query('SELECT id, email FROM users WHERE email = %s', (typed,))
                # case, accents and zero-width characters collapse onto the stored row (the cause of S-01)
                self.assertEqual([r['id'] for r in rows], [self.users['victim']])
                self.assertEqual(rows[0]['email'], stored)

    def test_rate_limit_key_covers_every_character_the_collation_equates(self):
        """QA مستقل: كل محرف تساويه utf8mb4_unicode_ci بحرف/رقم ASCII (أو تتجاهله) يجب أن يطبّعه
        auth_rate_limit.canonical_email إلى النتيجة نفسها، وإلا تجاوز المهاجم حد المعدل لكل بريد."""
        import auth_rate_limit
        alpha = 'abcdefghijklmnopqrstuvwxyz0123456789@.-_+'
        conn = connect()
        try:
            cur = conn.cursor()
            cur.execute("CREATE TEMPORARY TABLE t_collation (cp INT, c VARCHAR(8) CHARACTER SET utf8mb4 "
                        "COLLATE utf8mb4_unicode_ci)")
            rows = [(cp, chr(cp)) for cp in range(0x20, 0x30000) if not 0xD800 <= cp < 0xE000]
            for start in range(0, len(rows), 5000):
                cur.executemany("INSERT INTO t_collation VALUES (%s, %s)", rows[start:start + 5000])
            equal_to, ignorable = {}, set()
            for letter in alpha:
                cur.execute("SELECT cp FROM t_collation WHERE c = %s", (letter,))
                for (cp,) in cur.fetchall():
                    equal_to.setdefault(cp, set()).add(letter)
            cur.execute("SELECT cp FROM t_collation WHERE c = ''")
            ignorable = {cp for (cp,) in cur.fetchall()}
        finally:
            conn.close()
        missed = [(hex(cp), letters) for cp, letters in equal_to.items() if chr(cp) not in alpha
                  for letter in letters if auth_rate_limit.canonical_email(chr(cp)) != letter]
        left_over = [hex(cp) for cp in ignorable if auth_rate_limit.canonical_email(chr(cp)) != '']
        self.assertEqual(missed, [], 'characters equal to ASCII in MariaDB that the limiter would count separately')
        self.assertEqual(left_over, [], 'characters MariaDB ignores that the limiter key keeps')

        # (2) محرف واحد يساويه التجميع بتسلسل من حرفين ASCII (œ=oe، ʦ=ts، ❿=10…) و(3) المستوى التكميلي كله.
        import itertools
        conn = connect()
        try:
            cur = conn.cursor()
            cur.execute("CREATE TEMPORARY TABLE t_bmp (cp INT, c VARCHAR(8) CHARACTER SET utf8mb4 "
                        "COLLATE utf8mb4_unicode_ci)")
            bmp = [(cp, chr(cp)) for cp in range(0x80, 0x10000) if not 0xD800 <= cp < 0xE000]
            for start in range(0, len(bmp), 5000):
                cur.executemany("INSERT INTO t_bmp VALUES (%s, %s)", bmp[start:start + 5000])
            pair_misses = []
            for first, second in itertools.product('abcdefghijklmnopqrstuvwxyz0123456789', repeat=2):
                sequence = first + second
                cur.execute("SELECT cp FROM t_bmp WHERE c = %s", (sequence,))
                pair_misses += [(hex(cp), sequence) for (cp,) in cur.fetchall()
                                if auth_rate_limit.canonical_email(chr(cp)) != sequence]
            cur.execute("SELECT 1 FROM DUAL WHERE CONVERT(%s USING utf8mb4) COLLATE utf8mb4_unicode_ci = "
                        "CONVERT(%s USING utf8mb4) COLLATE utf8mb4_unicode_ci", ('\U0001F600', '\U00010348'))
            db_equates_supplementary = cur.fetchone() is not None
        finally:
            conn.close()
        self.assertEqual(pair_misses, [], 'single characters equal to a two-character ASCII sequence in MariaDB')
        self.assertTrue(db_equates_supplementary, 'premise changed: supplementary characters are no longer all equal')
        self.assertEqual(auth_rate_limit.canonical_email('a\U0001F600'), auth_rate_limit.canonical_email('a\U00010348'))

    def forgot(self, typed):
        return self.client.post('/forgot-password', json={'email': typed})

    def test_forgot_password_mails_the_stored_address_not_the_typed_variant(self):
        stored = self.emails['victim']
        variants = (stored.replace('victim', 'víctim').replace('example', 'exámple').upper(),
                    stored.replace('victim', 'vic\u200btim'))
        for typed in variants:
            with self.subTest(typed=typed):
                self.assertNotEqual(typed.lower(), stored)
                mailer = Mock()
                with patch.object(APP, '_send_password_reset_email', mailer), patch.object(APP, 'SMTP_HOST', 'smtp.invalid'), \
                        patch.object(APP, 'SMTP_USERNAME', 'u'), patch.object(APP, 'SMTP_PASSWORD', 'p'), \
                        patch.object(APP, 'SMTP_FROM', 'noreply@invalid'):
                    response = self.forgot(typed)
                self.assertEqual(response.status_code, 200, response.get_json())
                mailer.assert_called_once()
                self.assertEqual(mailer.call_args[0][0], stored)
                self.assertEqual(len(mailer.call_args[0][1]), 6)
                resets = query('SELECT user_id FROM password_resets WHERE user_id = %s', (self.users['victim'],))
                self.assertEqual(len(resets), 1)  # the previous request is replaced, never duplicated

    def test_forgot_password_unknown_address_and_missing_smtp_do_not_leak(self):
        mailer = Mock()
        with patch.object(APP, '_send_password_reset_email', mailer):
            unknown = self.forgot(f'nobody{self.tag}@phase1.example.com')
            self.assertEqual((unknown.status_code, unknown.get_json()['success']), (200, True))
            mailer.assert_not_called()
            with patch.object(APP, 'SMTP_HOST', ''):
                missing = self.forgot(self.emails['victim'])
            self.assertEqual(missing.status_code, 500)
            self.assertEqual(missing.get_json()['error'], APP.SERVER_ERROR)
            self.assertNotIn('.env', missing.get_data(as_text=True))
            self.assertNotIn('SMTP', missing.get_data(as_text=True))
            mailer.assert_not_called()

    # ----- RBAC / IDOR on real data ---------------------------------------
    def role_of(self, key):
        return query('SELECT role FROM users WHERE id = %s', (self.users[key],))[0]['role']

    def test_user_cannot_promote_self_or_edit_others_and_padded_role_is_admin(self):
        response = self.client.put(f"/users/{self.users['a']}", headers=self.auth('a'),
                                   json={'role': 'admin', 'name': f"مراجع-a-{self.tag}"})
        self.assertEqual(response.status_code, 200, response.get_json())
        self.assertEqual(self.role_of('a'), 'user')
        before = query('SELECT name, email FROM users WHERE id = %s', (self.users['b'],))
        self.assertEqual(self.client.put(f"/users/{self.users['b']}", headers=self.auth('a'),
                                         json={'name': 'اختراق'}).status_code, 403)
        self.assertEqual(query('SELECT name, email FROM users WHERE id = %s', (self.users['b'],)), before)
        for url in ('/admin/users', '/admin/dashboard', '/admin/reviews', '/admin/suggestions', '/admin/places'):
            self.assertEqual(self.client.get(url, headers=self.auth('a')).status_code, 403, url)
            self.assertEqual(self.client.get(url).status_code, 401, url)
            self.assertEqual(self.client.get(url, headers=self.auth('padded')).status_code, 200, url)  # ' Admin ' (F8)
        self.assertEqual(self.client.get(f"/users/{self.users['b']}/reviews", headers=self.auth('a')).status_code, 403)
        self.assertEqual(self.client.get(f"/users/{self.users['b']}/favorites", headers=self.auth('a')).status_code, 403)
        self.assertEqual(self.client.patch(f"/admin/users/{self.users['a']}/role", headers=self.auth('a'),
                                           json={'role': 'admin'}).status_code, 403)
        self.assertEqual(self.role_of('a'), 'user')

    # ----- suggestions: authorization and validation (extends the week-11 test) ----
    def suggest(self, key='a', **overrides):
        body = dict(name=f'سوق اختبار الأمان {self.tag}', category_key='markets',
                    description='اقتراح اصطناعي لاختبار الصلاحيات فقط.', latitude=21.4210, longitude=39.8250)
        body.update(overrides)
        return self.client.post('/suggestions', json=body, headers=self.auth(key))

    def suggestion_count(self):
        return query('SELECT COUNT(*) AS n FROM place_suggestions WHERE user_id IN (%s,%s,%s)',
                     (self.users['a'], self.users['b'], self.users['admin']))[0]['n']

    def test_normal_user_cannot_decide_and_anonymous_is_unauthorised(self):
        created = self.suggest('a')
        self.assertEqual(created.status_code, 201, created.get_json())
        sid = created.get_json()['suggestion']['id']
        names = {p['name'] for p in self.client.get('/places').get_json()['places']}
        self.assertNotIn(f'سوق اختبار الأمان {self.tag}', names)  # pending is never public
        for key in ('a', 'b'):
            self.assertEqual(self.client.post(f'/admin/suggestions/{sid}/approve', json={}, headers=self.auth(key)).status_code, 403)
            self.assertEqual(self.client.post(f'/admin/suggestions/{sid}/reject', json={'reason': 'x'}, headers=self.auth(key)).status_code, 403)
        self.assertEqual(self.client.post(f'/admin/suggestions/{sid}/approve', json={}).status_code, 401)
        self.assertEqual(self.client.post(f'/admin/suggestions/{sid}/reject', json={'reason': 'x'}).status_code, 401)
        self.assertEqual(self.client.get('/admin/suggestions').status_code, 401)
        self.assertEqual(query('SELECT status FROM place_suggestions WHERE id = %s', (sid,))[0]['status'], 'pending')

    def test_decision_is_final_and_reject_needs_a_reason(self):
        sid = self.suggest('a', name=f'سوق مرفوض للأمان {self.tag}', latitude=21.4300, longitude=39.8300).get_json()['suggestion']['id']
        self.assertEqual(self.client.post(f'/admin/suggestions/{sid}/reject', json={'reason': '  '}, headers=self.auth('admin')).status_code, 400)
        self.assertEqual(self.client.post(f'/admin/suggestions/{sid}/reject', json={'reason': 'لا مصدر'}, headers=self.auth('admin')).status_code, 200)
        self.assertEqual(self.client.post(f'/admin/suggestions/{sid}/reject', json={'reason': 'مرة ثانية'}, headers=self.auth('admin')).status_code, 409)
        self.assertEqual(self.client.post(f'/admin/suggestions/{sid}/approve', json={}, headers=self.auth('admin')).status_code, 409)
        row = query('SELECT status, decision_reason, approved_place_id FROM place_suggestions WHERE id = %s', (sid,))[0]
        self.assertEqual((row['status'], row['decision_reason'], row['approved_place_id']), ('rejected', 'لا مصدر', None))

    def test_invalid_suggestion_input_is_rejected_and_creates_nothing(self):
        before = self.suggestion_count()
        cases = [({'name': 'ا'}, 'invalid_name'),
                 ({'name': ''}, 'invalid_name'),
                 ({'description': 'قصير'}, 'invalid_description'),
                 ({'latitude': 91}, 'invalid_location'),
                 ({'latitude': -91}, 'invalid_location'),
                 ({'longitude': 181}, 'invalid_location'),
                 ({'longitude': -181}, 'invalid_location'),
                 ({'latitude': 'abc'}, 'invalid_location'),
                 ({'latitude': None, 'longitude': None}, 'invalid_location'),
                 ({'latitude': 40.0, 'longitude': 10.0}, 'outside_scope'),
                 ({'category_key': 'hotels'}, 'invalid_category'),
                 ({'category_key': 'no_such_category'}, 'invalid_category'),
                 ({'category_key': ''}, 'invalid_category'),
                 ({'source_url': 'javascript:alert(1)'}, 'invalid_source_url')]
        for override, code in cases:
            with self.subTest(override=override):
                response = self.suggest('b', **override)
                self.assertEqual(response.status_code, 400, response.get_json())
                self.assertEqual(response.get_json()['error_code'], code)
        self.assertEqual(self.suggestion_count(), before)


if __name__ == '__main__':
    unittest.main()
