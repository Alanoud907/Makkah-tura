"""Offline route regressions. No real keys, model calls, or database connections."""
import importlib.util
import io
import json
import math
import os
from pathlib import Path
import socket
import sys
import unittest
from unittest.mock import Mock, patch

from PIL import Image

BACKEND = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(BACKEND))


def load_app():
    # Patch before importing the real application: do not load local secrets.
    connect = Mock(side_effect=AssertionError('Real database forbidden'))
    with patch.dict(os.environ, {
        'GEMINI_API_KEY': 'offline-test-key',
        'APP_SECRET_KEY': 'offline-test-secret',
    }, clear=True), patch('dotenv.load_dotenv'), patch(
        'google.genai.Client', return_value=Mock()
    ), patch.object(socket.socket, 'connect', side_effect=AssertionError('Network forbidden')), patch(
        'database.get_db_connection', connect
    ):
        spec = importlib.util.spec_from_file_location('recognition_app_under_test', BACKEND / 'app.py')
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        module._test_connect = connect
    module.app.config.update(TESTING=True, RECOGNITION_TEST_SKIP_ACCESS=True)
    return module


APP = load_app()


class ReadOnlyCursor:
    def __init__(self, rows):
        self.rows = rows
        self.closed = False

    def execute(self, sql, params=None):
        if not sql.lstrip().upper().startswith('SELECT'):
            raise AssertionError('Database writes forbidden in these tests')
        self.sql = sql

    def fetchall(self):
        if 'place_images' in self.sql:
            return []
        return [dict(row) for row in self.rows]

    def close(self):
        self.closed = True


class ReadOnlyConnection:
    def __init__(self, rows):
        self.q = ReadOnlyCursor(rows)
        self.closed = False

    def cursor(self, **kwargs):
        return self.q

    def close(self):
        self.closed = True


class RecognitionRouteTests(unittest.TestCase):
    def setUp(self):
        self.network = patch.object(socket.socket, 'connect', side_effect=AssertionError('Network forbidden'))
        self.network.start()
        self.addCleanup(self.network.stop)
        self.environment = patch.dict(os.environ, {'MAKKAH_SCOPE_RADIUS_KM': '30'})
        self.environment.start()
        self.addCleanup(self.environment.stop)
        self.rows = []
        self.connections = []

        def connect():
            connection = ReadOnlyConnection(self.rows)
            self.connections.append(connection)
            return connection

        self.db = APP._test_connect
        self.db.reset_mock()
        self.db.side_effect = connect
        patch.object(APP, 'get_db_connection', self.db).start()
        self.addCleanup(patch.stopall)
        self.analysis = {
            'is_place': True, 'city_assessment': 'makkah', 'confidence': 0.99,
            'name_ar': 'UNVERIFIED_NAME', 'name_en': 'UNVERIFIED_NAME',
            'summary_ar': 'UNVERIFIED_NAME offers invented services',
            'summary_en': 'UNVERIFIED_NAME offers invented services',
        }
        self.provider = patch.object(
            APP, 'cached_visual_analysis', side_effect=lambda *args: (dict(self.analysis), False)
        ).start()
        APP.app.config['TESTING'] = True
        self.client = APP.app.test_client()
        image = io.BytesIO()
        Image.new('RGB', (8, 8), 'white').save(image, format='PNG')
        self.image = image.getvalue()

    def post(self, location=True, image=True, **extra):
        data = {}
        if image:
            data['image'] = (io.BytesIO(self.image), 'offline.png')
        if location:
            data.update(photo_latitude='21.422487', photo_longitude='39.826206', location_source='capture_gps')
        data.update(extra)
        return self.client.post('/recognize', data=data)

    def assert_unverified_scene(self, response):
        self.assertEqual(response.status_code, 200)
        data = response.get_json()
        self.assertEqual(data['status'], 'makkah_scene')
        self.assertIs(data.get('identity_verified'), False)
        self.assertIsNone(data.get('place'))
        self.assertIsNone(data.get('place_id'))
        self.assertEqual(data['source'], 'unverified')
        self.assertNotIn('UNVERIFIED_NAME', json.dumps(data))
        self.assertIn('غير مؤكد', data['description_ar'])
        self.assertIn('unverified', data['description_en'].lower())

    def test_high_confidence_unlisted_name_is_not_a_verified_identity(self):
        self.assert_unverified_scene(self.post())

    def test_unknown_city_cannot_become_a_verified_name_with_gps(self):
        self.analysis['city_assessment'] = 'unknown'
        self.assert_unverified_scene(self.post())

    def test_catalog_name_match_is_not_independent_visual_evidence(self):
        self.rows = [{'id': 7, 'name': 'UNVERIFIED_NAME', 'name_en': '',
                      'latitude': 21.422487, 'longitude': 39.826206, 'city': 'مكة'}]
        self.assert_unverified_scene(self.post())

    def test_catalog_match_without_capture_location_does_not_bypass_policy(self):
        self.rows = [{'id': 7, 'name': 'UNVERIFIED_NAME', 'name_en': '',
                      'latitude': 21.422487, 'longitude': 39.826206, 'city': 'مكة'}]
        data = self.post(location=False).get_json()
        self.assertEqual(data['status'], 'needs_location')
        self.assertIs(data.get('identity_verified'), False)
        self.assertNotIn('UNVERIFIED_NAME', json.dumps(data))

    def test_unlisted_name_without_location_still_requests_location(self):
        self.assertEqual(self.post(location=False).get_json()['status'], 'needs_location')

    def test_low_confidence_preserves_an_explicitly_unverified_general_scene(self):
        self.analysis.update(confidence=0.2, name_ar='', name_en='')
        self.assert_unverified_scene(self.post())

    def test_v2_capture_gps_metadata_is_validated_and_returned(self):
        response = self.post(
            metadata_version='2', capture_mode='camera',
            location_accuracy_m='8.5',
            location_timestamp='2026-10-22T01:02:03+03:00',
            location_precision='precise',
        )
        self.assert_unverified_scene(response)
        self.assertEqual(response.get_json()['location_metadata'], {
            'version': 2, 'capture_mode': 'camera', 'accuracy_m': 8.5,
            'measured_at': '2026-10-21T22:02:03Z', 'precision': 'precise',
        })

    def test_reduced_or_low_accuracy_never_claims_precise_identity(self):
        response = self.post(
            metadata_version='2', capture_mode='camera',
            location_accuracy_m='850',
            location_timestamp='2026-10-22T01:02:03Z',
            location_precision='reduced',
        )
        self.assert_unverified_scene(response)
        metadata = response.get_json()['location_metadata']
        self.assertEqual(metadata['accuracy_m'], 850.0)
        self.assertEqual(metadata['precision'], 'reduced')

    def test_gallery_cannot_be_attributed_to_current_device_gps(self):
        response = self.post(metadata_version='2', capture_mode='gallery')
        self.assertEqual(response.status_code, 400)
        self.provider.assert_not_called()

    def test_gallery_without_photo_location_remains_unlocated(self):
        response = self.post(
            location=False, metadata_version='2', capture_mode='gallery'
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.get_json()['status'], 'needs_location')

    def test_invalid_v2_accuracy_is_rejected_before_provider(self):
        for accuracy in ['0', '-1', 'nan', 'inf', '100001']:
            with self.subTest(accuracy=accuracy):
                response = self.post(
                    metadata_version='2', capture_mode='camera',
                    location_accuracy_m=accuracy,
                    location_timestamp='2026-10-22T01:02:03Z',
                    location_precision='unknown',
                )
                self.assertEqual(response.status_code, 400)
        self.provider.assert_not_called()

    def test_v2_timestamp_requires_timezone(self):
        response = self.post(
            metadata_version='2', capture_mode='camera',
            location_timestamp='2026-10-22T01:02:03',
            location_precision='unknown',
        )
        self.assertEqual(response.status_code, 400)
        self.provider.assert_not_called()

    def test_v2_capture_gps_requires_time_and_precision_status(self):
        response = self.post(metadata_version='2', capture_mode='camera')
        self.assertEqual(response.status_code, 400)
        self.provider.assert_not_called()

    def test_manual_photo_location_cannot_claim_gps_measurement_metadata(self):
        response = self.post(
            metadata_version='2', capture_mode='gallery',
            location_source='photo_location', location_accuracy_m='5',
            location_timestamp='2026-10-22T01:02:03Z',
            location_precision='precise',
        )
        self.assertEqual(response.status_code, 400)
        self.provider.assert_not_called()

    def test_legacy_location_contract_remains_accepted(self):
        response = self.post()
        self.assert_unverified_scene(response)
        self.assertIsNone(response.get_json()['location_metadata'])

    def test_cached_provider_output_cannot_bypass_identity_policy(self):
        self.provider.side_effect = lambda *args: (dict(self.analysis), True)
        response = self.post()
        self.assert_unverified_scene(response)
        self.assertTrue(response.get_json()['analysis_cached'])

    def test_database_outage_still_allows_only_unverified_description(self):
        self.db.side_effect = RuntimeError('offline fake database unavailable')
        response = self.post()
        self.assert_unverified_scene(response)
        self.assertFalse(response.get_json()['database_available'])

    def test_missing_image_rejected_before_provider_or_database(self):
        self.assertEqual(self.post(image=False).status_code, 400)
        self.provider.assert_not_called()
        self.db.assert_not_called()

    def test_invalid_image_rejected_before_provider(self):
        self.image = b'not an image'
        self.assertEqual(self.post().status_code, 400)
        self.provider.assert_not_called()

    def test_invalid_coordinates_rejected_before_provider(self):
        self.assertEqual(self.post(photo_latitude='nan').status_code, 400)
        self.provider.assert_not_called()

    def test_outside_capture_location_rejected_before_provider(self):
        data = self.post(photo_latitude='21.5433', photo_longitude='39.1728').get_json()
        self.assertEqual(data['status'], 'outside_makkah')
        self.provider.assert_not_called()

    def test_outside_visual_assessment_preserved(self):
        self.analysis['city_assessment'] = 'outside'
        self.assertEqual(self.post().get_json()['status'], 'outside_makkah')

    def test_non_place_response_preserved(self):
        self.analysis['is_place'] = False
        self.assertEqual(self.post().get_json()['status'], 'not_a_place')

    def test_read_only_database_resources_are_closed(self):
        self.post()
        self.assertTrue(self.connections)
        self.assertTrue(all(c.closed and c.q.closed for c in self.connections))

    def test_public_empty_places_and_heritage_contracts_preserved(self):
        for path, key in [('/places', 'places'), ('/heritage', 'items')]:
            with self.subTest(path=path):
                response = self.client.get(path)
                self.assertEqual(response.status_code, 200)
                self.assertTrue(response.get_json()['success'])
                self.assertEqual(response.get_json()[key], [])

    def test_admin_and_personal_routes_still_require_login(self):
        for path in ['/admin/dashboard', '/admin/users', '/admin/places', '/me/reviews']:
            with self.subTest(path=path):
                self.assertEqual(self.client.get(path).status_code, 401)

    def test_provider_validation_still_rejects_invalid_confidence(self):
        for confidence in [math.nan, math.inf, -0.1, 1.1]:
            with self.subTest(confidence=confidence), self.assertRaises(ValueError):
                APP.validate_recognition_response(Mock(text=json.dumps(dict(self.analysis, confidence=confidence))))


if __name__ == '__main__':
    unittest.main()
