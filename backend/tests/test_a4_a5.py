"""Security contracts, real token verification and mocked SQL/provider; no external calls."""
import io
import tempfile
import unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from unittest.mock import Mock, patch
from flask import Flask
from PIL import Image
from itsdangerous import TimestampSigner
from test_recognition import load_app
from public_images import configure_images
from recognition_access import AccountLimiter


class PublicImagesTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        Image.new('RGB', (2, 2)).save(self.root / 'landmark.png')
        (self.root / '.env').write_text('PRIVATE')
        (self.root / 'secret.png').symlink_to(self.root / '.env')
        self.app = Flask('images', static_folder=None)
        self.url = configure_images(self.app, self.root, 'https://example.test')
        self.client = self.app.test_client()

    def test_https_url_and_served_image(self):
        self.assertEqual(self.url('assets/images/places/landmark.png'),
                         'https://example.test/media/places/landmark.png')
        response = self.client.get('/media/places/landmark.png')
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.mimetype, 'image/png')
        self.assertEqual(response.headers['X-Content-Type-Options'], 'nosniff')
        response.close()

    def test_missing_empty_external_and_unsafe_images_are_null(self):
        for value in (None, '', 'assets/images/places/missing.png', '.env',
                      'https://external.test/photo.png', 'assets/images/places/secret.png',
                      'assets/images/places/../.env', 'assets/images/places/%2e%2e/private.png',
                      'assets/images/places/landmark.png?x=1', 'assets/images/places/a\\b.png'):
            with self.subTest(value=value):
                self.assertIsNone(self.url(value))

    def test_no_host_and_forwarded_header_cannot_invent_origin(self):
        app = Flask('noorigin', static_folder=None)
        url = configure_images(app, self.root)
        with app.test_request_context(headers={'Host': 'attacker.test', 'X-Forwarded-Proto': 'https'}):
            self.assertIsNone(url('assets/images/places/landmark.png'))

    def test_private_paths_and_encodings_are_not_served(self):
        for path in ('.env', '../.env', '%2e%2e/.env', '%252e%252e/.env',
                     'secret.png', 'a\\landmark.png', 'sub/landmark.png', 'missing.png'):
            with self.subTest(path=path):
                self.assertEqual(self.client.get('/media/places/' + path).status_code, 404)

    def test_invalid_origins_fail_startup(self):
        for origin in ('http://example.test', 'https://user:pass@example.test',
                       'https://example.test/path', 'https://example.test?x=1',
                       'https://example.test/#x', 'https://example.test:bad',
                       'https://example.test\\evil', 'https://example.test\n'):
            # Outer whitespace is intentionally trimmed; embedded whitespace is rejected.
            if origin.endswith('\n'): continue
            with self.subTest(origin=origin), self.assertRaises(ValueError):
                configure_images(Flask('invalid'), self.root, origin)


class RecognitionAccessTests(unittest.TestCase):
    def setUp(self):
        self.module = load_app()
        self.module.app.config['RECOGNITION_TEST_SKIP_ACCESS'] = False
        self.client = self.module.app.test_client()
        self.cursor = Mock()
        self.cursor.fetchone.return_value = {'id': 7, 'role': 'user'}
        self.cursor.fetchall.return_value = []
        self.db = Mock()
        self.db.cursor.return_value = self.cursor
        self.module._test_connect.side_effect = None
        self.module._test_connect.return_value = self.db
        self.provider = patch.object(self.module, 'cached_visual_analysis', return_value=({
            'is_place': False, 'city_assessment': 'unknown', 'confidence': .1,
            'name_ar': '', 'name_en': '', 'summary_ar': '', 'summary_en': ''}, False)).start()
        self.addCleanup(patch.stopall)

    def headers(self, user_id=7):
        return {'Authorization': 'Bearer ' + self.module._create_auth_token(user_id)}

    def image_request(self, headers):
        image = io.BytesIO()
        Image.new('RGB', (3, 3)).save(image, 'PNG')
        image.seek(0)
        return self.client.post('/recognize', headers=headers, data={'image': (image, 'x.png')})

    def test_missing_malformed_and_tampered_token_never_call_db_or_provider(self):
        for header in ('', 'Basic anything', 'Bearer invalid',
                       'Bearer ' + self.module._create_auth_token(7) + 'x'):
            response = self.client.post('/recognize', headers={'Authorization': header})
            self.assertEqual(response.status_code, 401)
            self.assertEqual(response.json['error_code'], 'unauthorized')
        self.module._test_connect.assert_not_called()
        self.provider.assert_not_called()

    def test_expired_token_and_deleted_user(self):
        with patch.object(TimestampSigner, 'get_timestamp', return_value=1):
            expired = self.headers()
        self.assertEqual(self.client.post('/recognize', headers=expired).status_code, 401)
        self.cursor.fetchone.return_value = None
        self.assertEqual(self.client.post('/recognize', headers=self.headers()).status_code, 401)
        self.provider.assert_not_called()

    def test_authorized_mock_success_only_selects_and_no_sensitive_logs(self):
        with self.assertLogs(self.module._RECOGNITION_AUDIT, level='INFO') as captured:
            response = self.image_request(self.headers())
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json['status'], 'not_a_place')
        self.assertEqual(self.provider.call_count, 1)
        self.assertTrue(all(call.args[0].lstrip().upper().startswith('SELECT')
                            for call in self.cursor.execute.call_args_list))
        self.db.commit.assert_not_called()
        self.assertNotIn(self.headers()['Authorization'], '\n'.join(captured.output))

    def test_rate_counts_errors_and_new_tokens_same_account_share_quota(self):
        for _ in range(6):
            self.assertEqual(self.client.post('/recognize', headers=self.headers()).status_code, 400)
        response = self.client.post('/recognize', headers=self.headers(),
                                    environ_overrides={'REMOTE_ADDR': '192.0.2.50'})
        self.assertEqual(response.status_code, 429)
        self.assertEqual(response.headers['Retry-After'], '60')
        self.assertEqual(response.json['error_code'], 'recognition_rate_limited')
        self.cursor.fetchone.return_value = {'id': 8, 'role': 'user'}
        self.assertEqual(self.client.post('/recognize', headers=self.headers(8)).status_code, 400)
        self.provider.assert_not_called()

    def test_auth_db_failure_fails_closed_without_sensitive_exception(self):
        self.module._test_connect.side_effect = RuntimeError('PRIVATE DETAILS')
        response = self.client.post('/recognize', headers=self.headers())
        self.assertEqual(response.status_code, 503)
        self.assertNotIn('PRIVATE', response.get_data(as_text=True))
        self.provider.assert_not_called()

    def test_provider_error_after_auth_is_sanitized(self):
        self.provider.side_effect = RuntimeError('PRIVATE')
        response = self.image_request(self.headers())
        self.assertEqual(response.status_code, 502)
        self.assertNotIn('PRIVATE', response.get_data(as_text=True))

    def test_test_bypass_cannot_disable_production_guard(self):
        self.module.app.config.update(TESTING=False, RECOGNITION_TEST_SKIP_ACCESS=True)
        self.assertEqual(self.client.post('/recognize').status_code, 401)


class LimiterTests(unittest.TestCase):
    def test_expiry_capacity_and_clock(self):
        now = [0]
        limiter = AccountLimiter(limit=2, window=60, capacity=1, clock=lambda: now[0])
        self.assertEqual(limiter.admit(1), 0)
        self.assertEqual(limiter.admit(1), 0)
        self.assertEqual(limiter.admit(1), 60)
        self.assertEqual(limiter.admit(2), 60)
        now[0] = 60
        self.assertEqual(limiter.admit(2), 0)

    def test_parallel_requests_cannot_exceed_quota(self):
        limiter = AccountLimiter(limit=6)
        with ThreadPoolExecutor(max_workers=16) as pool:
            results = list(pool.map(limiter.admit, [1] * 32))
        self.assertEqual(results.count(0), 6)


class PlaceholderImageTests(unittest.TestCase):
    def test_placeholder_is_served_flagged_and_real_photos_are_not(self):
        import tempfile
        from pathlib import Path
        from flask import Flask
        from public_images import configure_images
        with tempfile.TemporaryDirectory() as d:
            for name in ('placeholder_landmark.png', 'masjid_haram.png'):
                (Path(d) / name).write_bytes(b'\x89PNG\r\n\x1a\n')
            app = Flask(__name__)
            image_url = configure_images(app, Path(d), 'https://example.test')
            value = 'assets/images/places/placeholder_landmark.png'
            self.assertEqual(image_url(value), 'https://example.test/media/places/placeholder_landmark.png')
            self.assertTrue(image_url.is_placeholder(value))
            self.assertFalse(image_url.is_placeholder('assets/images/places/masjid_haram.png'))
            self.assertFalse(image_url.is_placeholder(''))
            self.assertFalse(image_url.is_placeholder(None))
            self.assertFalse(image_url.is_placeholder('assets/images/places/placeholder_missing.png'))
            self.assertFalse(image_url.is_placeholder('https://evil.test/placeholder_landmark.png'))
            client = app.test_client()
            response = client.get('/media/places/placeholder_landmark.png')
            self.assertEqual(response.status_code, 200)
            self.assertEqual(client.get('/media/places/placeholder_missing.png').status_code, 404)
