"""Review-privacy hotfix on a REAL, isolated MariaDB (real SQL, real Flask routes): public reviews never expose reviewer identity.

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
class ReviewPrivacyRealDBTests(unittest.TestCase):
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
