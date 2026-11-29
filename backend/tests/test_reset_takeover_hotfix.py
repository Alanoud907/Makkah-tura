"""Hotfix: account takeover through password recovery. Real routes on an ISOLATED MariaDB, no network, no mail.

  MAKKAH_W11_SOCKET=<private socket>  MAKKAH_W11_TEST_DB=makkah_tura_w11_test

Two defects of the published build 4bbc5c5:
  1. the rate limits were keyed by the typed text while the database matches many spellings to one account, so every
     look-alike spelling opened a fresh allowance of reset-code guesses (and of password guesses at /login);
  2. the reset code was mailed to the typed address instead of the stored one.
All accounts are synthetic and are removed afterwards.
"""
import os
import secrets
import socket
import unittest
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from unittest.mock import patch

import mysql.connector
from werkzeug.security import generate_password_hash

from test_place_reviews import APP

SOCKET = os.getenv('MAKKAH_W11_SOCKET', '/Applications/XAMPP/xamppfiles/var/mysql/mysql.sock')
DB = os.getenv('MAKKAH_W11_TEST_DB', 'makkah_tura_w11_test')
HOST = os.getenv('MAKKAH_W11_HOST')          # optional TCP target on 127.0.0.1 (disposable container)
assert DB not in ('makkah_tura', 'makkah_tura_db', 'makkah_tura_staging'), 'refusing a non-test database'
assert HOST in (None, '127.0.0.1'), 'refusing a remote database'
PASSWORD = 'Old-secret-1'


def connect():
    if HOST:
        return mysql.connector.connect(host=HOST, port=int(os.environ['MAKKAH_W11_PORT']), user='root',
                                       password=os.environ['MAKKAH_W11_PASSWORD'], database=DB)
    return mysql.connector.connect(unix_socket=SOCKET, user='root', database=DB)


def available():
    try:
        connection = connect()
        cursor = connection.cursor()
        cursor.execute("SELECT COUNT(*) FROM information_schema.tables WHERE table_schema=%s "
                       "AND table_name IN ('users','password_resets')", (DB,))
        found = cursor.fetchone()[0] == 2
        connection.close()
        return found
    except Exception:
        return False


def query(sql, params=()):
    connection = connect()
    try:
        cursor = connection.cursor(dictionary=True)
        cursor.execute(sql, params)
        rows = cursor.fetchall() if cursor.with_rows else []
        connection.commit()
        return rows
    finally:
        connection.close()


def spellings(email):
    """Spellings of one address that utf8mb4_unicode_ci treats as equal (confirmed by the premise test)."""
    local, domain = email.split('@')
    head, tail = local[0], local[1:]
    zwsp, zwnj, zwj = '\u200b', '\u200c', '\u200d'
    acute, grave, diaeresis, circumflex = '\u0301', '\u0300', '\u0308', '\u0302'
    return [email, email.upper(), head + zwsp + tail + '@' + domain, head + zwnj + tail + '@' + domain,
            head + acute + tail + '@' + domain, head + grave + tail + '@' + domain,
            head + diaeresis + tail + '@' + domain, local + zwsp + '@' + domain, local + zwj + '@' + domain,
            local + '@' + domain + zwsp, local + '@' + zwsp + domain, head + circumflex + tail + '@' + domain]


@unittest.skipUnless(available(), 'isolated MariaDB test database not available')
class ResetTakeoverHotfixTests(unittest.TestCase):
    def setUp(self):
        tag = secrets.token_hex(4)
        self.victim = f'victim{tag}@hotfix.example.com'
        self.other = f'other{tag}@hotfix.example.com'
        self.ids = {}
        for key, email in (('victim', self.victim), ('other', self.other)):
            connection = connect()
            cursor = connection.cursor()
            cursor.execute("INSERT INTO users (name, email, password_hash, user_type, role) VALUES (%s,%s,%s,%s,%s)",
                           (f'hotfix-{key}-{tag}', email, generate_password_hash(PASSWORD), 'visitor', 'user'))
            connection.commit()
            self.ids[key] = cursor.lastrowid
            connection.close()
        self.addCleanup(lambda: query('DELETE FROM users WHERE id IN (%s,%s)', tuple(self.ids.values())))
        self.mail = []
        for guard in (
                patch.object(APP, 'get_db_connection', connect),
                patch.object(APP, '_send_password_reset_email', lambda to, code: self.mail.append((to, code))),
                patch.object(APP, 'SMTP_HOST', 'mail.example.invalid'), patch.object(APP, 'SMTP_USERNAME', 'u'),
                patch.object(APP, 'SMTP_PASSWORD', 'p'), patch.object(APP, 'SMTP_FROM', 'noreply@example.invalid'),
                patch.object(socket.socket, 'connect_ex', side_effect=AssertionError('Network forbidden')),
                patch.dict(APP.app.config, {'TESTING': True, 'AUTH_RATE_LIMIT_TEST_SKIP': False,
                                            'AUTH_RATE_IDENTITY_TEST_FALLBACK': False})):
            guard.start()
            self.addCleanup(guard.stop)
        self.clear_limits()
        self.addCleanup(self.clear_limits)
        self.client = APP.app.test_client()

    def clear_limits(self):
        for group in APP.app.extensions['auth_rate_limiters'].values():
            for limiter in group.values():
                limiter.entries.clear()

    def post(self, path, **body):
        return self.client.post(path, json=body)

    def resets(self, key='victim'):
        return query('SELECT * FROM password_resets WHERE user_id = %s ORDER BY id', (self.ids[key],))

    def issue_code(self, email=None):
        response = self.post('/forgot-password', email=email or self.victim)
        self.assertEqual(response.status_code, 200, response.get_json())
        return self.mail[-1][1]

    @staticmethod
    def wrong(code):
        return f'{(int(code) + 1) % 1000000:06d}'

    @staticmethod
    def limited(response):
        return (response.get_json() or {}).get('error_code') == 'auth_rate_limited'

    # ---- premise --------------------------------------------------------------------------------------------------
    def test_premise_every_spelling_is_the_same_account_to_the_database(self):
        forms = spellings(self.victim)
        self.assertEqual(len(set(forms)), len(forms))
        for typed in forms:
            rows = query('SELECT id FROM users WHERE email = %s', (typed.strip().lower(),))
            self.assertEqual([r['id'] for r in rows], [self.ids['victim']], ascii(typed))

    # ---- defect 1: guessing -----------------------------------------------------------------------------------------
    def test_changing_the_spelling_never_buys_more_codes_or_guesses(self):
        issued, guesses = 0, 0
        for typed in spellings(self.victim):
            response = self.post('/forgot-password', email=typed)
            issued += response.status_code == 200
            code = self.mail[-1][1] if self.mail else '000000'
            for _ in range(5):
                answer = self.post('/verify-reset-code', email=typed, code=self.wrong(code))
                guesses += not self.limited(answer)
        self.assertEqual(issued, 3, 'at most three codes per account in the window')
        self.assertEqual(guesses, 5, 'at most five guesses per account in the window')

    def test_parallel_guesses_with_different_spellings_share_one_allowance(self):
        code = self.issue_code()
        forms = spellings(self.victim)

        def guess(i):
            answer = APP.app.test_client().post('/verify-reset-code',
                                                json={'email': forms[i % len(forms)], 'code': self.wrong(code)})
            return 'limited' if self.limited(answer) else answer.status_code

        with ThreadPoolExecutor(max_workers=12) as pool:
            results = Counter(pool.map(guess, range(48)))
        self.assertEqual(results['limited'], 43, results)
        self.assertLessEqual(self.resets()[-1]['attempts'], 5)

    def test_reset_password_guesses_share_one_allowance_too(self):
        reached = sum(not self.limited(self.post('/reset-password', email=typed, reset_token='x' * 43,
                                                 new_password='Another-1'))
                      for typed in spellings(self.victim))
        self.assertEqual(reached, 5)

    def test_login_failures_with_different_spellings_share_one_limit(self):
        statuses = [self.post('/login', email=typed, password='wrong-password').status_code
                    for typed in spellings(self.victim)]
        self.assertEqual(statuses, [401] * 10 + [429] * 2)

    def test_one_account_limit_does_not_block_another_account(self):
        for typed in spellings(self.victim):
            self.post('/login', email=typed, password='wrong-password')
        self.assertEqual(self.post('/login', email=self.other, password=PASSWORD).status_code, 200)

    def test_failed_identity_lookup_refuses_instead_of_opening_a_new_allowance(self):
        with patch.object(APP, 'get_db_connection', side_effect=RuntimeError('database away')):
            response = self.post('/verify-reset-code', email=self.victim, code='123456')
        self.assertEqual(response.status_code, 500)
        self.assertNotIn('database away', response.get_data(as_text=True))

    # ---- found by the independent review: padding past the length bound skipped the account lookup ------------------
    PROTECTED = ('/login', '/register', '/forgot-password', '/verify-reset-code', '/reset-password')

    def test_padded_oversize_and_surrogate_addresses_are_refused_before_any_work(self):
        local, domain = self.victim.split('@')
        addresses = [' ' * 1100 + self.victim, self.victim + '\t' * 1100,
                     ' ' * 1100 + local[:3] + '\ufe70' * 2 + local[3:] + '@' + domain,
                     local + '\u200b' * 1100 + '@' + domain, '\ud800' + self.victim]
        for path in self.PROTECTED:
            for typed in addresses:
                self.clear_limits()
                response = self.post(path, email=typed, password=PASSWORD, code='123456', reset_token='x' * 43,
                                     new_password='New-secret-2', name='x', user_type='visitor')
                self.assertEqual(response.status_code, 400, (path, ascii(typed[-40:])))
                self.assertNotIn('token', response.get_json())
        self.assertEqual(self.mail, [])
        self.assertEqual(self.resets(), [])

    def test_padding_cannot_buy_new_password_guesses_even_after_the_account_is_locked(self):
        for _ in range(10):
            self.assertEqual(self.post('/login', email=self.victim, password='wrong-password').status_code, 401)
        self.assertEqual(self.post('/login', email=self.victim, password=PASSWORD).status_code, 429)
        for padded in (' ' * 1100 + self.victim, self.victim + ' ' * 5000):
            self.assertEqual(self.post('/login', email=padded, password=PASSWORD).status_code, 400)
        self.assertEqual(self.post('/login', email=self.other, password=PASSWORD).status_code, 200)
        self.assertEqual(self.post('/login', email=self.victim, password=PASSWORD).status_code, 429)

    def test_short_spellings_the_python_key_misses_still_count_on_the_account(self):
        local, domain = self.victim.split('@')
        forms = [local[:i] + '\ufe70' * n + local[i:] + '@' + domain for n in (1, 2) for i in range(1, 7)]
        for typed in forms:
            rows = query('SELECT id FROM users WHERE email = %s', (typed.strip().lower(),))
            self.assertEqual([r['id'] for r in rows], [self.ids['victim']], ascii(typed))
        statuses = [self.post('/login', email=typed, password='wrong-password').status_code for typed in forms]
        self.assertEqual(statuses, [401] * 10 + [429] * 2)

    # ---- defect 2: destination --------------------------------------------------------------------------------------
    def test_the_code_is_mailed_to_the_stored_address_only(self):
        for typed in spellings(self.victim)[1:4]:
            self.issue_code(typed)
        self.assertEqual({to for to, _ in self.mail}, {self.victim})

    # ---- no mail configured (the published environment today) -------------------------------------------------------
    def test_without_mail_no_code_is_created_and_every_address_gets_the_same_answer(self):
        with patch.object(APP, 'SMTP_HOST', ''):
            answers = [self.post('/forgot-password', email=typed) for typed in
                       (self.victim, spellings(self.victim)[4], f'nobody{secrets.token_hex(4)}@hotfix.example.com')]
        self.assertEqual({a.status_code for a in answers}, {500})
        self.assertEqual(len({a.get_data() for a in answers}), 1)
        text = answers[0].get_data(as_text=True)
        for leak in ('SMTP', '.env', 'smtp'):
            self.assertNotIn(leak, text)
        self.assertEqual(self.resets(), [])
        self.assertEqual(self.mail, [])

    # ---- the legitimate flow and abuse of codes and tokens ----------------------------------------------------------
    def verify(self, code, email=None):
        return self.post('/verify-reset-code', email=email or self.victim, code=code)

    def test_full_recovery_works_and_the_token_is_single_use_and_bound_to_the_account(self):
        token = self.verify(self.issue_code()).get_json()['reset_token']
        self.assertEqual(self.post('/reset-password', email=self.victim, reset_token=token[:-2] + 'zz',
                                   new_password='New-secret-2').status_code, 400)
        self.assertEqual(self.post('/reset-password', email=self.other, reset_token=token,
                                   new_password='New-secret-2').status_code, 400)
        done = self.post('/reset-password', email=self.victim, reset_token=token, new_password='New-secret-2')
        self.assertEqual(done.status_code, 200, done.get_json())
        self.assertEqual(self.post('/login', email=self.victim, password='New-secret-2').status_code, 200)
        self.assertEqual(self.post('/login', email=self.victim, password=PASSWORD).status_code, 401)
        self.assertEqual(self.post('/login', email=self.other, password=PASSWORD).status_code, 200)
        self.assertEqual(self.post('/reset-password', email=self.victim, reset_token=token,
                                   new_password='Third-secret-3').status_code, 400)

    def test_a_verified_code_cannot_be_verified_again(self):
        code = self.issue_code()
        self.assertEqual(self.verify(code).status_code, 200)
        self.assertEqual(self.verify(code).status_code, 400)

    def test_a_new_request_cancels_the_previous_code_and_token(self):
        first = self.issue_code()
        token = self.verify(first).get_json()['reset_token']
        second = self.issue_code()
        if second != first:
            self.assertEqual(self.verify(first).status_code, 400)
        self.assertEqual(self.post('/reset-password', email=self.victim, reset_token=token,
                                   new_password='New-secret-2').status_code, 400)

    def test_expired_code_and_expired_token_are_refused(self):
        code = self.issue_code()
        query('UPDATE password_resets SET expires_at = UTC_TIMESTAMP() - INTERVAL 1 MINUTE WHERE user_id = %s',
              (self.ids['victim'],))
        self.assertEqual(self.verify(code).status_code, 410)
        code = self.issue_code()
        token = self.verify(code).get_json()['reset_token']
        query('UPDATE password_resets SET expires_at = UTC_TIMESTAMP() - INTERVAL 1 MINUTE WHERE user_id = %s',
              (self.ids['victim'],))
        self.assertEqual(self.post('/reset-password', email=self.victim, reset_token=token,
                                   new_password='New-secret-2').status_code, 410)

    def test_a_code_stops_working_after_its_attempt_cap(self):
        code = self.issue_code()
        for _ in range(5):
            self.assertEqual(self.verify(self.wrong(code)).status_code, 400)
        self.clear_limits()  # isolate the per-code cap from the per-account limit
        self.assertEqual(self.verify(code).status_code, 429)

    # ---- existing accounts and permissions are untouched -------------------------------------------------------------
    def test_existing_sessions_stay_valid_and_roles_are_unchanged(self):
        headers = {'Authorization': 'Bearer ' + APP._create_auth_token(self.ids['victim'])}
        self.assertEqual(self.client.get('/me', headers=headers).status_code, 200)
        self.assertEqual(self.client.get('/admin/users', headers=headers).status_code, 403)
        self.assertEqual(self.client.get('/admin/users').status_code, 401)
        self.assertEqual(self.client.put(f'/users/{self.ids["other"]}', headers=headers,
                                         json={'name': 'someone else'}).status_code, 403)


if __name__ == '__main__':
    unittest.main()
