"""[hotfix copy: limiter tests only; category and /health tests stay with the full security release]
Security release 4 ("hardening"): S-12 per-client limiter (opt-in), non-Latin collation identity, S-14 category
allowlist and S-15 minimal /health. Offline (mini Flask apps, mocks) except DbIdentityTests, which needs the private
MariaDB (MAKKAH_W11_SOCKET, MAKKAH_W11_TEST_DB) and is skipped otherwise. No network, SMTP or Gemini.

RED on the release-2 base / GREEN with the patch is described next to each group."""
import os
import secrets
import time
import unittest
from unittest.mock import Mock, patch

from flask import Flask, jsonify

import auth_rate_limit
from auth_rate_limit import configure_auth_rate_limit
from test_place_reviews import APP

ENDPOINTS = ('login', 'register', 'forgot_password', 'verify_reset_code', 'reset_password')
SERVER_ERROR = 'تعذر إكمال الطلب / Unable to complete request'


class Clock:
    def __init__(self):
        self.now = 1000.0

    def __call__(self):
        return self.now


def make_app(env=None, clock=None, audit=None, **kwargs):
    """Mini app with the five protected endpoints (handlers answer 400/401 so they never count as success)."""
    app = Flask('release4')
    app.testing = True
    app.config['AUTH_RATE_LIMIT_TEST_SKIP'] = False
    app.handled = []
    for name in ENDPOINTS:
        def view(name=name):
            app.handled.append(name)
            return jsonify(success=False, error='handler'), (401 if name == 'login' else 400)
        app.add_url_rule('/' + name.replace('_', '-'), name, view, methods=['POST'])
    with patch.dict(os.environ, env or {}, clear=False):
        configure_auth_rate_limit(app, audit=audit, clock=clock or time.monotonic, **kwargs)
    return app


def burst(client, count, url='/login', headers=None, body=None):
    return [client.post(url, json={} if body is None else body, headers=headers or {}).status_code
            for _ in range(count)]


CF = {'AUTH_RATE_CLIENT_HEADER': 'CF-Connecting-IP'}


# ---------------------------------------------------------------------------------------------------------------------
# A) S-12 opt-in per-client limiter.  RED on base: client B is locked out by client A's flood (429).
# ---------------------------------------------------------------------------------------------------------------------
class ClientLimiterTests(unittest.TestCase):
    def test_default_off_behaviour_is_exactly_as_before(self):
        app = make_app(clock=Clock())
        self.assertNotIn('client', app.extensions['auth_rate_limiters'])
        client = app.test_client()
        codes = [client.post('/login', json={}, headers={'CF-Connecting-IP': '203.0.113.%d' % (i % 250 + 1),
                                                         'X-Forwarded-For': '198.51.100.%d' % (i % 250 + 1)}).status_code
                 for i in range(121)]
        self.assertEqual(codes[:120], [401] * 120)  # {} has no email: handler answers, nothing else limits
        self.assertEqual(codes[120], 429)  # shared backstop trips although every request names another address

    def test_unconfigured_header_value_is_ignored_even_when_present(self):
        app = make_app(clock=Clock())
        client = app.test_client()
        burst(client, 120, headers={'CF-Connecting-IP': '203.0.113.7'})
        other = client.post('/login', json={}, headers={'CF-Connecting-IP': '203.0.113.99'})
        self.assertEqual(other.status_code, 429)  # documented: S-12 stays open until the header is configured

    def test_one_client_cannot_lock_the_others_when_configured(self):
        app = make_app(CF, clock=Clock())
        client = app.test_client()
        a = {'CF-Connecting-IP': '203.0.113.7'}
        codes = burst(client, 200, headers=a)
        self.assertEqual(codes[:60], [401] * 60)
        self.assertEqual(set(codes[60:]), {429})
        for endpoint in ('/login', '/register', '/forgot-password', '/verify-reset-code', '/reset-password'):
            other = client.post(endpoint, json={}, headers={'CF-Connecting-IP': '203.0.113.99'})
            self.assertNotEqual(other.status_code, 429, endpoint)  # B is untouched, on every endpoint

    def test_client_denial_has_the_normal_429_contract(self):
        app = make_app(CF, clock=Clock())
        client = app.test_client()
        burst(client, 60, headers={'CF-Connecting-IP': '203.0.113.7'})
        denied = client.post('/login', json={}, headers={'CF-Connecting-IP': '203.0.113.7'})
        self.assertEqual(denied.status_code, 429)
        self.assertEqual(denied.json['error_code'], 'auth_rate_limited')
        self.assertFalse(denied.json['success'])
        self.assertGreaterEqual(int(denied.headers['Retry-After']), 1)
        self.assertNotIn('203.0.113.7', denied.get_data(as_text=True))

    def test_client_window_expires_with_the_injected_clock(self):
        clock = Clock()
        client = make_app(CF, clock=clock).test_client()
        a = {'CF-Connecting-IP': '203.0.113.7'}
        burst(client, 60, headers=a)
        self.assertEqual(client.post('/login', json={}, headers=a).status_code, 429)
        clock.now += 61
        self.assertEqual(client.post('/login', json={}, headers=a).status_code, 401)

    def test_requests_without_a_valid_header_keep_the_strict_shared_backstop(self):
        client = make_app(CF, clock=Clock()).test_client()
        codes = burst(client, 121)
        self.assertEqual(codes[120], 429)
        # the strict bucket is separate from the clients' ceiling: a proxied client is still served
        self.assertEqual(client.post('/login', json={}, headers={'CF-Connecting-IP': '203.0.113.9'}).status_code, 401)

    def test_invalid_header_values_count_as_absent_and_store_nothing(self):
        app = make_app(CF, clock=Clock())
        client = app.test_client()
        bad = ['not-an-ip', '1.2.3.4.5', '999.1.1.1', '٣.٣.٣.٣', 'x' * 600, '', ' ', '1.2.3.4\x01', '١٢٣', '::g', '1.2.3.4/24',
               '2001:db8::1%eth0', ',', '1.2.3.4:99999x']
        for value in bad:
            try:
                response = client.post('/login', json={}, headers={'CF-Connecting-IP': value})
            except ValueError:  # the test client itself refuses control characters in a header
                continue
            self.assertIn(response.status_code, (401, 429), value)
        self.assertEqual(len(app.extensions['auth_rate_limiters']['client']['login'].entries), 0)
        # all of them were served by the strict backstop: 120 in total are allowed, the 121st is not
        codes = burst(client, 130, headers={'CF-Connecting-IP': 'garbage'})
        self.assertIn(429, codes)

    def test_unicode_and_oversize_values_are_rejected_by_client_bucket(self):
        for value in ('٣.٣.٣.٣', '1.2.3.4' + '​', '1.2.3.٤', 'a' * 513, '1.2.3.4,' * 80):
            self.assertIsNone(auth_rate_limit.client_bucket([value]), value[:20])
        self.assertIsNotNone(auth_rate_limit.client_bucket(['203.0.113.7']))
        self.assertIsNone(auth_rate_limit.client_bucket([]))

    def test_x_forwarded_for_uses_the_entry_added_by_the_trusted_proxy(self):
        app = make_app({'AUTH_RATE_CLIENT_HEADER': 'X-Forwarded-For'}, clock=Clock())
        client = app.test_client()
        # the client invents the left-hand entries; the trusted proxy appended the real address on the right
        codes = [client.post('/login', json={}, headers={'X-Forwarded-For': '198.51.100.%d, 203.0.113.7' % (i % 200 + 1)}
                             ).status_code for i in range(61)]
        self.assertEqual(codes[60], 429)  # spoofed prefixes do not create fresh buckets
        self.assertEqual(client.post('/login', json={}, headers={'X-Forwarded-For': '198.51.100.1, 203.0.113.8'}
                                     ).status_code, 401)

    def test_trusted_hops_selects_the_second_entry_from_the_right(self):
        app = make_app({'AUTH_RATE_CLIENT_HEADER': 'X-Forwarded-For', 'AUTH_RATE_CLIENT_TRUSTED_HOPS': '2'}, clock=Clock())
        client = app.test_client()
        for i in range(60):
            client.post('/login', json={}, headers={'X-Forwarded-For': '203.0.113.7, 10.0.0.%d' % (i + 1)})
        self.assertEqual(client.post('/login', json={}, headers={'X-Forwarded-For': '203.0.113.7, 10.0.0.250'}
                                     ).status_code, 429)
        # fewer entries than hops: invalid -> strict backstop, no client bucket
        self.assertIsNone(auth_rate_limit.client_bucket(['203.0.113.7'], hops=2))

    def test_repeated_header_lines_are_one_comma_list(self):
        self.assertEqual(auth_rate_limit.client_bucket(['198.51.100.1', '203.0.113.7']),
                         auth_rate_limit.client_bucket(['203.0.113.7']))

    def test_ipv6_is_bucketed_by_prefix_and_mapped_ipv4_collapses(self):
        bucket = auth_rate_limit.client_bucket
        self.assertEqual(bucket(['2001:db8:1:2::1']), bucket(['2001:db8:1:2:ffff:ffff:ffff:ffff']))
        self.assertEqual(bucket(['[2001:db8:1:2::1]:443']), bucket(['2001:db8:1:2::9']))
        self.assertNotEqual(bucket(['2001:db8:1:2::1']), bucket(['2001:db8:1:3::1']))
        self.assertEqual(bucket(['::ffff:203.0.113.7']), bucket(['203.0.113.7']))
        self.assertEqual(bucket(['203.0.113.7:51234']), bucket(['203.0.113.7']))
        self.assertNotEqual(bucket(['203.0.113.7']), bucket(['203.0.113.8']))

    def test_only_a_hash_of_the_address_is_stored(self):
        app = make_app(CF, clock=Clock())
        app.test_client().post('/login', json={}, headers={'CF-Connecting-IP': '203.0.113.7'})
        keys = list(app.extensions['auth_rate_limiters']['client']['login'].entries)
        self.assertEqual(len(keys), 1)
        self.assertTrue(keys[0].startswith('c:') and len(keys[0]) == 34)
        self.assertNotIn('203.0.113', keys[0])

    def test_table_is_capacity_bounded_and_a_full_table_never_denies_a_new_client(self):
        app = make_app(CF, clock=Clock())
        limiter = app.extensions['auth_rate_limiters']['client']['login']
        limiter.capacity = 3
        client = app.test_client()
        for i in range(10):
            self.assertEqual(client.post('/login', json={}, headers={'CF-Connecting-IP': '203.0.113.%d' % (i + 1)}
                                         ).status_code, 401)
        self.assertLessEqual(len(limiter.entries), 3)

    def test_limits_and_ceiling_are_env_tunable(self):
        app = make_app(dict(CF, AUTH_RATE_CLIENT_LIMIT='3', AUTH_RATE_CLIENT_CEILING='5'), clock=Clock())
        client = app.test_client()
        a, b, c = ({'CF-Connecting-IP': '203.0.113.%d' % n} for n in (1, 2, 3))
        self.assertEqual(burst(client, 4, headers=a), [401, 401, 401, 429])
        self.assertEqual(burst(client, 3, headers=b), [401, 401, 429])  # a's 3 + b's 2 = the ceiling of 5
        self.assertEqual(client.post('/login', json={}, headers=c).status_code, 429)  # shared ceiling still exists

    def test_invalid_header_name_or_numbers_disable_or_default(self):
        for name in ('CF Connecting IP', 'X:Y', 'a' * 65, 'ÄÖ', '-' * 70):
            app = make_app({'AUTH_RATE_CLIENT_HEADER': name})
            self.assertNotIn('client', app.extensions['auth_rate_limiters'], name)
        app = make_app(dict(CF, AUTH_RATE_CLIENT_LIMIT='zero', AUTH_RATE_CLIENT_WINDOW='-5', AUTH_RATE_CLIENT_CEILING='0'))
        limiter = app.extensions['auth_rate_limiters']['client']['login']
        self.assertEqual((limiter.limit, limiter.window), (60, 60))
        self.assertEqual(app.extensions['auth_rate_limiters']['client_ceiling']['login'].limit, 2000)

    def test_per_email_limits_still_apply_behind_a_client_bucket(self):
        client = make_app(CF, clock=Clock()).test_client()
        h = {'CF-Connecting-IP': '203.0.113.7'}
        for _ in range(3):
            self.assertEqual(client.post('/forgot-password', json={'email': 'a@x.test'}, headers=h).status_code, 400)
        self.assertEqual(client.post('/forgot-password', json={'email': 'a@x.test'}, headers=h).status_code, 429)

    def test_audit_names_the_scope_but_never_the_address(self):
        audit = Mock()
        client = make_app(CF, clock=Clock(), audit=audit).test_client()
        burst(client, 61, headers={'CF-Connecting-IP': '203.0.113.7'})
        self.assertEqual(audit.call_count, 1)
        self.assertEqual(audit.call_args.kwargs['scope'], 'client')
        self.assertNotIn('203.0.113', repr(audit.call_args))


# ---------------------------------------------------------------------------------------------------------------------
# B) Identity from the database collation (mock resolver; adapted from the Codex phase-2 tests).
# ---------------------------------------------------------------------------------------------------------------------
class IdentityWithMockResolverTests(unittest.TestCase):
    def make_client(self, resolver, owner=None, fallback=False, **kwargs):
        app = make_app(clock=Clock(), resolve_account=resolver, read_user=lambda: (owner, None), **kwargs)
        app.config['AUTH_RATE_IDENTITY_TEST_FALLBACK'] = fallback
        self.app = app
        return app.test_client()

    def test_collation_aliases_share_the_id_bucket(self):
        resolver = Mock(return_value=(41, 'db-weight'))
        client = self.make_client(resolver)
        for email in ('م@x.test', '۾@x.test', 'M@X.TEST'):
            self.assertEqual(client.post('/forgot-password', json={'email': email}).status_code, 400)
        self.assertEqual(client.post('/forgot-password', json={'email': 'م@x.test'}).status_code, 429)

    def test_distinct_ids_do_not_share_a_python_lookalike_bucket(self):
        client = self.make_client(lambda email: (1 if email.startswith('alice') else 2, 'w'))
        for _ in range(3):
            client.post('/forgot-password', json={'email': 'alice@x.test'})
        self.assertEqual(client.post('/forgot-password', json={'email': 'ₐlice@x.test'}).status_code, 400)

    def test_unknown_addresses_share_a_bucket_by_weight_and_answer_like_known_ones(self):
        def run(uid):
            client = self.make_client(lambda email: (uid, 'same-collation-weight'))
            return [(r.status_code, r.json, r.headers.get('Retry-After')) for r in
                    [client.post('/forgot-password', json={'email': x}) for x in ('A@X.TEST', 'a@x.test', 'á@x.test', 'a​@x.test')]]
        self.assertEqual(run(None), run(11))
        self.assertEqual(run(None)[-1][0], 429)
        client = self.make_client(lambda email: (None, 'w1' if email.startswith('a') else 'w2'))
        for _ in range(3):
            client.post('/forgot-password', json={'email': 'a@x.test'})
        self.assertEqual(client.post('/forgot-password', json={'email': 'b@x.test'}).status_code, 400)

    def test_signed_in_allowance_compares_account_ids(self):
        client = self.make_client(lambda email: (9, 'w'), {'id': 9, 'email': 'registered@x.test'})
        for _ in range(10):
            self.assertEqual(client.post('/login', json={'email': 'variant@x.test'}).status_code, 401)
        self.assertEqual(client.post('/login', json={'email': 'variant@x.test'}).status_code, 429)
        # same account (by id) typing another spelling: allowance applies
        self.assertEqual(client.post('/login', json={'email': 'variant@x.test'},
                                     headers={'Authorization': 'Bearer synthetic'}).status_code, 401)
        # a DIFFERENT account never inherits it, whatever it is called
        client = self.make_client(lambda email: (9, 'w'), {'id': 10, 'email': 'variant@x.test'})
        for _ in range(10):
            client.post('/login', json={'email': 'variant@x.test'})
        self.assertEqual(client.post('/login', json={'email': 'variant@x.test'},
                                     headers={'Authorization': 'Bearer synthetic'}).status_code, 429)
        # unknown address: nobody owns it
        client = self.make_client(lambda email: (None, 'w'), {'id': 10, 'email': 'variant@x.test'})
        for _ in range(10):
            client.post('/login', json={'email': 'variant@x.test'})
        self.assertEqual(client.post('/login', json={'email': 'variant@x.test'},
                                     headers={'Authorization': 'Bearer synthetic'}).status_code, 429)

    def test_failed_lookup_fails_closed_without_details_when_not_testing(self):
        client = self.make_client(Mock(side_effect=RuntimeError('private DB details')), fallback=False)
        result = client.post('/login', json={'email': 'x@x.test'})
        self.assertEqual((result.status_code, result.json), (500, {'success': False, 'error': SERVER_ERROR}))
        self.assertNotIn('private', result.get_data(as_text=True))
        self.assertEqual(self.app.handled, [])
        # the same with app.testing False altogether (production): flag irrelevant
        client = self.make_client(Mock(side_effect=RuntimeError('x')), fallback=True)
        self.app.testing = False
        self.assertEqual(client.post('/login', json={'email': 'x@x.test'}).status_code, 500)
        self.assertEqual(self.app.handled, [])

    def test_bad_resolver_answers_fail_closed(self):
        for answer in ((1, None), (1, 5), ('not-int', 'w'), None):
            client = self.make_client(Mock(return_value=answer))
            self.assertEqual(client.post('/login', json={'email': 'x@x.test'}).status_code, 500, answer)
        self.assertEqual(self.app.handled, [])

    def test_testing_fallback_keeps_the_python_key_for_db_less_tests(self):
        client = self.make_client(Mock(side_effect=RuntimeError('no db')), fallback=True)
        for email in ('ali@x.test', 'ALÍ@x.test', 'al​i@x.test'):
            self.assertEqual(client.post('/forgot-password', json={'email': email}).status_code, 400)
        self.assertEqual(client.post('/forgot-password', json={'email': 'ali@x.test'}).status_code, 429)

    def test_kill_switch_restores_the_python_key_without_touching_the_database(self):
        connect = Mock(side_effect=AssertionError('database must not be used'))
        app = make_app({'AUTH_RATE_IDENTITY': 'python'}, clock=Clock(), connect=connect)
        client = app.test_client()
        for email in ('ali@x.test', 'ALÍ@x.test'):
            self.assertEqual(client.post('/forgot-password', json={'email': email}).status_code, 400)
        connect.assert_not_called()

    def test_identity_is_not_cached_across_requests(self):
        resolver = Mock(side_effect=[(9, 'w')] * 3 + [(None, 'w')])
        client = self.make_client(resolver)
        for _ in range(3):
            client.post('/forgot-password', json={'email': 'renamed@x.test'})
        self.assertEqual(client.post('/forgot-password', json={'email': 'renamed@x.test'}).status_code, 400)
        self.assertEqual(resolver.call_count, 4)

    def test_oversize_lone_surrogate_and_blank_addresses_never_resolve(self):
        resolver = Mock(return_value=(9, 'w'))
        client = self.make_client(resolver)
        big = 'a' + '​' * 5000 + '@x.test'
        self.assertEqual(client.post('/forgot-password', json={'email': big}).status_code, 400)
        self.assertEqual(client.post('/forgot-password', json={'email': '\ud800@x.test'}).status_code, 400)
        for body in ([], {'email': []}, {'email': 5}, {'email': '   '}, {}):
            client.post('/forgot-password', json=body)
        resolver.assert_not_called()

    def test_backstop_is_checked_before_any_database_work(self):
        resolver = Mock(return_value=(9, 'w'))
        client = self.make_client(resolver)
        burst(client, 120, url='/forgot-password', body={'email': 'x@x.test'})
        resolver.reset_mock()
        self.assertEqual(client.post('/forgot-password', json={'email': 'x@x.test'}).status_code, 429)
        resolver.assert_not_called()

    def test_resolve_identity_checks_collation_and_always_closes(self):
        for row, ok in (({'id': 7, 'weight': 'ABCD', 'collation_name': 'utf8mb4_unicode_ci'}, True),
                        ({'id': None, 'weight': 'ABCD', 'collation_name': 'utf8mb4_unicode_ci'}, True),
                        ({'id': 7, 'weight': 'ABCD', 'collation_name': 'utf8mb4_general_ci'}, False),
                        ({'id': 7, 'weight': 'ABCD', 'collation_name': None}, False),
                        ({'id': 7, 'weight': None, 'collation_name': 'utf8mb4_unicode_ci'}, False),
                        (None, False)):
            connection = Mock()
            connection.cursor.return_value.fetchone.return_value = row
            if ok:
                self.assertEqual(auth_rate_limit.resolve_identity(lambda: connection, 'a@x.test '),
                                 (row['id'], 'ABCD'))
            else:
                with self.assertRaises(Exception):
                    auth_rate_limit.resolve_identity(lambda: connection, 'a@x.test ')
            connection.cursor.return_value.close.assert_called_once()
            connection.close.assert_called_once()
            self.assertEqual(connection.cursor.return_value.execute.call_count, 1)  # one round trip
            self.assertEqual(connection.cursor.return_value.execute.call_args.args[1], ('a@x.test ', 'a@x.test'))


# ---------------------------------------------------------------------------------------------------------------------
# B) Real MariaDB (private test DB).  RED on base: Arabic collation-equal spellings land in different buckets.
# ---------------------------------------------------------------------------------------------------------------------
SOCKET = os.getenv('MAKKAH_W11_SOCKET', '')
DB = os.getenv('MAKKAH_W11_TEST_DB', 'makkah_tura_w11_test')
assert DB not in ('makkah_tura', 'makkah_tura_db', 'makkah_tura_staging'), 'refusing a non-test database'
# (letter, collation-equal letter) found with SELECT a = b COLLATE utf8mb4_unicode_ci on the private DB:
# HAMZA/HIGH HAMZA, MEEM/ARABIC SMALL LOW MEEM-like YEH BARREE group, WAW/SMALL WAW, YEH/SMALL YEH.
ARABIC_PAIRS = (('م', '۾'), ('و', 'ۥ'), ('ي', 'ۦ'), ('ء', 'ٴ'))


def db_connect():
    import mysql.connector
    return mysql.connector.connect(unix_socket=SOCKET, user='root', database=DB)


def db_available():
    if not SOCKET or not os.path.exists(SOCKET):
        return False
    try:
        db_connect().close()
        return True
    except Exception:
        return False


@unittest.skipUnless(db_available(), 'private MariaDB test database not available (MAKKAH_W11_SOCKET)')
class DbIdentityTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tag = secrets.token_hex(4)
        cls.ids = []
        conn = db_connect()
        cur = conn.cursor()
        cls.emails = {}
        for key, local in (('mim', 'م'), ('other', 'x')):
            email = f'r4{key}{cls.tag}{local}@release4.example.com'
            cur.execute("INSERT INTO users (name, email, password_hash, user_type, role) VALUES (%s,%s,%s,%s,%s)",
                        (f'r4-{key}-{cls.tag}', email, 'not-a-real-hash', 'visitor', 'user'))
            cls.ids.append(cur.lastrowid)
            cls.emails[key] = email
        conn.commit()
        conn.close()
        cls.mim_id, cls.other_id = cls.ids

    @classmethod
    def tearDownClass(cls):
        conn = db_connect()
        cur = conn.cursor()
        cur.execute('DELETE FROM users WHERE id IN (%s,%s)', cls.ids)  # only the rows this class created
        conn.commit()
        conn.close()

    def make_client(self, owner=None):
        app = make_app(clock=Clock(), connect=db_connect, read_user=lambda: (owner, None))
        app.config['AUTH_RATE_IDENTITY_TEST_FALLBACK'] = False  # the real path: a failure would be a 500
        return app.test_client()

    def test_the_chosen_pairs_really_are_collation_equal_and_python_splits_them(self):
        conn = db_connect()
        try:
            cur = conn.cursor()
            for a, b in ARABIC_PAIRS:
                cur.execute("SELECT %s = %s COLLATE utf8mb4_unicode_ci", (f'x{a}@t.test', f'x{b}@t.test'))
                self.assertEqual(cur.fetchone()[0], 1, (hex(ord(a)), hex(ord(b))))
                self.assertNotEqual(auth_rate_limit.canonical_email(f'x{a}@t.test'), auth_rate_limit.canonical_email(f'x{b}@t.test'),
                                    'premise: the Python approximation does not unify this pair')
        finally:
            conn.close()

    def test_resolve_identity_returns_equal_weights_for_equal_spellings_only(self):
        for a, b in ARABIC_PAIRS:
            ra = auth_rate_limit.resolve_identity(db_connect, f'zz{self.tag}{a}@t.test')
            rb = auth_rate_limit.resolve_identity(db_connect, f'zz{self.tag}{b}@t.test')
            self.assertEqual(ra, rb)
            self.assertIsNone(ra[0])
        self.assertNotEqual(auth_rate_limit.resolve_identity(db_connect, 'one@t.test')[1],
                            auth_rate_limit.resolve_identity(db_connect, 'two@t.test')[1])
        # trailing blanks and case are collation-equal as well
        self.assertEqual(auth_rate_limit.resolve_identity(db_connect, 'one@t.test'),
                         auth_rate_limit.resolve_identity(db_connect, 'one@t.test  '))

    def test_arabic_collation_equal_unknown_addresses_share_one_bucket_and_unrelated_do_not(self):
        for a, b in ARABIC_PAIRS:
            client = self.make_client()
            spellings = [f'q{self.tag}{a}@t.test', f'Q{self.tag}{b}@T.TEST', f' q{self.tag}{a}@t.test']
            for typed in spellings:
                self.assertEqual(client.post('/forgot-password', json={'email': typed}).status_code, 400, typed)
            self.assertEqual(client.post('/forgot-password', json={'email': f'q{self.tag}{b}@t.test'}).status_code, 429)
            self.assertEqual(client.post('/forgot-password', json={'email': f'q{self.tag}@t.test'}).status_code, 400)
            self.assertEqual(client.post('/forgot-password', json={'email': f'other{self.tag}{a}@t.test'}).status_code, 400)

    def test_known_account_is_keyed_by_id_across_arabic_spellings(self):
        client = self.make_client()
        stored = self.emails['mim']  # local part ends with U+0645
        variant = stored.replace('م', '۾')
        self.assertNotEqual(stored, variant)
        for typed in (stored, variant, stored.upper()):
            self.assertEqual(client.post('/forgot-password', json={'email': typed}).status_code, 400)
        self.assertEqual(client.post('/forgot-password', json={'email': variant}).status_code, 429)
        self.assertEqual(client.post('/forgot-password', json={'email': self.emails['other']}).status_code, 400)

    def test_signed_in_allowance_by_id_against_the_real_database(self):
        stored = self.emails['mim']
        variant = stored.replace('م', '۾')
        owner = {'id': self.mim_id, 'email': stored}
        client = self.make_client(owner)
        for _ in range(10):
            self.assertEqual(client.post('/login', json={'email': stored}).status_code, 401)
        self.assertEqual(client.post('/login', json={'email': variant}).status_code, 429)
        headers = {'Authorization': 'Bearer synthetic'}
        # the owner's token + a collation-equal spelling of the OWN address: same account by id -> allowance
        self.assertEqual(client.post('/login', json={'email': variant}, headers=headers).status_code, 401)
        # another account's token never gets it
        stranger = self.make_client({'id': self.other_id, 'email': self.emails['other']})
        for _ in range(10):
            stranger.post('/login', json={'email': stored})
        self.assertEqual(stranger.post('/login', json={'email': variant}, headers=headers).status_code, 429)

    def test_real_app_wiring_uses_the_database_identity(self):
        """The production app object passes connect=get_db_connection: Arabic spellings share the login bucket."""
        stored = self.emails['mim']
        variant = stored.replace('م', '۾')
        limiters = APP.app.extensions['auth_rate_limiters']
        with patch.object(APP, 'get_db_connection', db_connect), \
                patch.dict(APP.app.config, {'TESTING': True, 'AUTH_RATE_LIMIT_TEST_SKIP': False,
                                            'AUTH_RATE_IDENTITY_TEST_FALLBACK': False}):
            for group in limiters.values():
                for limiter in group.values():
                    limiter.entries.clear()
            try:
                client = APP.app.test_client()
                for typed in [stored, variant] * 5:
                    self.assertEqual(client.post('/login', json={'email': typed, 'password': 'wrong-r4'}).status_code, 401)
                self.assertEqual(client.post('/login', json={'email': variant, 'password': 'wrong-r4'}).status_code, 429)
                self.assertEqual(client.post('/login', json={'email': self.emails['other'], 'password': 'x'}).status_code, 401)
            finally:
                for group in limiters.values():
                    for limiter in group.values():
                        limiter.entries.clear()

    def test_extra_round_trip_latency_is_reported(self):
        samples = []
        for _ in range(30):
            started = time.perf_counter()
            auth_rate_limit.resolve_identity(db_connect, self.emails['mim'])
            samples.append((time.perf_counter() - started) * 1000)
        samples.sort()
        print('\n[release4 latency] resolve_identity incl. connect on the private DB: median %.2f ms, p95 %.2f ms, max %.2f ms'
              % (samples[len(samples) // 2], samples[int(len(samples) * .95) - 1], samples[-1]))
        self.assertLess(samples[len(samples) // 2], 250)


# ---------------------------------------------------------------------------------------------------------------------
# C) S-14 category allowlist.  RED on base: any free text is inserted.
# ---------------------------------------------------------------------------------------------------------------------
FORM_FIELDS = ('name', 'name_en', 'description', 'description_en', 'category', 'image', 'latitude', 'longitude', 'address',
               'address_en', 'national_address', 'national_address_en', 'building_number', 'district', 'district_en', 'city',
               'city_en', 'postal_code', 'additional_number', 'historical_info', 'historical_info_en')
ADMIN = {'id': 99, 'name': 'admin', 'email': 'a@x.test', 'role': 'admin'}


def flutter_payload(category, **extra):
    """Exactly what admin_dashboard_screen.dart sends: every controller's trimmed text, blanks as ''."""
    payload = {key: '' for key in FORM_FIELDS}
    payload.update(name='معلم اختبار', description='وصف', category=category, latitude='21.4225', longitude='39.8262')
    payload.update(extra)
    return payload


if __name__ == '__main__':
    unittest.main()
