"""What recognition sends to the provider: JPEG encoding, size, orientation, thinking, timeout. Fake provider, no network."""
import io
import json
import unittest
from unittest.mock import Mock, patch

from google.genai import types
from PIL import Image

import test_optional_gemini as base

LOADER = base.OptionalGeminiTests('test_production_starts_with_missing_empty_or_whitespace_key')
FAKE_KEY = 'AQ.offline-fake-key_0123456789'
ANALYSIS = {'is_place': False, 'city_assessment': 'unknown', 'confidence': 0.1,
            'name_ar': '', 'name_en': '', 'summary_ar': '', 'summary_en': ''}


def synthetic_photo(size=(4000, 3000)):
    """Not a real photo: left half red, right half blue, so colour and orientation are checkable."""
    image = Image.new('RGB', size, (200, 30, 30))
    image.paste((30, 30, 200), (size[0] // 2, 0, size[0], size[1]))
    return image


class ProviderRequestTests(unittest.TestCase):
    def setUp(self):
        self.module, _, self.provider, self.database = LOADER.load_app(FAKE_KEY)
        connection = Mock()
        connection.cursor.return_value.fetchall.return_value = []
        connection.is_connected.return_value = True
        self.database.side_effect = None
        self.database.return_value = connection
        self.provider.models.generate_content.return_value = Mock(text=json.dumps(ANALYSIS))
        self.client = self.module.app.test_client()

    def send(self, image, exif_orientation=None):
        data = io.BytesIO()
        if exif_orientation:
            exif = Image.Exif()
            exif[274] = exif_orientation
            image.save(data, 'JPEG', quality=90, exif=exif)
        else:
            image.save(data, 'JPEG', quality=90)
        data.seek(0)
        self.module._RECOGNITION_CACHE.clear()
        response = self.client.post('/recognize', data={'image': (data, 'p.jpg')})
        self.assertEqual(response.status_code, 200, response.get_data(as_text=True))
        call = self.provider.models.generate_content.call_args
        part = call.kwargs['contents'][1]
        return call, part, Image.open(io.BytesIO(part.inline_data.data))

    def test_image_is_explicit_jpeg_within_1600_px_and_small(self):
        call, part, sent = self.send(synthetic_photo())
        self.assertEqual(part.inline_data.mime_type, 'image/jpeg')
        self.assertEqual(sent.format, 'JPEG')
        self.assertEqual(sent.mode, 'RGB')
        self.assertEqual(max(sent.size), 1600)
        self.assertEqual(sent.size, (1600, 1200))
        self.assertLess(len(part.inline_data.data), 600 * 1024)

    def test_small_image_is_not_enlarged(self):
        _, _, sent = self.send(synthetic_photo((400, 300)))
        self.assertEqual(sent.size, (400, 300))

    def test_orientation_and_colours_are_preserved(self):
        # Stored 300x200 with EXIF orientation 6 (rotate 90 CW): the sent image is upright, 200x300.
        _, _, sent = self.send(synthetic_photo((300, 200)), exif_orientation=6)
        self.assertEqual(sent.size, (200, 300))
        self.assertNotIn('exif', sent.info)
        # Left/right halves become top/bottom after rotating 90 CW: red on top, blue below.
        top, bottom = sent.getpixel((100, 20)), sent.getpixel((100, 280))
        self.assertGreater(top[0], 150); self.assertLess(top[2], 80)
        self.assertGreater(bottom[2], 150); self.assertLess(bottom[0], 80)

    def test_thinking_is_low_and_compatible_with_structured_output(self):
        call, _, _ = self.send(synthetic_photo((400, 300)))
        config = call.kwargs['config']
        self.assertIsInstance(config, types.GenerateContentConfig)
        self.assertEqual(config.thinking_config.thinking_level, types.ThinkingLevel.LOW)
        self.assertIsNone(config.thinking_config.thinking_budget)
        self.assertEqual(config.response_mime_type, 'application/json')
        self.assertEqual(config.response_schema, self.module.SCHEMA)
        # The config (including the schema) validates and serialises without any network use.
        dumped = config.model_dump(exclude_none=True, mode='json')
        self.assertEqual(dumped['thinking_config']['thinking_level'], 'LOW')

    def test_timeout_and_no_automatic_retries_or_fallback(self):
        call, _, _ = self.send(synthetic_photo((400, 300)))
        options = call.kwargs['config'].http_options
        self.assertEqual(self.module.RECOGNITION_PROVIDER_TIMEOUT_MS, 40000)
        self.assertEqual(options.timeout, 40000)
        self.assertEqual(options.retry_options.attempts, 1)
        self.assertEqual(call.kwargs['model'], 'gemini-3.8-flash')
        self.assertEqual(self.provider.models.generate_content.call_count, 1)

    def test_504_makes_exactly_one_provider_call(self):
        from google.genai.errors import APIError
        self.provider.models.generate_content.side_effect = APIError(504, {'error': {'message': 'x', 'status': 'DEADLINE_EXCEEDED'}})
        data = io.BytesIO(); synthetic_photo((400, 300)).save(data, 'JPEG'); data.seek(0)
        self.module._RECOGNITION_CACHE.clear()
        response = self.client.post('/recognize', data={'image': (data, 'p.jpg')})
        self.assertEqual(response.status_code, 503)
        self.assertEqual(response.get_json()['error_code'], 'provider_timeout')
        self.assertEqual(response.headers['Retry-After'], '10')
        self.assertEqual(self.provider.models.generate_content.call_count, 1)
        self.assertNotIn(FAKE_KEY, response.get_data(as_text=True))


if __name__ == '__main__':
    unittest.main()
