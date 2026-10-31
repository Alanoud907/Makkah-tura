"""The recognition diagnostics line: useful codes and timings, never images, coordinates, users, keys or provider text."""
import io
import json
import unittest
from unittest.mock import Mock

import httpx
from google.genai.errors import APIError
from PIL import Image

import test_optional_gemini as base

LOADER = base.OptionalGeminiTests('test_production_starts_with_missing_empty_or_whitespace_key')
FAKE_KEY = 'AQ.offline-fake-key_0123456789'
HARAM = dict(id=6, name='المسجد الحرام', name_en='Masjid al-Haram', category='دينية', latitude=21.4245589, longitude=39.8248709)
FREE_TEXT = 'ZZSECRETPROVIDERTEXT'


def analysis(name_ar='', name_en='Masjid al-Haram', **extra):
    return dict(is_place=True, city_assessment='makkah', confidence=0.93, name_ar=name_ar, name_en=name_en,
                summary_ar=FREE_TEXT, summary_en=FREE_TEXT, **extra)


class AuditTests(unittest.TestCase):
    def setUp(self):
        self.module, _, self.provider, self.database = LOADER.load_app(FAKE_KEY)
        connection = Mock()
        connection.cursor.return_value.fetchall.return_value = [HARAM]
        connection.is_connected.return_value = True
        self.database.side_effect = None
        self.database.return_value = connection
        self.provider.models.generate_content.return_value = Mock(text=json.dumps(analysis()))
        self.module._RECOGNITION_CACHE.clear()
        self.client = self.module.app.test_client()

    def post(self, **form):
        data = io.BytesIO()
        Image.new('RGB', (64, 48), (180, 160, 120)).save(data, 'JPEG')
        data.seek(0)
        with self.assertLogs('makkah.recognition', level='INFO') as logs:
            response = self.client.post('/recognize', data=dict(image=(data, 'p.jpg'), contract_version='2', **form))
        return response, ' '.join(logs.output)

    def test_success_line_has_codes_and_timings_and_no_sensitive_values(self):
        response, log = self.post(photo_latitude='21.422487', photo_longitude='39.826206', location_source='photo_location')
        self.assertEqual(response.status_code, 200)
        for expected in ('result=makkah_scene', 'contract=2', 'outcome=candidate', 'name_match=exact', 'confidence=0.93',
                         'cache_hit=false', 'provider_ms=', 'total_ms=', 'has_location=true', 'location_source=photo_location',
                         'location_manual'):
            self.assertIn(expected, log)
        for forbidden in (FAKE_KEY, FREE_TEXT, '21.422487', '39.826206', 'p.jpg', 'Masjid', 'المسجد', 'Bearer', 'password'):
            self.assertNotIn(forbidden, log)

    def test_needs_location_reports_no_location_and_the_candidate_outcome(self):
        response, log = self.post()
        self.assertEqual(response.get_json()['status'], 'needs_location')
        for expected in ('result=needs_location', 'outcome=candidate', 'no_location', 'coordinates_unconfirmed',
                         'has_location=false'):
            self.assertIn(expected, log)

    def test_second_identical_image_is_a_cache_hit_with_one_provider_call(self):
        data = io.BytesIO()
        Image.new('RGB', (64, 48), (10, 20, 30)).save(data, 'JPEG')
        raw = data.getvalue()
        lines = []
        for _ in range(2):
            with self.assertLogs('makkah.recognition', level='INFO') as logs:
                self.client.post('/recognize', data=dict(image=(io.BytesIO(raw), 'p.jpg'), contract_version='2'))
            lines.append(' '.join(logs.output))
        self.assertIn('cache_hit=false', lines[0])
        self.assertIn('cache_hit=true', lines[1])
        self.assertEqual(self.provider.models.generate_content.call_count, 1)

    def test_unmatched_name_logs_the_code_not_the_name(self):
        self.provider.models.generate_content.return_value = Mock(text=json.dumps(analysis(name_en='Kaaba')))
        response, log = self.post()
        self.assertEqual(response.status_code, 200)
        self.assertIn('outcome=unverified', log)
        self.assertIn('name_no_match', log)
        self.assertIn('name_match=none', log)
        self.assertNotIn('Kaaba', log)

    def test_provider_failures_log_codes_only(self):
        cases = [(APIError(504, {'error': {'message': FREE_TEXT, 'status': 'DEADLINE_EXCEEDED'}}), 'provider_timeout', 'provider_code=504'),
                 (APIError(503, {'error': {'message': FREE_TEXT, 'status': 'UNAVAILABLE'}}), 'provider_busy', 'provider_code=503'),
                 (httpx.ReadTimeout('t'), 'provider_timeout', None), (httpx.ConnectError('c'), 'provider_network', None)]
        for error, code, extra in cases:
            with self.subTest(code=code, error=type(error).__name__):
                self.module._RECOGNITION_CACHE.clear()
                self.provider.models.generate_content.side_effect = error
                response, log = self.post()
                self.assertEqual(response.status_code, 503)
                self.assertIn('result=provider_error', log)
                self.assertIn(f'error_code={code}', log)
                self.assertIn('provider_ms=', log)
                if extra:
                    self.assertIn(extra, log)
                self.assertNotIn(FREE_TEXT, log)
                self.assertNotIn(FAKE_KEY, log)

    def test_values_are_sanitised_and_the_line_stays_short(self):
        with self.assertLogs('makkah.recognition', level='INFO') as logs:
            self.module.audit_recognition(result='ok\nforged=1 name=سري', reasons=['A b', 'x;y'], long='x' * 500, none=None)
        line = logs.output[0]
        self.assertEqual(line.count('\n'), 0)
        self.assertNotIn('سري', line)
        self.assertNotIn('forged=1 ', line.split('result=')[1].split(' ')[1] + ' ')
        self.assertLess(len(line), 200)
        self.assertNotIn('none=', line)

    def test_v1_requests_are_logged_without_an_identity_block(self):
        data = io.BytesIO()
        Image.new('RGB', (64, 48)).save(data, 'JPEG')
        data.seek(0)
        with self.assertLogs('makkah.recognition', level='INFO') as logs:
            response = self.client.post('/recognize', data=dict(image=(data, 'p.jpg')))
        self.assertEqual(response.status_code, 200)
        log = ' '.join(logs.output)
        self.assertIn('contract=1', log)
        self.assertNotIn('outcome=', log)


if __name__ == '__main__':
    unittest.main()
