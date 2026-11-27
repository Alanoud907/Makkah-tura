"""Password-recovery errors must not reveal whether an account exists (real SQL, isolated MariaDB only).

Every invalid state of /verify-reset-code (no request, wrong code, expired, attempts exhausted, already
verified) and of /reset-password (no verified session, wrong token, used, expired) must answer with the SAME
status and body for an existing and a non-existing address. Runs only with the isolated test database
(MAKKAH_W11_SOCKET); synthetic users are removed in tearDownClass; the mailer is patched (no SMTP/network).
"""
import datetime
import os
import re
import secrets
import unittest
from unittest.mock import patch

from test_place_reviews import APP
from test_phase1_mariadb_security import SOCKET, available, connect, query


@unittest.skipUnless(os.path.exists(SOCKET) and available(), 'isolated MariaDB test database not available')
class RecoveryUniformErrorTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tag = secrets.token_hex(4)
        cls.email = f'rec{cls.tag}@phase3.example.com'
        cls.ghost = f'ghost{cls.tag}@phase3.example.com'
        c = connect()
        cur = c.cursor()
        cur.execute("INSERT INTO users (name, email, password_hash, user_type, role) VALUES (%s,%s,%s,%s,%s)",
                    (f'recovery-{cls.tag}', cls.email, 'not-a-real-hash', 'visitor', 'user'))
        cls.uid = cur.lastrowid
        c.commit()
        c.close()

    @classmethod
    def tearDownClass(cls):
        c = connect()
        cur = c.cursor()
        cur.execute('DELETE FROM users WHERE id = %s', (cls.uid,))  # cascades password_resets
        c.commit()
        c.close()

    def setUp(self):
        guard = patch.object(APP, 'get_db_connection', connect)
        guard.start()
        self.addCleanup(guard.stop)
        # The limiter is exercised by its own tests; here every request must reach the recovery routes.
        testing = patch.dict(APP.app.config, {'TESTING': True, 'AUTH_RATE_LIMIT_TEST_SKIP': True})
        testing.start()
        self.addCleanup(testing.stop)
        self.client = APP.app.test_client()
        self.sent = []
        mail = patch.object(APP, '_send_password_reset_email', lambda to, code: self.sent.append((to, code)))
        mail.start()
        self.addCleanup(mail.stop)
        for name, value in (('SMTP_HOST', 'smtp.invalid'), ('SMTP_USERNAME', 'u'), ('SMTP_PASSWORD', 'p'),
                            ('SMTP_FROM', 'noreply@invalid')):
            setting = patch.object(APP, name, value)
            setting.start()
            self.addCleanup(setting.stop)
        c = connect()
        cur = c.cursor()
        cur.execute('DELETE FROM password_resets WHERE user_id = %s', (self.uid,))
        c.commit()
        c.close()

    def post(self, path, body):
        response = self.client.post(path, json=body)
        return response.status_code, response.get_json()

    def request_code(self):
        status, _ = self.post('/forgot-password', {'email': self.email})
        self.assertEqual(status, 200)
        self.assertEqual(len(self.sent), 1)
        self.assertEqual(self.sent[0][0], self.email)
        return self.sent[0][1]

    def assert_same(self, existing, missing, label):
        self.assertEqual(existing, missing, label)
        self.assertEqual(existing[0], 400, label)  # never 410/429/404: those would single out real accounts

    def test_verify_no_request_wrong_code_expired_exhausted_and_verified_look_identical(self):
        ghost = self.post('/verify-reset-code', {'email': self.ghost, 'code': '000000'})
        # (1) existing account, no reset request at all
        self.assert_same(self.post('/verify-reset-code', {'email': self.email, 'code': '000000'}), ghost, 'no request')
        # (2) active request, wrong code
        code = self.request_code()
        wrong = '000000' if code != '000000' else '111111'
        self.assert_same(self.post('/verify-reset-code', {'email': self.email, 'code': wrong}), ghost, 'wrong code')
        # (3) expired
        c = connect()
        cur = c.cursor()
        cur.execute('UPDATE password_resets SET expires_at = %s WHERE user_id = %s',
                    (datetime.datetime.utcnow() - datetime.timedelta(minutes=1), self.uid))
        c.commit()
        self.assert_same(self.post('/verify-reset-code', {'email': self.email, 'code': code}), ghost, 'expired')
        # (4) attempts exhausted (valid expiry, right code)
        cur.execute('UPDATE password_resets SET expires_at = %s, attempts = %s WHERE user_id = %s',
                    (datetime.datetime.utcnow() + datetime.timedelta(minutes=5), APP.RESET_CODE_MAX_ATTEMPTS, self.uid))
        c.commit()
        self.assert_same(self.post('/verify-reset-code', {'email': self.email, 'code': code}), ghost, 'exhausted')
        # (5) already verified
        cur.execute('UPDATE password_resets SET attempts = 0 WHERE user_id = %s', (self.uid,))
        c.commit()
        c.close()
        self.assertEqual(self.post('/verify-reset-code', {'email': self.email, 'code': code})[0], 200)
        self.assert_same(self.post('/verify-reset-code', {'email': self.email, 'code': code}), ghost, 'already verified')

    def test_reset_password_failures_look_identical(self):
        body = lambda email, token: {'email': email, 'reset_token': token, 'new_password': 'valid-pass-1'}
        ghost = self.post('/reset-password', body(self.ghost, 'x' * 20))
        # no verified session
        self.assert_same(self.post('/reset-password', body(self.email, 'x' * 20)), ghost, 'no verified session')
        code = self.request_code()
        status, data = self.post('/verify-reset-code', {'email': self.email, 'code': code})
        self.assertEqual(status, 200)
        token = data['reset_token']
        # wrong token
        self.assert_same(self.post('/reset-password', body(self.email, 'x' * 20)), ghost, 'wrong token')
        # expired
        c = connect()
        cur = c.cursor()
        cur.execute('UPDATE password_resets SET expires_at = %s WHERE user_id = %s',
                    (datetime.datetime.utcnow() - datetime.timedelta(minutes=1), self.uid))
        c.commit()
        self.assert_same(self.post('/reset-password', body(self.email, token)), ghost, 'expired')
        # valid, then used
        cur.execute('UPDATE password_resets SET expires_at = %s WHERE user_id = %s',
                    (datetime.datetime.utcnow() + datetime.timedelta(minutes=5), self.uid))
        c.commit()
        c.close()
        self.assertEqual(self.post('/reset-password', body(self.email, token))[0], 200)
        self.assert_same(self.post('/reset-password', body(self.email, token)), ghost, 'used')

    def test_forgot_password_response_is_the_same_for_real_and_unknown_addresses(self):
        real = self.post('/forgot-password', {'email': self.email})
        unknown = self.post('/forgot-password', {'email': self.ghost})
        self.assertEqual(real, unknown)
        self.assertEqual([to for to, _ in self.sent], [self.email])  # mail only to the real, stored address


if __name__ == '__main__':
    unittest.main()
