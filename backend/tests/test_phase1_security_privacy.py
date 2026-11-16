"""Phase 1 offline security/privacy regressions. No real database, network or SMTP.

Review privacy/validation run against the in-memory SQLite store of test_place_reviews;
RBAC/IDOR and the password flows run against a tiny scripted fake DB. Nothing here can
reach MySQL (mysql.connector.connect and sockets are patched to fail).
"""
import datetime
import json
import socket
import sqlite3
import unicodedata
import unittest
from unittest.mock import Mock, patch

from werkzeug.security import check_password_hash, generate_password_hash

import auth_rate_limit
from test_place_reviews import APP, Store

ALLOWED_REVIEW_KEYS = {'id', 'rating', 'comment', 'created_at'}
FORBIDDEN_KEYS = {'user_id', 'user_name', 'name', 'email', 'user_email', 'password', 'password_hash', 'role'}


def all_keys(node):
    """Every dict key at any depth of a decoded JSON value."""
    if isinstance(node, dict):
        for key, value in node.items():
            yield key
            yield from all_keys(value)
    elif isinstance(node, list):
        for item in node:
            yield from all_keys(item)


def guards(testcase):
    for item in (patch('mysql.connector.connect', side_effect=AssertionError('Real DB forbidden')),
                 patch.object(socket.socket, 'connect', side_effect=AssertionError('Network forbidden')),
                 patch.object(socket.socket, 'connect_ex', side_effect=AssertionError('Network forbidden'))):
        item.start()
        testcase.addCleanup(item.stop)


def bearer(user_id):
    return {'Authorization': 'Bearer ' + APP._create_auth_token(user_id)}


# ---------------------------------------------------------------------------
# 1. Review privacy and validation (SQLite store from test_place_reviews)
# ---------------------------------------------------------------------------
class ReviewPrivacyTests(unittest.TestCase):
    def setUp(self):
        guards(self)
        self.store = Store()
        self.addCleanup(self.store.db.close)
        patcher = patch.object(APP, 'get_db_connection', self.store.connect)
        patcher.start()
        self.addCleanup(patcher.stop)
        self.client = APP.app.test_client()
        # users: 1 = A, 2 = B (from Store); 4 = reserved .invalid test account (never public).
        self.store.db.execute("INSERT INTO users VALUES (4,'Secret Hidden Name','Hidden.Person@Example.INVALID','visitor','user','2026-01-01')")
        self.store.db.commit()
        self.store.db.execute("INSERT INTO place_reviews(user_id,place_id,rating,comment) VALUES (1,1,5,'تعليق A')")
        self.store.db.execute("INSERT INTO place_reviews(user_id,place_id,rating,comment) VALUES (2,1,3,'تعليق B')")
        self.store.db.execute("INSERT INTO place_reviews(user_id,place_id,rating,comment) VALUES (4,1,1,'تعليق مخفي')")
        self.store.db.commit()

    def assert_private(self, response):
        """Strict allow-list on every review item, no identity anywhere, no-store headers."""
        self.assertEqual(response.status_code, 200)
        payload = response.get_json()
        for item in payload['reviews'] + ([payload['user_review']] if payload['user_review'] else []):
            self.assertEqual(set(item), ALLOWED_REVIEW_KEYS)
        self.assertFalse(FORBIDDEN_KEYS & set(all_keys(payload)))
        body = response.get_data(as_text=True)
        for secret in ('Test one', 'Test two', 'Test admin', 'Secret Hidden Name', 'example.test', 'example.invalid',
                       'hash', 'email'):
            self.assertNotIn(secret.lower(), body.lower())
        self.assert_no_store(response)
        return payload

    def assert_no_store(self, response):
        self.assertEqual(response.headers.get('Cache-Control'), 'private, no-store')
        self.assertIn('Authorization', response.headers.get('Vary', ''))

    def test_anonymous_get_is_private_and_excludes_invalid_account(self):
        payload = self.assert_private(self.client.get('/places/1/reviews'))
        self.assertIsNone(payload['user_review'])
        self.assertEqual({r['comment'] for r in payload['reviews']}, {'تعليق A', 'تعليق B'})
        self.assertEqual((payload['rating'], payload['review_count']), (4.0, 2))  # (5+3)/2, .invalid not counted

    def test_garbage_token_behaves_like_anonymous(self):
        for header in ('Bearer garbage', 'Bearer ', 'Basic abc', 'Bearer a.b.c'):
            with self.subTest(header=header):
                payload = self.assert_private(self.client.get('/places/1/reviews', headers={'Authorization': header}))
                self.assertIsNone(payload['user_review'])
                self.assertEqual(payload['review_count'], 2)

    def test_user_a_sees_only_own_user_review_without_identity(self):
        payload = self.assert_private(self.client.get('/places/1/reviews', headers=bearer(1)))
        self.assertEqual((payload['user_review']['rating'], payload['user_review']['comment']), (5.0, 'تعليق A'))
        self.assertNotIn('تعليق B', json.dumps(payload['user_review'], ensure_ascii=False))
        self.assertEqual((payload['rating'], payload['review_count']), (4.0, 2))
        # B's identity is absent: nothing in the payload ties a row to user 2.
        self.assertNotIn('Test two', json.dumps(payload, ensure_ascii=False))

    def test_user_b_view_is_independent_of_a(self):
        payload = self.assert_private(self.client.get('/places/1/reviews', headers=bearer(2)))
        self.assertEqual(payload['user_review']['comment'], 'تعليق B')

    def test_invalid_account_sees_own_review_but_it_is_not_counted_or_shown_to_others(self):
        mine = self.assert_private(self.client.get('/places/1/reviews', headers=bearer(4)))
        self.assertEqual(mine['user_review']['comment'], 'تعليق مخفي')
        self.assertIn('تعليق مخفي', {r['comment'] for r in mine['reviews']})
        self.assertEqual((mine['rating'], mine['review_count']), (4.0, 2))
        for headers in ({}, bearer(1), bearer(2)):
            others = self.client.get('/places/1/reviews', headers=headers).get_json()
            self.assertNotIn('تعليق مخفي', {r['comment'] for r in others['reviews']})

    def test_post_returns_private_payload_and_ignores_forged_identity(self):
        response = self.client.post('/places/1/reviews', headers=bearer(1), json={
            'rating': 2, 'comment': 'محدّث', 'user_id': 2, 'user_name': 'منتحل', 'email': 'b@example.test'})
        payload = self.assert_private(response)
        self.assertEqual(payload['user_review']['comment'], 'محدّث')
        self.assertEqual(payload['message'], 'تم حفظ تقييمك بنجاح')
        owners = {row[0] for row in self.store.db.execute('SELECT user_id FROM place_reviews WHERE comment = ?', ('محدّث',))}
        self.assertEqual(owners, {1})
        b = self.store.db.execute('SELECT rating, comment FROM place_reviews WHERE user_id = 2').fetchone()
        self.assertEqual(tuple(b), (3, 'تعليق B'))  # B's row untouched
        self.assertEqual(self.store.count(), 3)  # upsert, no extra row
        self.assertEqual((payload['rating'], payload['review_count']), (2.5, 2))  # (2+3)/2

    def test_cache_headers_on_every_response_path(self):
        self.assert_no_store(self.client.get('/places/999/reviews'))  # 404
        self.assert_no_store(self.client.post('/places/1/reviews', json={'rating': 3}))  # 401
        self.assert_no_store(self.client.post('/places/1/reviews', headers=bearer(1), json={'rating': 'x'}))  # 400
        self.assert_no_store(self.client.post('/places/999/reviews', headers=bearer(1), json={'rating': 3}))  # 404
        self.assertNotIn('private', self.client.get('/places/1').headers.get('Cache-Control', ''))  # other routes unchanged

    def test_me_reviews_keeps_own_shape(self):
        """The general serializer is untouched: the signed-in user's own list still has its fields."""
        response = self.client.get('/me/reviews', headers=bearer(1))
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.get_json()['user_id'], 1)
        self.assertEqual(response.get_json()['reviews'][0]['place_name'], 'معلم اختبار')

    # --- rating / comment validation matrix --------------------------------
    def post(self, body=None, raw=None):
        if raw is not None:
            return self.client.post('/places/1/reviews', headers=bearer(1), data=raw, content_type='application/json')
        return self.client.post('/places/1/reviews', headers=bearer(1), json=body)

    def stored(self):
        return self.store.db.execute('SELECT rating, comment FROM place_reviews WHERE user_id = 1').fetchone()

    def test_invalid_ratings_rejected_without_writing(self):
        before = self.stored()
        bad = [True, False, '4', '', 'bad', 4.5, 1.0000001, 0, 6, -1, 5.0001, [], {}, None, [4], {'v': 4}]
        for value in bad:
            with self.subTest(rating=value):
                response = self.post({'rating': value, 'comment': 'x'})
                self.assertEqual(response.status_code, 400)
                self.assertFalse(response.get_json()['success'])
        for raw in ('{"rating": NaN}', '{"rating": Infinity}', '{"rating": -Infinity}', '{"rating": 1e999}', '{}',
                    '{"comment": "no rating"}'):
            with self.subTest(raw=raw):
                self.assertEqual(self.post(raw=raw).status_code, 400)
        self.assertEqual(tuple(self.stored()), tuple(before))
        self.assertEqual(self.store.commits, 0)

    def test_non_dict_or_malformed_bodies_are_400(self):
        for raw in ('[1,2]', '"4"', '4', 'null', 'true', '{broken', ''):
            with self.subTest(raw=raw):
                self.assertEqual(self.post(raw=raw).status_code, 400)
        self.assertEqual(self.client.post('/places/1/reviews', headers=bearer(1)).status_code, 400)  # no body
        self.assertEqual(self.store.commits, 0)

    def test_invalid_comments_rejected(self):
        for value in (5, 4.5, True, [], {}, ['a'], {'a': 1}):
            with self.subTest(comment=value):
                self.assertEqual(self.post({'rating': 3, 'comment': value}).status_code, 400)
        self.assertEqual(self.post({'rating': 3, 'comment': 'x' * 1001}).status_code, 400)
        self.assertEqual(self.post({'rating': 3, 'comment': ' ' * 5 + 'x' * 1001}).status_code, 400)
        self.assertEqual(self.store.commits, 0)

    def test_valid_ratings_and_comments_accepted_and_stored_as_integer(self):
        statements = []
        self.store.db.set_trace_callback(statements.append)
        cases = [(1, 1), (5, 5), (3, 3), (4.0, 4), (2.0, 2), (5.0, 5)]
        for value, expected in cases:
            with self.subTest(rating=value):
                response = self.post({'rating': value, 'comment': 'ok'})
                self.assertEqual(response.status_code, 200, response.get_json())
                self.assertEqual(response.get_json()['user_review']['rating'], float(expected))
                self.assertEqual(self.stored()['rating'], expected)
                self.assertIsInstance(self.stored()['rating'], int)
        statements = [' '.join(s.split()) for s in statements]
        inserts = [s for s in statements if s.startswith('INSERT INTO place_reviews')]
        self.assertEqual(len(inserts), len(cases), statements)
        # the bound rating (3rd value) is an integer literal, never 4.0
        values = [s.split('VALUES (')[1].split(')')[0].split(', ') for s in inserts]
        self.assertEqual([v[2] for v in values], [str(expected) for _, expected in cases], inserts)
        self.store.db.set_trace_callback(None)
        for comment, expected in ((None, None), ('', None), ('   ', None), ('  مرحبا  ', 'مرحبا'), ('x' * 1000, 'x' * 1000)):
            with self.subTest(comment=comment[:5] if comment else comment):
                self.assertEqual(self.post({'rating': 3, 'comment': comment}).status_code, 200)
                self.assertEqual(self.stored()['comment'], expected)
        self.assertEqual(self.post({'rating': 3}).status_code, 200)  # comment omitted
        self.assertIsNone(self.stored()['comment'])

    def test_unauthenticated_and_bad_token_still_401_on_post(self):
        for headers in ({}, {'Authorization': 'Bearer nope'}):
            self.assertEqual(self.client.post('/places/1/reviews', headers=headers, json={'rating': 3}).status_code, 401)


# ---------------------------------------------------------------------------
# 2. Scripted fake DB for RBAC / IDOR / password flows
# ---------------------------------------------------------------------------
def collate(value):
    """Rough utf8mb4_unicode_ci: case-, accent- and format-character-insensitive."""
    text = unicodedata.normalize('NFKD', value or '')
    return ''.join(c for c in text if unicodedata.category(c) not in ('Mn', 'Cf')).casefold().strip()


class FakeCursor:
    def __init__(self, store):
        self.store = store
        self.rows = []
        self.one = None
        self.closed = False

    def execute(self, sql, params=None):
        store = self.store
        compact = ' '.join(sql.split())
        upper = compact.upper()
        params = params if params is not None else ()
        store.statements.append((compact, params))
        self.rows, self.one = [], None
        if upper.startswith(('UPDATE USERS', 'INSERT', 'DELETE', 'UPDATE PASSWORD_RESETS')):
            store.writes.append((compact, params))
            if upper.startswith('UPDATE USERS SET ROLE'):
                store.users[params[1]]['role'] = params[0]
            elif upper.startswith('UPDATE USERS SET NAME'):
                row = store.users[params[3]]
                row.update(name=params[0], email=params[1], password_hash=params[2])
            elif upper.startswith('UPDATE USERS SET PASSWORD_HASH'):
                store.users[params[1]]['password_hash'] = params[0]
            return
        if upper.startswith('SELECT') and 'FROM USERS' in upper and 'WHERE EMAIL = %S AND ID !=' in upper:
            return  # no e-mail conflict
        if upper.startswith('SELECT') and 'FROM USERS' in upper and 'WHERE EMAIL = %S' in upper:
            match = [u for u in store.users.values() if collate(u['email']) == collate(params[0])]
            self.one = dict(match[0]) if match else None
            return
        if upper.startswith('SELECT') and 'FROM USERS' in upper and 'WHERE ID = %S' in upper:
            row = store.users.get(int(params[0]))
            self.one = dict(row) if row else None
            return
        if upper.startswith('SELECT') and 'FROM PASSWORD_RESETS' in upper:
            self.one = dict(store.reset_row) if store.reset_row else None
            return
        # any other SELECT (counts, lists, joins): empty result

    def fetchone(self):
        return self.one

    def fetchall(self):
        return list(self.rows)

    def close(self):
        self.closed = True


class FakeConnection:
    def __init__(self, store):
        self.store = store

    def cursor(self, **kwargs):
        return FakeCursor(self.store)

    def commit(self):
        self.store.commits += 1

    def rollback(self):
        self.store.rollbacks += 1

    def close(self):
        pass


class FakeStore:
    def __init__(self):
        self.statements, self.writes = [], []
        self.commits = self.rollbacks = 0
        self.reset_row = None
        self.users = {
            1: dict(id=1, name='User One', email='one@phase1.example.com', user_type='visitor', role='user',
                    created_at=None, password_hash=generate_password_hash('oldpass1')),
            2: dict(id=2, name='User Two', email='two@phase1.example.com', user_type='visitor', role='user',
                    created_at=None, password_hash=generate_password_hash('oldpass2')),
            3: dict(id=3, name='Admin', email='admin@phase1.example.com', user_type='visitor', role='admin',
                    created_at=None, password_hash='x'),
            4: dict(id=4, name='Upper Admin', email='upper@phase1.example.com', user_type='visitor', role='ADMIN',
                    created_at=None, password_hash='x'),
            5: dict(id=5, name='Padded Admin', email='padded@phase1.example.com', user_type='visitor', role=' admin ',
                    created_at=None, password_hash='x'),
            6: dict(id=6, name='Victim', email='victim@example.com', user_type='visitor', role='user',
                    created_at=None, password_hash='x'),
        }

    def connect(self):
        return FakeConnection(self)


class FakeDBTestCase(unittest.TestCase):
    def setUp(self):
        guards(self)
        self.store = FakeStore()
        for target, value in (('get_db_connection', self.store.connect),):
            patcher = patch.object(APP, target, value)
            patcher.start()
            self.addCleanup(patcher.stop)
        self.client = APP.app.test_client()


ADMIN_GETS = ('/admin/dashboard', '/admin/users', '/admin/places', '/admin/reviews', '/admin/suggestions')


class RbacIdorTests(FakeDBTestCase):
    def test_normal_user_gets_403_on_other_users_resources(self):
        calls = [('get', '/users/2/reviews', None), ('get', '/users/2/favorites', None),
                 ('put', '/users/2', {'name': 'Hijack'}), ('post', '/users/2/favorites/1', None),
                 ('delete', '/users/2/favorites/1', None)]
        for method, url, body in calls:
            with self.subTest(url=url, method=method):
                response = getattr(self.client, method)(url, headers=bearer(1), **({'json': body} if body else {}))
                self.assertEqual(response.status_code, 403, response.get_data(as_text=True))
        self.assertEqual(self.store.writes, [])

    def test_normal_user_gets_403_on_admin_routes(self):
        for url in ADMIN_GETS:
            with self.subTest(url=url):
                self.assertEqual(self.client.get(url, headers=bearer(1)).status_code, 403)
        self.assertEqual(self.client.patch('/admin/users/2/role', headers=bearer(1), json={'role': 'admin'}).status_code, 403)
        self.assertEqual(self.client.delete('/admin/reviews/1', headers=bearer(1)).status_code, 403)
        self.assertEqual(self.client.post('/admin/suggestions/1/approve', headers=bearer(1), json={}).status_code, 403)
        self.assertEqual(self.client.post('/admin/suggestions/1/reject', headers=bearer(1), json={'reason': 'x'}).status_code, 403)
        self.assertEqual(self.store.writes, [])
        self.assertEqual(self.store.users[1]['role'], 'user')

    def test_no_token_is_401_everywhere(self):
        for url in ADMIN_GETS + ('/users/1/reviews', '/users/1/favorites', '/me/reviews', '/me'):
            with self.subTest(url=url):
                self.assertEqual(self.client.get(url).status_code, 401)
        for method, url in (('patch', '/admin/users/2/role'), ('put', '/users/1'), ('delete', '/admin/reviews/1')):
            with self.subTest(url=url):
                self.assertEqual(getattr(self.client, method)(url, json={'role': 'admin'}).status_code, 401)

    def test_garbage_and_expired_tokens_are_401(self):
        with patch('itsdangerous.timed.time.time', return_value=1):
            expired = bearer(3)
        for headers in ({'Authorization': 'Bearer garbage'}, {'Authorization': 'Basic abc'}, {'Authorization': 'Bearer '},
                        expired, bearer(999)):  # 999 = valid signature, user no longer exists
            for url in ADMIN_GETS + ('/users/1/reviews', '/users/1/favorites'):
                with self.subTest(url=url, header=str(headers)[:40]):
                    self.assertEqual(self.client.get(url, headers=headers).status_code, 401)
            self.assertEqual(self.client.patch('/admin/users/2/role', headers=headers, json={'role': 'admin'}).status_code, 401)
        self.assertEqual(self.store.writes, [])

    def test_admin_gets_200_on_admin_routes_and_other_users_data(self):
        for url in ADMIN_GETS + ('/users/2/reviews', '/users/2/favorites'):
            with self.subTest(url=url):
                self.assertEqual(self.client.get(url, headers=bearer(3)).status_code, 200, url)

    def test_role_case_and_whitespace_are_normalised_consistently(self):
        for uid in (3, 4, 5):  # 'admin', 'ADMIN', ' admin '
            with self.subTest(user=uid):
                for url in ADMIN_GETS:
                    self.assertEqual(self.client.get(url, headers=bearer(uid)).status_code, 200, url)
                self.assertEqual(self.client.get('/users/2/reviews', headers=bearer(uid)).status_code, 200)

    def test_admin_can_change_role_with_normalised_value_and_validation(self):
        response = self.client.patch('/admin/users/2/role', headers=bearer(3), json={'role': '  ADMIN '})
        self.assertEqual((response.status_code, response.get_json()['role']), (200, 'admin'))
        self.assertEqual(self.store.users[2]['role'], 'admin')
        for body in ({'role': 'superuser'}, {'role': ''}, {}, {'role': 'root'}):
            self.assertEqual(self.client.patch('/admin/users/1/role', headers=bearer(3), json=body).status_code, 400)
        self.assertEqual(self.store.users[1]['role'], 'user')
        # an admin cannot demote their own account
        self.assertEqual(self.client.patch('/admin/users/3/role', headers=bearer(3), json={'role': 'user'}).status_code, 400)
        self.assertEqual(self.store.users[3]['role'], 'admin')

    def test_user_cannot_self_promote_through_put_users(self):
        for body in ({'role': 'admin'}, {'name': 'Same', 'role': 'admin', 'user_type': 'admin', 'is_admin': True}):
            response = self.client.put('/users/1', headers=bearer(1), json=body)
            self.assertEqual(response.status_code, 200, response.get_json())
            self.assertEqual(response.get_json()['user']['role'], 'user')
        self.assertEqual(self.store.users[1]['role'], 'user')
        updates = [sql for sql, _ in self.store.writes if sql.upper().startswith('UPDATE USERS')]
        self.assertTrue(updates)
        self.assertTrue(all('ROLE' not in sql.upper() for sql in updates), updates)

    def test_user_can_update_own_profile(self):
        response = self.client.put('/users/1', headers=bearer(1), json={'name': 'New Name'})
        self.assertEqual((response.status_code, self.store.users[1]['name']), (200, 'New Name'))
        self.assertEqual(self.client.get('/users/1/reviews', headers=bearer(1)).status_code, 200)
        self.assertEqual(self.client.get('/users/1/favorites', headers=bearer(1)).status_code, 200)


class PasswordFlowTests(FakeDBTestCase):
    def setUp(self):
        super().setUp()
        for name, value in (('SMTP_HOST', 'smtp.invalid'), ('SMTP_USERNAME', 'u'), ('SMTP_PASSWORD', 'p'),
                            ('SMTP_FROM', 'noreply@invalid')):
            patcher = patch.object(APP, name, value)
            patcher.start()
            self.addCleanup(patcher.stop)
        self.mailer = Mock()
        patcher = patch.object(APP, '_send_password_reset_email', self.mailer)
        patcher.start()
        self.addCleanup(patcher.stop)
        self.addCleanup(APP.app.config.update, TESTING=APP.app.config.get('TESTING'),
                        AUTH_RATE_LIMIT_TEST_SKIP=APP.app.config.get('AUTH_RATE_LIMIT_TEST_SKIP', True))
        APP.app.config.update(TESTING=True, AUTH_RATE_LIMIT_TEST_SKIP=True)

    def forgot(self, email):
        return self.client.post('/forgot-password', json={'email': email})

    def test_reset_code_goes_to_stored_address_not_typed_variant(self):
        variants = ['Víctim@Exámple.com', 'VICTIM@EXAMPLE.COM', ' victim@example.com ', 'vic​tim@example.com',
                    'victim@example.com']
        for typed in variants:
            with self.subTest(typed=typed):
                self.mailer.reset_mock()
                response = self.forgot(typed)
                self.assertEqual(response.status_code, 200, response.get_json())
                self.assertTrue(response.get_json()['success'])
                self.mailer.assert_called_once()
                self.assertEqual(self.mailer.call_args[0][0], 'victim@example.com')
                self.assertEqual(self.mailer.call_args[0][1].isdigit() and len(self.mailer.call_args[0][1]), 6)

    def test_unknown_address_is_generic_and_sends_nothing(self):
        response = self.forgot('nobody@example.com')
        self.assertEqual(response.status_code, 200)
        self.assertTrue(response.get_json()['success'])
        self.mailer.assert_not_called()
        self.assertEqual([w for w in self.store.writes if 'password_resets' in w[0].lower()], [])

    def test_missing_smtp_config_returns_generic_error_without_details(self):
        with patch.object(APP, 'SMTP_HOST', ''):
            response = self.forgot('victim@example.com')
        self.assertEqual(response.status_code, 500)
        text = response.get_data(as_text=True)
        self.assertEqual(response.get_json()['error'], APP.SERVER_ERROR)
        for leak in ('.env', 'SMTP', 'smtp', 'إعدادات'):
            self.assertNotIn(leak, text)
        self.mailer.assert_not_called()

    def reset_ready(self):
        token = 'reset-token-123'
        self.store.reset_row = dict(id=1, expires_at=datetime.datetime.utcnow() + datetime.timedelta(minutes=5),
                                    reset_token_hash=APP._hash_reset_value(token), used_at=None, user_id=6)
        return token

    def test_reset_password_strips_new_password(self):
        token = self.reset_ready()
        response = self.client.post('/reset-password', json={
            'email': 'victim@example.com', 'reset_token': token, 'new_password': '  newpass99  '})
        self.assertEqual(response.status_code, 200, response.get_json())
        stored = self.store.users[6]['password_hash']
        self.assertTrue(check_password_hash(stored, 'newpass99'))
        self.assertFalse(check_password_hash(stored, '  newpass99  '))

    def test_reset_password_length_rule_applies_after_strip(self):
        token = self.reset_ready()
        for password in ('  abc  ', '     ', '12345', ' 12345 '):
            with self.subTest(password=password):
                response = self.client.post('/reset-password', json={
                    'email': 'victim@example.com', 'reset_token': token, 'new_password': password})
                self.assertEqual(response.status_code, 400)
        self.assertEqual(self.client.post('/reset-password', json={
            'email': 'victim@example.com', 'reset_token': token, 'new_password': 12345678}).status_code, 400)
        self.assertEqual(self.store.users[6]['password_hash'], 'x')

    def test_update_user_strips_current_and_new_password(self):
        response = self.client.put('/users/1', headers=bearer(1), json={
            'current_password': '  oldpass1 ', 'new_password': '  freshpass1  '})
        self.assertEqual(response.status_code, 200, response.get_json())
        self.assertTrue(response.get_json()['password_changed'])
        stored = self.store.users[1]['password_hash']
        self.assertTrue(check_password_hash(stored, 'freshpass1'))
        self.assertFalse(check_password_hash(stored, '  freshpass1  '))

    def test_update_user_length_rule_applies_after_strip_and_wrong_current_rejected(self):
        short = self.client.put('/users/1', headers=bearer(1), json={'current_password': 'oldpass1', 'new_password': '  abc   '})
        self.assertEqual(short.status_code, 400)
        wrong = self.client.put('/users/1', headers=bearer(1), json={'current_password': 'nope', 'new_password': 'freshpass1'})
        self.assertEqual(wrong.status_code, 401)
        self.assertTrue(check_password_hash(self.store.users[1]['password_hash'], 'oldpass1'))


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


class RateLimitIntegrationTests(FakeDBTestCase):
    def setUp(self):
        super().setUp()
        self.addCleanup(APP.app.config.update, TESTING=APP.app.config.get('TESTING'))
        APP.app.config.update(TESTING=False)  # limiter active on the real app object
        limiters = APP.app.extensions['auth_rate_limiters']
        for group in limiters.values():
            for limiter in group.values():
                limiter.entries.clear()
        patcher = patch.object(APP, '_send_password_reset_email', Mock())
        patcher.start()
        self.addCleanup(patcher.stop)

    def test_variants_of_one_address_hit_the_same_forgot_password_counter(self):
        for typed in ('ali@x.com', 'alí@x.com', 'al​i@x.com'):
            self.assertEqual(self.client.post('/forgot-password', json={'email': typed}).status_code, 200)
        blocked = self.client.post('/forgot-password', json={'email': 'ALI@X.COM'})
        self.assertEqual(blocked.status_code, 429)
        self.assertEqual(blocked.get_json()['error_code'], 'auth_rate_limited')
        # another address is unaffected
        self.assertEqual(self.client.post('/forgot-password', json={'email': 'other@x.com'}).status_code, 200)

    def _lock_login_key_of(self, address):
        import hashlib
        digest = hashlib.sha256(auth_rate_limit.normalize_email({'email': address}).encode('utf-8', 'surrogatepass')).hexdigest()[:32]
        login = APP.app.extensions['auth_rate_limiters']['email']['login']
        for _ in range(auth_rate_limit.PROTECTED['login'][1]):
            login.admit(digest)  # الحد: 10 فشلات خلال 600ث
        return digest

    def test_signed_in_allowance_requires_the_exact_owner_address_not_a_lookalike(self):
        """QA مستقل: بعد F5 صار مفتاح الحد مشتركًا بين 'one@…' وشبيهه بحرف عريض؛ يجب ألا يرث الشبيه استثناء المالك."""
        owner = self.store.users[1]['email']
        self._lock_login_key_of(owner)
        token = APP._create_auth_token(1)
        headers = {'Authorization': 'Bearer ' + token}
        # الحساب غير مصادق: محجوب
        self.assertEqual(self.client.post('/login', json={'email': owner, 'password': 'bad'}).status_code, 429)
        # المالك بتوكنه ويكتب بريده كما هو: الاستثناء يعمل (لا 429؛ كلمة المرور الخاطئة 401)
        self.assertEqual(self.client.post('/login', json={'email': owner, 'password': 'bad'}, headers=headers).status_code, 401)
        # شبيه يشارك المفتاح المطبَّع (حرف عريض + حالة): لا استثناء رغم أن التوكن توكن المالك
        lookalike = owner.replace('one', 'ｏne').upper()
        self.assertEqual(auth_rate_limit.normalize_email({'email': lookalike}), auth_rate_limit.normalize_email({'email': owner}))
        self.assertEqual(self.client.post('/login', json={'email': lookalike, 'password': 'bad'}, headers=headers).status_code, 429)


if __name__ == '__main__':
    unittest.main()
