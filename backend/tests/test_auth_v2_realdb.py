"""Authentication V2 on a REAL, isolated MariaDB (real SQL, real Flask routes). Never makkah_tura / production.

  MAKKAH_W11_SOCKET=/tmp/mkp1.sock MAKKAH_W11_TEST_DB=makkah_tura_w11_test

Covers (server-only, client-compatible hardening; see docs/V4_IMPLEMENTATION/auth_v2/):
  AUTH-05 token revocation after a password change / reset (transitional: legacy tokens without the claim still work
          unless AUTH_ACCEPT_LEGACY_TOKENS is switched off), AUTH-03 atomic reset-code attempt counter,
  AUTH-11 reset codes stored as HMAC (legacy SHA-256 rows still verify), AUTH-07 equal work for unknown e-mails,
  AUTH-08 length/format limits that match the DB columns (users.email varchar(150), users.name varchar(100)).
All synthetic users use <key>-<tag>@auth-v2.example.com and are removed in tearDownClass (FK cascade removes resets).
"""
import datetime
import hashlib
import os
import secrets
import socket
import threading
import unittest
from unittest.mock import patch

import mysql.connector
from werkzeug.security import generate_password_hash

from test_place_reviews import APP

SOCKET = os.getenv('MAKKAH_W11_SOCKET', '/Applications/XAMPP/xamppfiles/var/mysql/mysql.sock')
DB = os.getenv('MAKKAH_W11_TEST_DB', 'makkah_tura_w11_test')
assert DB not in ('makkah_tura', 'makkah_tura_db', 'makkah_tura_staging'), 'refusing a non-test database'
PASSWORD = 'Passw0rd-synthetic'


def connect():
    return mysql.connector.connect(unix_socket=SOCKET, user='root', database=DB)


def query(sql, params=()):
    c = connect()
    try:
        cur = c.cursor(dictionary=True)
        cur.execute(sql, params)
        rows = cur.fetchall()
        c.commit()
        return rows
    finally:
        c.close()


def execute(sql, params=()):
    c = connect()
    try:
        cur = c.cursor()
        cur.execute(sql, params)
        c.commit()
        return cur.lastrowid
    finally:
        c.close()


def available():
    try:
        return bool(query("SELECT 1 AS ok FROM information_schema.tables WHERE table_schema=%s AND table_name='password_resets'", (DB,)))
    except Exception:
        return False


@unittest.skipUnless(os.path.exists(SOCKET) and available(), 'isolated MariaDB test database not available')
class AuthV2RealDBTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tag = secrets.token_hex(3)
        cls.users, cls.emails = {}, {}
        for key in ('a', 'b', 'admin'):
            email = f'{key}-{cls.tag}@auth-v2.example.com'
            cls.users[key] = execute(
                'INSERT INTO users (name,email,password_hash,user_type,role) VALUES (%s,%s,%s,%s,%s)',
                (f'مستخدم-{key}-{cls.tag}', email, generate_password_hash(PASSWORD), 'visitor',
                 'admin' if key == 'admin' else 'user'))
            cls.emails[key] = email

    @classmethod
    def tearDownClass(cls):
        ids = list(cls.users.values())
        execute(f"DELETE FROM users WHERE id IN ({','.join(['%s'] * len(ids))}) OR email LIKE %s", ids + [f'%-{cls.tag}-new@auth-v2.example.com'])

    def setUp(self):
        for guard in (patch.object(APP, 'get_db_connection', connect),
                      patch.object(socket.socket, 'connect_ex', side_effect=AssertionError('Network forbidden')),
                      patch.dict(APP.app.config, {'TESTING': True, 'AUTH_RATE_LIMIT_TEST_SKIP': True})):
            guard.start()
            self.addCleanup(guard.stop)
        for key in self.users:  # every test starts from the same password
            execute('UPDATE users SET password_hash=%s WHERE id=%s', (generate_password_hash(PASSWORD), self.users[key]))
        execute('DELETE FROM password_resets WHERE user_id IN (%s,%s,%s)', tuple(self.users.values()))
        self.client = APP.app.test_client()

    # ---- helpers ------------------------------------------------------
    def login(self, key, password=PASSWORD):
        response = self.client.post('/login', json={'email': self.emails[key], 'password': password})
        self.assertEqual(response.status_code, 200, response.get_data(as_text=True))
        return response.get_json()['token']

    def me(self, token):
        return self.client.get('/me', headers={'Authorization': 'Bearer ' + token}).status_code

    def change_password(self, key, token, new_password):
        return self.client.put(f'/users/{self.users[key]}', headers={'Authorization': 'Bearer ' + token},
                               json={'name': f'مستخدم-{key}-{self.tag}', 'email': self.emails[key],
                                     'current_password': PASSWORD, 'new_password': new_password})

    def seed_reset(self, key, code, legacy=False, attempts=0):
        digest = hashlib.sha256(code.encode()).hexdigest() if legacy else APP._hash_reset_value(code)
        return execute('INSERT INTO password_resets (user_id, code_hash, expires_at, attempts, verified) VALUES (%s,%s,%s,%s,0)',
                       (self.users[key], digest, datetime.datetime.utcnow() + datetime.timedelta(minutes=10), attempts))

    # ---- AUTH-05: token revocation ---------------------------------------
    def test_login_token_dies_after_a_password_change_and_the_response_carries_a_fresh_one(self):
        old = self.login('a')
        self.assertEqual(self.me(old), 200)
        response = self.change_password('a', old, 'Brand-new-pass-1')
        self.assertEqual(response.status_code, 200, response.get_data(as_text=True))
        body = response.get_json()
        self.assertTrue(body['password_changed'])
        fresh = body['token']
        self.assertEqual(self.me(old), 401)          # the stolen/old token no longer works
        self.assertEqual(self.me(fresh), 200)        # the caller keeps working without logging in again
        self.assertEqual(self.client.post('/login', json={'email': self.emails['a'], 'password': 'Brand-new-pass-1'}).status_code, 200)

    def test_no_token_is_issued_when_the_password_did_not_change(self):
        token = self.login('a')
        response = self.client.put(f'/users/{self.users["a"]}', headers={'Authorization': 'Bearer ' + token},
                                   json={'name': f'مستخدم-a-{self.tag}', 'email': self.emails['a']})
        self.assertEqual(response.status_code, 200)
        self.assertNotIn('token', response.get_json())
        self.assertEqual(self.me(token), 200)

    def test_an_admin_changing_someone_elses_password_gets_no_token_and_the_target_is_logged_out(self):
        victim_token, admin_token = self.login('b'), self.login('admin')
        response = self.client.put(f'/users/{self.users["b"]}', headers={'Authorization': 'Bearer ' + admin_token},
                                   json={'name': f'مستخدم-b-{self.tag}', 'email': self.emails['b'],
                                         'current_password': PASSWORD, 'new_password': 'Admin-set-pass-1'})
        self.assertEqual(response.status_code, 200, response.get_data(as_text=True))
        self.assertNotIn('token', response.get_json())   # never hand the target's session to the admin
        self.assertEqual(self.me(victim_token), 401)
        self.assertEqual(self.me(admin_token), 200)

    def test_reset_password_flow_revokes_every_earlier_token(self):
        old = self.login('a')
        self.seed_reset('a', '123456')
        verified = self.client.post('/verify-reset-code', json={'email': self.emails['a'], 'code': '123456'})
        self.assertEqual(verified.status_code, 200, verified.get_data(as_text=True))
        done = self.client.post('/reset-password', json={'email': self.emails['a'], 'reset_token': verified.get_json()['reset_token'],
                                                          'new_password': 'After-reset-pass-1'})
        self.assertEqual(done.status_code, 200, done.get_data(as_text=True))
        self.assertEqual(self.me(old), 401)
        self.assertEqual(self.me(self.login('a', 'After-reset-pass-1')), 200)

    def test_legacy_tokens_without_the_claim_keep_working_during_the_transition_and_stop_with_the_flag(self):
        legacy = APP._auth_serializer.dumps({'user_id': self.users['a']})   # exactly what the old server issued
        self.assertEqual(self.me(legacy), 200)
        with patch.object(APP, 'AUTH_ACCEPT_LEGACY_TOKENS', False):
            self.assertEqual(self.me(legacy), 401)
            self.assertEqual(self.me(self.login('a')), 200)               # new tokens are unaffected

    def test_forged_or_foreign_claims_are_rejected(self):
        other_hash = query('SELECT password_hash FROM users WHERE id=%s', (self.users['b'],))[0]['password_hash']
        other_claim = APP._password_version(other_hash)
        for payload in ({'user_id': self.users['a'], 'pv': 'deadbeef' * 2}, {'user_id': self.users['a'], 'pv': other_claim},
                        {'user_id': self.users['a'], 'pv': 12345}, {'user_id': self.users['a'], 'pv': ''}):
            with self.subTest(payload=payload):
                self.assertEqual(self.me(APP._auth_serializer.dumps(payload)), 401)

    def test_the_token_claim_does_not_leak_the_hash_and_login_response_shape_is_unchanged(self):
        response = self.client.post('/login', json={'email': self.emails['a'], 'password': PASSWORD})
        body = response.get_json()
        self.assertEqual(sorted(body), ['message', 'success', 'token', 'user'])
        self.assertEqual(sorted(body['user']), ['email', 'id', 'name', 'role'])
        stored = query('SELECT password_hash FROM users WHERE id=%s', (self.users['a'],))[0]['password_hash']
        self.assertNotIn(stored[-20:], body['token'])
        self.assertNotIn('password_hash', response.get_data(as_text=True))

    # ---- AUTH-03: atomic attempt counter ---------------------------------
    def test_concurrent_wrong_codes_never_exceed_the_attempt_limit(self):
        reset_id = self.seed_reset('a', '654321')
        statuses = []

        def guess():
            local = APP.app.test_client()
            statuses.append(local.post('/verify-reset-code', json={'email': self.emails['a'], 'code': '000000'}).status_code)

        with patch.dict(APP.app.config, {'TESTING': True}):
            threads = [threading.Thread(target=guess) for _ in range(40)]
            for t in threads: t.start()
            for t in threads: t.join()
        attempts = query('SELECT attempts FROM password_resets WHERE id=%s', (reset_id,))[0]['attempts']
        self.assertEqual(len(statuses), 40)
        self.assertLessEqual(attempts, APP.RESET_CODE_MAX_ATTEMPTS, 'the race let extra guesses through')
        late = self.client.post('/verify-reset-code', json={'email': self.emails['a'], 'code': '654321'})
        self.assertEqual(late.status_code, 400)       # locked: even the right code is refused after the budget is spent

    def test_a_correct_code_within_the_budget_still_works_after_some_wrong_guesses(self):
        self.seed_reset('a', '246810')
        for _ in range(APP.RESET_CODE_MAX_ATTEMPTS - 1):
            self.assertEqual(self.client.post('/verify-reset-code', json={'email': self.emails['a'], 'code': '000000'}).status_code, 400)
        ok = self.client.post('/verify-reset-code', json={'email': self.emails['a'], 'code': '246810'})
        self.assertEqual(ok.status_code, 200, ok.get_data(as_text=True))

    # ---- AUTH-11: HMAC at rest -------------------------------------------
    def test_codes_are_stored_as_hmac_and_the_plain_sha256_is_not_what_the_server_writes(self):
        self.assertNotEqual(APP._hash_reset_value('123456'), hashlib.sha256(b'123456').hexdigest())
        self.assertEqual(len(APP._hash_reset_value('123456')), 64)
        self.assertEqual(APP._hash_reset_value('123456'), APP._hash_reset_value('123456'))
        self.assertNotEqual(APP._hash_reset_value('123456'), APP._hash_reset_value('123457'))

    def test_rows_written_before_the_deploy_with_plain_sha256_still_verify(self):
        self.seed_reset('a', '111222', legacy=True)
        ok = self.client.post('/verify-reset-code', json={'email': self.emails['a'], 'code': '111222'})
        self.assertEqual(ok.status_code, 200, ok.get_data(as_text=True))
        # the reset token issued from a legacy row is checked with the same dual rule
        token = ok.get_json()['reset_token']
        done = self.client.post('/reset-password', json={'email': self.emails['a'], 'reset_token': token, 'new_password': 'Legacy-row-pass-1'})
        self.assertEqual(done.status_code, 200, done.get_data(as_text=True))

    # ---- AUTH-07: equal work for unknown accounts ------------------------
    def test_login_for_an_unknown_address_still_pays_one_password_hash_check(self):
        calls = []
        real = APP.check_password_hash
        with patch.object(APP, 'check_password_hash', side_effect=lambda h, p: calls.append(1) or real(h, p)):
            unknown = self.client.post('/login', json={'email': f'nobody-{self.tag}@auth-v2.example.com', 'password': 'whatever-1'})
            known_wrong = self.client.post('/login', json={'email': self.emails['a'], 'password': 'wrong-password-1'})
        self.assertEqual((unknown.status_code, known_wrong.status_code), (401, 401))
        self.assertEqual(unknown.get_json(), known_wrong.get_json())    # same message
        self.assertEqual(len(calls), 2)                                  # one check each, unknown included

    # ---- AUTH-08: input limits that match the schema ---------------------
    def test_registration_limits_match_the_columns_and_reject_junk_with_400(self):
        base = {'name': 'مستخدم تجريبي', 'email': f'x-{self.tag}-new@auth-v2.example.com', 'password': PASSWORD}
        for field, value in (('email', 'no-at-sign'), ('email', 'a@b'), ('email', ' @x.com'), ('email', 'a b@x.com'),
                             ('email', 'a' * 150 + '@x.com'), ('name', 'ن' * 101), ('name', '   '),
                             ('password', 'p' * 129)):
            with self.subTest(field=field, value=str(value)[:12]):
                response = self.client.post('/register', json=dict(base, **{field: value}))
                self.assertEqual(response.status_code, 400, response.get_data(as_text=True))
        self.assertEqual(query('SELECT COUNT(*) AS n FROM users WHERE email LIKE %s', (f'%-{self.tag}-new@auth-v2.example.com',))[0]['n'], 0)
        ok = self.client.post('/register', json=base)
        self.assertEqual(ok.status_code, 201 if ok.status_code == 201 else 200, ok.get_data(as_text=True))

    def test_non_string_bodies_are_400_not_500(self):
        for path, body in (('/login', {'email': 5, 'password': 'x'}), ('/login', {'email': 'a@b.co', 'password': ['x']}),
                           ('/register', {'name': 1, 'email': 'a@b.co', 'password': 'abcdefg'}),
                           ('/forgot-password', {'email': {'a': 1}}), ('/verify-reset-code', {'email': 1, 'code': 2}),
                           ('/reset-password', {'email': 1, 'reset_token': 2, 'new_password': 3})):
            with self.subTest(path=path, body=str(body)[:30]):
                self.assertEqual(self.client.post(path, json=body).status_code, 400)
        for raw in ('[1]', '"x"', 'null', '4'):
            with self.subTest(raw=raw):
                self.assertEqual(self.client.post('/login', data=raw, content_type='application/json').status_code, 400)

    # ---- low findings from the independent review (L1, L2, L3) -------------
    def test_profile_update_rejects_non_object_bodies_and_over_long_fields_with_400(self):
        token = self.login('a'); h = {'Authorization': 'Bearer ' + token}
        url = f'/users/{self.users["a"]}'
        for raw in ('[1]', '"x"', '4', 'null'):
            with self.subTest(raw=raw):
                self.assertEqual(self.client.put(url, headers=h, data=raw, content_type='application/json').status_code, 400)
        for body in ({'name': 'ن' * 101, 'email': self.emails['a']}, {'name': 'اسم', 'email': 'a' * 150 + '@x.com'}):
            with self.subTest(body=str(body)[:20]):
                self.assertEqual(self.client.put(url, headers=h, json=body).status_code, 400)
        ok = self.client.put(url, headers=h, json={'name': 'ن' * 100, 'email': self.emails['a']})
        self.assertEqual(ok.status_code, 200, ok.get_data(as_text=True))

    def test_a_lone_surrogate_in_the_email_is_a_400_not_a_500(self):
        for path in ('/login', '/forgot-password', '/register', '/verify-reset-code'):
            with self.subTest(path=path):
                raw = '{"email": "x\\ud800@auth-v2.example.com", "password": "abcdefg", "name": "n", "code": "123456"}'
                self.assertEqual(self.client.post(path, data=raw, content_type='application/json').status_code, 400)

    def test_a_non_ascii_pv_claim_is_a_401_not_a_500(self):
        for claim in ('é' * 16, '\u0627' * 16):   # a lone surrogate cannot even be signed by itsdangerous
            with self.subTest(claim=claim.encode('unicode_escape')[:12]):
                self.assertEqual(self.me(APP._auth_serializer.dumps({'user_id': self.users['a'], 'pv': claim})), 401)

    # ---- hardening found while checking the legacy-token flag (fail-closed) --------------------------
    def test_legacy_flag_is_fail_closed_for_every_common_spelling_of_off(self):
        for value in ('false', 'False', 'FALSE', ' false ', '0', 'no', 'No', 'off', 'OFF'):
            with self.subTest(value=value):
                self.assertFalse(APP._parse_bool_flag(value, True))
        for value in ('true', 'True', '1', 'yes', 'on', '', None):
            with self.subTest(value=value):
                self.assertTrue(APP._parse_bool_flag(value, True))
        self.assertTrue(APP.AUTH_ACCEPT_LEGACY_TOKENS)            # default stays "accept" for the transition

    def test_profile_update_applies_the_registration_limits_to_a_changed_email_and_to_passwords(self):
        h = {'Authorization': 'Bearer ' + self.login('a')}
        url = f'/users/{self.users["a"]}'
        for email in ('noshape', 'a@b', 'x y@z.com', 'a\x00b@z.com', 'a\u0007@z.com'):
            with self.subTest(email=email.encode('unicode_escape')):
                self.assertEqual(self.client.put(url, headers=h, json={'name': 'اسم', 'email': email}).status_code, 400)
        too_long = 'p' * (APP.MAX_PASSWORD_LENGTH + 1)
        self.assertEqual(self.client.put(url, headers=h, json={'name': 'اسم', 'email': self.emails['a'], 'current_password': PASSWORD, 'new_password': too_long}).status_code, 400)
        # an UNCHANGED stored address is never re-validated (older rows must keep saving their name)
        self.assertEqual(self.client.put(url, headers=h, json={'name': 'اسم جديد', 'email': self.emails['a']}).status_code, 200)
        # a valid new address still works
        fresh = f'a-{self.tag}-moved@auth-v2.example.com'
        self.assertEqual(self.client.put(url, headers=h, json={'name': 'اسم', 'email': fresh}).status_code, 200)
        execute('UPDATE users SET email=%s WHERE id=%s', (self.emails['a'], self.users['a']))


if __name__ == '__main__':
    unittest.main()
