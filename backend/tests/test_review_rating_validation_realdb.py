"""Strict rating/body validation on a REAL, isolated MariaDB (real SQL, real Flask routes).

Runs only against the isolated test database (never makkah_tura / production). Synthetic users are removed in tearDownClass."""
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
class ReviewRatingValidationRealDBTests(unittest.TestCase):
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

    # ---- documented boundary matrix (raw JSON bodies, real SQL) -----------------------------------
    # Decision (owner question): numeric STRINGS ("4", "4.0", " 4 ", "٤") are rejected with 400. Production used to accept
    # them through float(); no known client sends strings (Flutter sends 1.0..5.0, the site sends Number(rating)), the
    # column is tinyint unsigned (integers only), and silent coercion is the class of bug being closed.
    # Whole-number floats (4.0, 5.0, 1e0) ARE accepted and stored as integers: Dart jsonEncode(4.0) -> 4.0.
    ACCEPTED = (('1', 1), ('5', 5), ('3', 3), ('4.0', 4), ('5.0', 5), ('1.0', 1), ('1e0', 1), ('4.0e0', 4), ('5.000', 5),
                ('2.9999999999999999999', 3))  # parses to the float 3.0
    REJECTED = ('0', '6', '-1', '-0.0', '0.999', '5.0001', '4.5', '1e400', '-1e400', '1e-400', 'NaN', 'Infinity',
                '-Infinity', 'null', 'true', 'false', '"4"', '"4.0"', '" 4 "', '"٤"', '""', '"abc"', '[]', '[4]', '{}',
                '{"a": 4}', '9' * 400, '-' + '9' * 400)

    def raw(self, text, key='a', content_type='application/json'):
        return self.client.post(f'/places/{PLACE_ID}/reviews', headers=self.auth(key), data=text, content_type=content_type)

    def test_boundary_matrix_accepts_only_whole_numbers_one_to_five(self):
        for literal, expected in self.ACCEPTED:
            with self.subTest(accepted=literal):
                response = self.raw('{"rating": %s, "comment": "ok"}' % literal)
                self.assertEqual(response.status_code, 200, (literal, response.get_data(as_text=True)))
                rows = self.rows('a')
                self.assertEqual((len(rows), rows[0]['rating']), (1, expected))
                self.assertIsInstance(rows[0]['rating'], int)
                self.assert_public_shape(self.client.get(f'/places/{PLACE_ID}/reviews', headers=self.auth('a')))
        self.assertEqual(self.raw('{"rating": 2}').status_code, 200)
        before = self.rows('a')
        for literal in self.REJECTED:
            with self.subTest(rejected=literal[:20]):
                response = self.raw('{"rating": %s}' % literal)
                self.assertEqual(response.status_code, 400, literal[:20])
                body = response.get_json()
                self.assertFalse(body['success'])
                self.assertIn(body['error'], ('بيانات التقييم غير صحيحة', 'التقييم يجب أن يكون من 1 إلى 5',
                                                'التقييم يجب أن يكون رقمًا صحيحًا من 1 إلى 5'))
        self.assertEqual(self.rows('a'), before)  # nothing written by any rejected request

    def test_boundary_matrix_bodies_and_comments(self):
        self.assertEqual(self.raw('{"rating": 4, "comment": "ok"}').status_code, 200)
        before = self.rows('a')
        for text in ('', '[]', '[{"rating": 4}]', '4', '"4"', 'null', 'true', '{', '{"rating": 4,}', '\x00',
                     '{"rating": 4}' + ' ' * 10 + 'garbage'):
            with self.subTest(body=text[:20]):
                self.assertEqual(self.raw(text).status_code, 400)
        self.assertEqual(self.raw('{"rating": 4}', content_type='text/plain').status_code, 400)  # not treated as JSON
        self.assertEqual(self.client.post(f'/places/{PLACE_ID}/reviews', headers=self.auth('a')).status_code, 400)
        for comment in ('12', '[]', '{}', 'true', '1.5'):
            with self.subTest(bad_comment=comment):
                self.assertEqual(self.raw('{"rating": 4, "comment": %s}' % comment).status_code, 400)
        self.assertEqual(self.raw('{"rating": 4, "comment": "%s"}' % ('x' * 1001)).status_code, 400)
        self.assertEqual(self.rows('a'), before)
        for comment in ('null', '""', '"   "', '"%s"' % ('x' * 1000), '"😀 مكان رائع"', '"\u0627"'):
            with self.subTest(good_comment=comment[:12]):
                self.assertEqual(self.raw('{"rating": 4, "comment": %s}' % comment).status_code, 200)
        # forged identity / extra fields are ignored; duplicate keys: the last one wins (documented json behaviour)
        response = self.raw('{"rating": 1, "rating": 5, "user_id": %d, "user_name": "منتحل", "role": "admin"}' % self.users['b'])
        self.assertEqual(response.status_code, 200)
        self.assertEqual([r['rating'] for r in self.rows('a')], [5])
        self.assertEqual(self.rows('b'), [])
        self.assert_public_shape(response)

    def test_unauthenticated_and_unknown_place_keep_their_status_codes(self):
        self.assertEqual(self.client.post(f'/places/{PLACE_ID}/reviews', json={'rating': 5}).status_code, 401)
        self.assertEqual(self.client.post(f'/places/{PLACE_ID}/reviews', json={'rating': 99}).status_code, 401)  # auth first
        self.assertEqual(self.client.post('/places/999999/reviews', headers=self.auth('a'), json={'rating': 5}).status_code, 404)

    # ---- failure paths that used to answer 500 ---------------------------------------------------------
    def test_lone_surrogate_comment_is_a_400_not_a_500(self):
        before = self.rows('a')
        for text in ('{"rating": 4, "comment": "\\ud800"}', '{"rating": 4, "comment": "x\\udfffy"}'):
            with self.subTest(body=text):
                response = self.raw(text)
                self.assertEqual(response.status_code, 400, response.get_data(as_text=True))
                self.assertFalse(response.get_json()['success'])
        self.assertEqual(self.raw('{"rating": 4, "comment": "\\ud83d\\ude00"}').status_code, 200)  # a valid pair (emoji)

    def test_body_over_the_size_limit_is_413_not_500(self):
        limit = APP.app.config['MAX_CONTENT_LENGTH']
        response = self.raw('{"rating": 4, "comment": "' + 'x' * (limit + 10) + '"}')
        self.assertEqual(response.status_code, 413, response.get_data(as_text=True)[:200])
        self.assertEqual(self.rows('a'), [])
