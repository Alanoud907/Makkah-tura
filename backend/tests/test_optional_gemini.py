"""Startup and unavailable-recognition regressions, without external services."""
import importlib.util
import io
import os
from pathlib import Path
import socket
import sys
import unittest
from unittest.mock import Mock, patch

from PIL import Image

BACKEND = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(BACKEND))


class OptionalGeminiTests(unittest.TestCase):
    def load_app(self, key=None, secret='offline-test-secret'):
        environment = {'APP_ENV': 'production', 'APP_SECRET_KEY': secret}
        if key is not None:
            environment['GEMINI_API_KEY'] = key
        provider = Mock()
        database = Mock(side_effect=AssertionError('Real database forbidden'))
        with patch.dict(os.environ, environment, clear=True), patch('dotenv.load_dotenv'), \
                patch('google.genai.Client', return_value=provider) as constructor, \
                patch('mysql.connector.connect', database), \
                patch('database.get_db_connection', database), \
                patch.object(socket.socket, 'connect', side_effect=AssertionError('Network forbidden')):
            spec = importlib.util.spec_from_file_location('optional_gemini_app', BACKEND / 'app.py')
            module = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(module)
        module.app.config['TESTING'] = True
        module.app.config.update(TESTING=True, RECOGNITION_TEST_SKIP_ACCESS=True)
        return module, constructor, provider, database

    def image_request(self, client):
        image = io.BytesIO()
        Image.new('RGB', (8, 8), 'white').save(image, format='PNG')
        image.seek(0)
        return client.post('/recognize', data={'image': (image, 'offline.png')})

    def test_production_starts_with_missing_empty_or_whitespace_key(self):
        for key in (None, '', '   '):
            with self.subTest(key_state='missing' if key is None else 'blank'):
                module, constructor, _, database = self.load_app(key)
                self.assertIsNone(module.client)
                constructor.assert_not_called()
                database.assert_not_called()

    def test_unconfigured_recognition_returns_safe_json_503_before_services(self):
        module, constructor, provider, database = self.load_app()
        with patch.object(module, 'cached_visual_analysis') as analysis:
            response = self.image_request(module.app.test_client())
        self.assertEqual(response.status_code, 503)
        self.assertTrue(response.is_json)
        self.assertEqual(response.get_json(), {
            'success': False,
            'error': 'خدمة التعرف غير متاحة مؤقتًا / Recognition service is temporarily unavailable',
            'error_code': 'provider_not_configured',
        })
        self.assertNotIn('offline-test-secret', response.get_data(as_text=True))
        self.assertNotIn('GEMINI_API_KEY', response.get_data(as_text=True))
        constructor.assert_not_called()
        provider.models.generate_content.assert_not_called()
        analysis.assert_not_called()
        database.assert_not_called()

    def test_health_and_database_readiness_do_not_require_gemini(self):
        module, _, _, database = self.load_app()
        connection = Mock()
        connection.is_connected.return_value = True
        connection.cursor.return_value.fetchone.return_value = (1,)
        with patch.object(module, 'get_db_connection', return_value=connection), \
                patch.object(module, '_read_places', return_value=[]):
            client = module.app.test_client()
            health = client.get('/health')
            self.assertEqual(health.status_code, 200)
            self.assertIs(health.json['recognition_ready'], False)
            self.assertIs(health.json['database_ready'], True)
            self.assertEqual(client.get('/ready').status_code, 200)
            self.assertEqual(client.get('/places').json, {'success': True, 'places': []})
        database.assert_not_called()

    def test_configured_recognition_keeps_provider_flow(self):
        module, constructor, provider, database = self.load_app('offline-test-key')
        constructor.assert_called_once_with(api_key='offline-test-key')
        self.assertIs(module.client, provider)
        connection = Mock()
        connection.cursor.return_value.fetchall.return_value = []
        # Recognition captures its connector at registration; replace that stub,
        # never the real database driver.
        database.side_effect = None
        database.return_value = connection
        with patch.object(module, 'cached_visual_analysis', return_value=(
                    {'is_place': False, 'city_assessment': 'unknown', 'confidence': 0.1}, False
                )) as analysis:
            response = self.image_request(module.app.test_client())
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json['status'], 'not_a_place')
        self.assertIs(response.json['identity_verified'], False)
        self.assertIs(analysis.call_args.args[0], provider)
        analysis.assert_called_once()
        database.assert_called_once_with()

    def test_request_validation_still_precedes_unavailable_service(self):
        module, _, _, database = self.load_app()
        client = module.app.test_client()
        self.assertEqual(client.post('/recognize').status_code, 400)
        response = client.post('/recognize', data={'image': (io.BytesIO(b'not an image'), 'bad.png')})
        self.assertEqual(response.status_code, 400)
        database.assert_not_called()

    def test_missing_authentication_secret_still_fails_startup(self):
        with self.assertRaisesRegex(ValueError, 'APP_SECRET_KEY'):
            self.load_app(secret='')


if __name__ == '__main__':
    unittest.main()
