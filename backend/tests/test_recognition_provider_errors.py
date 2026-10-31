"""Key validation, health reporting and provider-error mapping. Fake provider, no network."""
import io
import json
import unittest
from unittest.mock import Mock, patch

import httpx
from google.genai.errors import APIError
from PIL import Image

import test_optional_gemini as base

LOADER = base.OptionalGeminiTests('test_production_starts_with_missing_empty_or_whitespace_key')
# Looks like a key but is not one: the tests never use a real credential.
FAKE_KEY = 'AQ.offline-fake-key_0123456789'


def api_error(code, message='x', status=''):
    return APIError(code, {'error': {'message': message, 'status': status}})


class KeyValidationTests(unittest.TestCase):
    def test_key_shapes(self):
        module, *_ = LOADER.load_app(FAKE_KEY)
        shape = module.gemini_key_format
        self.assertEqual(shape(''), 'missing')
        self.assertEqual(shape(None), 'missing')
        self.assertEqual(shape(FAKE_KEY), 'valid')
        for bad in ('ضع المفتاح هنا', 'has space inside-key-0123456789', 'short', 'مفتاح' * 20,
                    FAKE_KEY + '\n', FAKE_KEY + '!', 'x' * 201):
            self.assertEqual(shape(bad), 'invalid', bad)

    def test_invalid_key_disables_recognition_without_leaking_it(self):
        placeholder = 'ضع هنا مفتاح الخدمة السري الخاص بك'
        with self.assertLogs('optional_gemini_app', level='WARNING') as logs:
            module, constructor, _, database = LOADER.load_app(placeholder)
        self.assertIsNone(module.client)
        constructor.assert_not_called()
        self.assertEqual(module.gemini_key_state, 'invalid')
        self.assertNotIn(placeholder, '\n'.join(logs.output))
        self.assertIn(str(len(placeholder)), '\n'.join(logs.output))
        response = LOADER.image_request(module.app.test_client())
        self.assertEqual(response.status_code, 503)
        self.assertEqual(response.get_json()['error_code'], 'provider_not_configured')
        self.assertNotIn(placeholder, response.get_data(as_text=True))
        database.assert_not_called()

    def test_health_distinguishes_missing_invalid_and_valid_shapes(self):
        cases = [(None, 'missing', False), ('bad key with spaces', 'invalid', False), (FAKE_KEY, 'valid', True)]
        for key, shape, ready in cases:
            with self.subTest(shape=shape):
                module, *_ = LOADER.load_app(key)
                connection = Mock()
                connection.is_connected.return_value = True
                with patch.object(module, 'get_db_connection', return_value=connection):
                    body = module.app.test_client().get('/health').get_json()
                self.assertEqual(body['recognition_key_format'], shape)
                self.assertIs(body['recognition_ready'], ready)
                self.assertEqual(body['recognition_provider'], 'unverified')
                self.assertNotIn(FAKE_KEY, json.dumps(body))


class ProviderErrorTests(unittest.TestCase):
    def setUp(self):
        self.module, self.constructor, self.provider, self.database = LOADER.load_app(FAKE_KEY)
        connection = Mock()
        connection.cursor.return_value.fetchall.return_value = []
        connection.is_connected.return_value = True
        self.database.side_effect = None
        self.database.return_value = connection
        self.client = self.module.app.test_client()

    def post(self, error=None, result=None):
        analysis = {'is_place': False, 'city_assessment': 'unknown', 'confidence': 0.1,
                    'name_ar': '', 'name_en': '', 'summary_ar': '', 'summary_en': ''}
        effect = error if error is not None else None
        with patch.object(self.module, 'cached_visual_analysis',
                          side_effect=effect, return_value=(result or analysis, False)):
            return LOADER.image_request(self.client)

    def health(self):
        return self.client.get('/health').get_json()

    def assert_error(self, response, status, code):
        self.assertEqual(response.status_code, status)
        body = response.get_json()
        self.assertFalse(body['success'])
        self.assertEqual(body['error_code'], code)
        self.assertNotIn(FAKE_KEY, response.get_data(as_text=True))
        self.assertNotIn('Traceback', response.get_data(as_text=True))
        return body

    def test_rejected_key_codes(self):
        cases = [api_error(401), api_error(403), api_error(400, 'API key not valid. Please pass a valid API key.', 'INVALID_ARGUMENT'),
                 api_error(400, 'x', 'API_KEY_INVALID')]
        for error in cases:
            with self.subTest(code=error.code, status=error.status):
                self.module._PROVIDER_STATE['value'] = 'unverified'
                self.assert_error(self.post(error), 503, 'provider_key_rejected')
                health = self.health()
                self.assertIs(health['recognition_ready'], False)
                self.assertEqual(health['recognition_provider'], 'key_rejected')

    def test_model_unavailable(self):
        body = self.assert_error(self.post(api_error(404)), 503, 'provider_model_unavailable')
        self.assertEqual(body['provider_code'], 404)
        self.assertEqual(self.health()['recognition_provider'], 'model_unavailable')
        self.assertIs(self.health()['recognition_ready'], False)

    def test_rate_limit_has_retry_after_and_keeps_health(self):
        response = self.post(api_error(429))
        self.assert_error(response, 429, 'provider_rate_limited')
        self.assertEqual(response.headers['Retry-After'], '10')
        self.assertIs(self.health()['recognition_ready'], True)

    def test_other_provider_failures(self):
        self.assert_error(self.post(api_error(400, 'Invalid image')), 503, 'provider_bad_request')
        for code in (500, 503):
            response = self.post(api_error(code))
            self.assert_error(response, 503, 'provider_busy')
            self.assertEqual(response.headers['Retry-After'], '10')
        self.assertNotIn('Retry-After', self.post(api_error(502)).headers)
        self.assertIs(self.health()['recognition_ready'], True)

    def test_gateway_timeout_is_a_timeout_not_busy(self):
        for code in (408, 504):
            response = self.post(api_error(code, 'Deadline expired', 'DEADLINE_EXCEEDED'))
            body = self.assert_error(response, 503, 'provider_timeout')
            self.assertEqual(body['provider_code'], code)
            self.assertEqual(response.headers['Retry-After'], '10')
        self.assertIs(self.health()['recognition_ready'], True)
        self.assertEqual(self.health()['recognition_provider'], 'unverified')

    def test_network_and_timeout(self):
        self.assert_error(self.post(httpx.ReadTimeout('t')), 503, 'provider_timeout')
        self.assert_error(self.post(httpx.ConnectError('c')), 503, 'provider_network')

    def test_request_setup_errors_are_configuration_errors_not_502(self):
        error = UnicodeEncodeError('ascii', 'مفتاح', 0, 3, 'ordinal not in range(128)')
        body = self.assert_error(self.post(error), 503, 'provider_not_configured')
        self.assertNotIn('مفتاح', json.dumps(body, ensure_ascii=False))
        self.assert_error(self.post(httpx.InvalidURL('bad')), 503, 'provider_not_configured')

    def test_unexpected_and_invalid_provider_output_stay_502(self):
        self.assert_error(self.post(RuntimeError('boom')), 502, 'analysis_failed')
        self.assert_error(self.post(ValueError('Invalid provider output')), 502, 'analysis_failed')

    def test_pending_analysis(self):
        self.assert_error(self.post(self.module.RecognitionPendingError()), 503, 'analysis_pending')

    def test_input_errors_carry_codes(self):
        response = self.client.post('/recognize', data={})
        self.assert_error(response, 400, 'invalid_request')
        bad = self.client.post('/recognize', data={'image': (io.BytesIO(b'not an image'), 'x.png')})
        self.assert_error(bad, 400, 'invalid_request')

    def test_success_marks_provider_verified_and_recovers_health(self):
        self.post(api_error(401))
        self.assertEqual(self.health()['recognition_provider'], 'key_rejected')
        ok = self.post()
        self.assertEqual(ok.status_code, 200)
        health = self.health()
        self.assertEqual(health['recognition_provider'], 'verified')
        self.assertIs(health['recognition_ready'], True)

    def test_success_responses_are_unchanged_for_v1_and_v2(self):
        v1 = self.post().get_json()
        self.assertEqual(v1['status'], 'not_a_place')
        self.assertNotIn('error_code', v1)
        self.assertNotIn('contract_version', v1)
        image = io.BytesIO()
        Image.new('RGB', (8, 8), 'white').save(image, format='PNG')
        image.seek(0)
        with patch.object(self.module, 'cached_visual_analysis', return_value=(
                {'is_place': False, 'city_assessment': 'unknown', 'confidence': 0.1}, False)):
            v2 = self.client.post('/recognize', data={'image': (image, 'a.png'), 'contract_version': '2'}).get_json()
        self.assertEqual(v2['contract_version'], 2)
        self.assertNotIn('error_code', v2)


if __name__ == '__main__':
    unittest.main()
