"""Offline tests for credential-endpoint brute-force protection. No real DB, network or secrets."""
import importlib.util
import logging
import os
from pathlib import Path
import socket
import sys
import unittest
from unittest.mock import Mock, patch

from werkzeug.security import generate_password_hash

BACKEND = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(BACKEND))

PASSWORD = 'correct-horse'


def load_app():
    connect = Mock(side_effect=AssertionError('Real database forbidden'))
    with patch.dict(os.environ, {'GEMINI_API_KEY': 'offline-test-key', 'APP_SECRET_KEY': 'offline-test-secret'},
                    clear=True), patch('dotenv.load_dotenv'), patch('google.genai.Client', return_value=Mock()), \
            patch.object(socket.socket, 'connect', side_effect=AssertionError('Network forbidden')), \
            patch('database.get_db_connection', connect):
        spec = importlib.util.spec_from_file_location('auth_rate_limit_app_under_test', BACKEND / 'app.py')
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        module._test_connect = connect
    module.app.config.update(TESTING=True, AUTH_RATE_LIMIT_TEST_SKIP=False)
    return module


class Clock:
    def __init__(self):
        self.now = 1000.0

    def __call__(self):
        return self.now


class AuthRateLimitTests(unittest.TestCase):
    def setUp(self):
        self.module = load_app()
        self.clock = Clock()
        limiters = self.module.app.extensions['auth_rate_limiters']
        for group in limiters.values():
            for limiter in group.values():
                limiter.clock = self.clock
        self.client = self.module.app.test_client()
        self.cursor = Mock()
        self.cursor.fetchone.return_value = {
            'id': 7, 'name': 'Sara', 'email': 'sara@example.test', 'role': 'user',
            'password_hash': generate_password_hash(PASSWORD), 'created_at': None}
        self.db = Mock()
        self.db.cursor.return_value = self.cursor
        self.module._test_connect.side_effect = None
        self.module._test_connect.return_value = self.db

    def login(self, email='sara@example.test', password='wrong'):
        return self.client.post('/login', json={'email': email, 'password': password})

    def test_limit_reached_returns_429_with_retry_after(self):
        for _ in range(10):
            self.assertEqual(self.login().status_code, 401)
        response = self.login()
        self.assertEqual(response.status_code, 429)
        self.assertEqual(response.json['error_code'], 'auth_rate_limited')
        self.assertFalse(response.json['success'])
        self.assertGreaterEqual(int(response.headers['Retry-After']), 1)

    def test_email_is_normalized(self):
        for _ in range(10):
            self.login(' SARA@Example.Test ')
        self.assertEqual(self.login('sara@example.test').status_code, 429)

    def test_window_expiry_with_injected_clock(self):
        for _ in range(10):
            self.login()
        self.assertEqual(self.login().status_code, 429)
        self.clock.now += 601
        self.assertEqual(self.login().status_code, 401)

    def test_different_emails_are_independent(self):
        for _ in range(11):
            self.login('victim@example.test')
        self.assertEqual(self.login('victim@example.test').status_code, 429)
        self.cursor.fetchone.return_value = dict(self.cursor.fetchone.return_value, email='other@example.test')
        ok = self.login('other@example.test', PASSWORD)
        self.assertEqual(ok.status_code, 200)
        self.assertEqual(set(ok.json), {'success', 'message', 'token', 'user'})

    def test_only_failed_logins_count_and_success_resets(self):
        for _ in range(9):
            self.assertEqual(self.login().status_code, 401)
        self.assertEqual(self.login(password=PASSWORD).status_code, 200)
        for _ in range(9):  # counter was reset, so 9 more failures are still allowed
            self.assertEqual(self.login().status_code, 401)
        for _ in range(30):  # successes alone never lock anyone
            self.assertEqual(self.login(password=PASSWORD).status_code, 200)

    def test_missing_password_does_not_count(self):
        for _ in range(15):
            self.assertEqual(self.client.post('/login', json={'email': 'sara@example.test'}).status_code, 400)
        self.assertEqual(self.login(password=PASSWORD).status_code, 200)

    def test_correct_password_is_blocked_while_locked(self):
        for _ in range(10):
            self.login()
        self.assertEqual(self.login(password=PASSWORD).status_code, 429)

    def token(self, user_id=7):
        return self.module._create_auth_token(user_id)

    def test_signed_in_same_user_can_reauthenticate_when_locked(self):
        for _ in range(10):
            self.login()
        self.assertEqual(self.login(password=PASSWORD).status_code, 429)
        headers = {'Authorization': 'Bearer ' + self.token()}
        response = self.client.post('/login', json={'email': 'sara@example.test', 'password': PASSWORD},
                                    headers=headers)
        self.assertEqual(response.status_code, 200)
        # still bounded: signed-in bypass has its own limit
        codes = [self.client.post('/login', json={'email': 'sara@example.test', 'password': 'x'},
                                  headers=headers).status_code for _ in range(40)]
        self.assertEqual(codes.count(429), 40 - 29)

    def test_bearer_of_different_user_does_not_bypass(self):
        for _ in range(10):
            self.login()
        self.cursor.fetchone.return_value = dict(self.cursor.fetchone.return_value, id=8, email='attacker@example.test')
        response = self.client.post('/login', json={'email': 'sara@example.test', 'password': PASSWORD},
                                    headers={'Authorization': 'Bearer ' + self.token(8)})
        self.assertEqual(response.status_code, 429)

    def test_invalid_bearer_does_not_bypass(self):
        for _ in range(10):
            self.login()
        for header in ('Bearer garbage', 'Basic abc', 'Bearer '):
            response = self.client.post('/login', json={'email': 'sara@example.test', 'password': PASSWORD},
                                        headers={'Authorization': header})
            self.assertEqual(response.status_code, 429)

    def test_signed_in_bypass_not_used_for_reset_endpoints(self):
        headers = {'Authorization': 'Bearer ' + self.token()}
        for i in range(5):
            self.client.post('/verify-reset-code', json={'email': 'sara@example.test', 'code': '%06d' % i},
                             headers=headers)
        response = self.client.post('/verify-reset-code', json={'email': 'sara@example.test', 'code': '999999'},
                                    headers=headers)
        self.assertEqual(response.status_code, 429)

    def test_forgot_password_and_register_limits(self):
        self.cursor.fetchone.return_value = None
        for _ in range(3):
            self.assertNotEqual(self.client.post('/forgot-password', json={'email': 'a@example.test'}).status_code, 429)
        self.assertEqual(self.client.post('/forgot-password', json={'email': 'a@example.test'}).status_code, 429)
        self.assertNotEqual(self.client.post('/forgot-password', json={'email': 'b@example.test'}).status_code, 429)
        for _ in range(5):
            self.assertNotEqual(self.client.post('/register', json={'email': 'c@example.test'}).status_code, 429)
        self.assertEqual(self.client.post('/register', json={'email': 'c@example.test'}).status_code, 429)

    def test_reset_code_guessing_is_limited(self):
        for i in range(5):
            self.assertNotEqual(self.client.post(
                '/verify-reset-code', json={'email': 'a@example.test', 'code': '%06d' % i}).status_code, 429)
        self.assertEqual(self.client.post(
            '/verify-reset-code', json={'email': 'a@example.test', 'code': '999999'}).status_code, 429)

    def test_global_backstop_without_email(self):
        for _ in range(120):
            self.assertNotEqual(self.client.post('/login', json={}).status_code, 429)
        self.assertEqual(self.client.post('/login', json={}).status_code, 429)
        self.clock.now += 61
        self.assertNotEqual(self.client.post('/login', json={}).status_code, 429)

    def test_denial_body_identical_for_existing_and_unknown_accounts(self):
        bodies = []
        for email, row in (('sara@example.test', self.cursor.fetchone.return_value), ('ghost@example.test', None)):
            self.cursor.fetchone.return_value = row
            for _ in range(10):
                self.login(email)
            response = self.login(email)
            self.assertEqual(response.status_code, 429)
            bodies.append(response.json)
            self.assertNotIn('example.test', response.get_data(as_text=True))
        self.assertEqual(bodies[0], bodies[1])

    def test_audit_log_has_no_email_or_token(self):
        with self.assertLogs('makkah.recognition', level='INFO') as captured:
            for _ in range(12):
                self.client.post('/login', json={'email': 'secret.person@example.test', 'password': 'wrong'},
                                 headers={'Authorization': 'Bearer SECRETTOKEN'})
        text = '\n'.join(captured.output)
        self.assertIn('auth_rate_limited', text)
        self.assertNotIn('secret', text.lower())
        self.assertNotIn('example', text)
        self.assertNotIn('127.0.0.1', text)
        self.assertEqual(len(captured.records), 1)

    def test_me_unaffected_by_auth_limiters(self):
        for _ in range(121):
            self.client.post('/login', json={}, headers={})
        for _ in range(11):
            self.login()
        self.assertEqual(self.login().status_code, 429)
        response = self.client.get('/me', headers={'Authorization': 'Bearer ' + self.token()})
        self.assertEqual(response.status_code, 200)

    def test_disabled_by_default_in_testing(self):
        self.module.app.config.pop('AUTH_RATE_LIMIT_TEST_SKIP')
        for _ in range(15):
            self.assertEqual(self.login().status_code, 401)


if __name__ == '__main__':
    unittest.main()
