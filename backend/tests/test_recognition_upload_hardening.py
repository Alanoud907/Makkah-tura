"""Upload validation of POST /recognize. Offline: harmless generated images only, no provider, no database."""
import io
import json
import unittest
from unittest.mock import patch

from PIL import Image

from test_recognition import APP, ReadOnlyConnection

MB = 1024 * 1024
INSIDE_MAKKAH = dict(photo_latitude='21.422487', photo_longitude='39.826206', location_source='capture_gps')
GENERIC = 'صورة أو موقع غير صالح / Invalid image or photo location'
UNSUPPORTED = 'الصيغ المدعومة: JPG وPNG وWebP / Only JPG, PNG and WebP images are supported'
TOO_LARGE = 'أبعاد الصورة كبيرة جدًا / Image dimensions are too large'


def encoded(fmt, size=(40, 20), mode='RGB', **save):
    out = io.BytesIO()
    Image.new(mode, size).save(out, fmt, **save)
    return out.getvalue()


def gps_jpeg(orientation=None, latitude=(21.0, 25.0, 21.0), longitude=(39.0, 49.0, 34.0)):
    exif = Image.Exif()
    if orientation:
        exif[274] = orientation
    exif[34853] = {1: 'N', 2: latitude, 3: 'E', 4: longitude}
    return encoded('JPEG', exif=exif)


class UploadHardeningTests(unittest.TestCase):
    def setUp(self):
        self.addCleanup(patch.stopall)
        patch.object(APP, 'get_db_connection', side_effect=lambda: ReadOnlyConnection([])).start()
        self.seen = []

        def analyse(client, prompt, image, raw, logger):
            self.seen.append((image.mode, image.size))
            return ({'is_place': True, 'city_assessment': 'makkah', 'confidence': 0.9, 'name_ar': '', 'name_en': '',
                     'summary_ar': '', 'summary_en': ''}, False)

        patch.object(APP, 'cached_visual_analysis', side_effect=analyse).start()
        APP.app.config['TESTING'] = True
        self.client = APP.app.test_client()

    def post(self, data, name='photo.jpg', content_type='image/jpeg', location=True):
        form = {'image': (io.BytesIO(data), name, content_type)}
        if location:
            form.update(INSIDE_MAKKAH)
        return self.client.post('/recognize', data=form)

    def assert_accepted(self, response, size=None):
        self.assertEqual(response.status_code, 200, response.get_json())
        self.assertEqual(len(self.seen), 1)
        self.assertEqual(self.seen[0][0], 'RGB')
        if size:
            self.assertEqual(self.seen[0][1], size)

    def assert_rejected(self, response, message=None):
        self.assertEqual(response.status_code, 400, response.get_json())
        body = response.get_json()
        self.assertEqual(sorted(body), ['error', 'error_code', 'success'])
        self.assertEqual(body['error_code'], 'invalid_request')
        self.assertIn(body['error'], {message} if message else {GENERIC, UNSUPPORTED, TOO_LARGE})
        self.assertEqual(self.seen, [], 'nothing may reach the provider')

    # ---- valid uploads ----
    def test_jpeg_png_and_webp_are_analysed(self):
        for fmt in ('JPEG', 'PNG', 'WEBP'):
            with self.subTest(fmt):
                self.seen.clear()
                self.assert_accepted(self.post(encoded(fmt)), (40, 20))

    def test_common_colour_modes_are_analysed(self):
        for fmt, mode in (('PNG', 'RGBA'), ('PNG', 'P'), ('PNG', 'L'), ('PNG', 'I;16'), ('JPEG', 'L'),
                          ('JPEG', 'CMYK'), ('WEBP', 'RGBA')):
            with self.subTest(fmt=fmt, mode=mode):
                self.seen.clear()
                self.assert_accepted(self.post(encoded(fmt, mode=mode)), (40, 20))

    def test_multi_picture_jpeg_from_a_phone_camera_is_analysed(self):
        data = encoded('MPO', save_all=True, append_images=[Image.new('RGB', (40, 20))])
        with Image.open(io.BytesIO(data)) as check:
            self.assertEqual(check.format, 'MPO')
        self.assert_accepted(self.post(data), (40, 20))

    def test_phone_sized_photo_is_reduced_to_1600(self):
        self.assert_accepted(self.post(encoded('JPEG', (4032, 3024))), (1600, 1200))

    def test_file_name_and_content_type_do_not_decide_the_format(self):
        self.assert_accepted(self.post(encoded('PNG'), name='note.txt', content_type='text/plain'))

    def test_exif_orientation_is_applied(self):
        self.assert_accepted(self.post(gps_jpeg(orientation=6)), (20, 40))

    def test_exif_location_is_still_read(self):
        response = self.post(gps_jpeg(), location=False)
        self.assertEqual(response.status_code, 200)
        self.assertNotEqual(response.get_json()['status'], 'needs_location')

    def test_unreadable_exif_does_not_reject_a_readable_photo(self):
        with patch.object(APP, 'exif_location', side_effect=IndexError):
            self.assert_accepted(self.post(encoded('JPEG')))

    # ---- formats ----
    def test_other_formats_are_refused_before_any_decoder_runs(self):
        samples = {fmt: encoded(fmt, mode='1' if fmt in ('XBM', 'MSP') else 'RGB')
                   for fmt in ('GIF', 'BMP', 'TIFF', 'JPEG2000', 'XBM', 'MSP', 'PPM', 'TGA', 'ICO', 'PCX')}
        samples.update({'SVG': b'<svg xmlns="http://www.w3.org/2000/svg"/>', 'PDF': b'%PDF-1.7\n',
                        'HEIC': b'\x00\x00\x00\x18ftypheic' + bytes(40), 'PSD': b'8BPS\x00\x01' + bytes(40),
                        'text': b'not an image', 'empty': b'', 'zeros': bytes(64)})
        with patch.object(APP.Image, 'open', side_effect=AssertionError('decoder reached')) as opened:
            for label, data in samples.items():
                with self.subTest(label):
                    self.assert_rejected(self.post(data), UNSUPPORTED)
            opened.assert_not_called()

    def test_pillow_is_limited_to_the_sniffed_format(self):
        real = Image.open
        calls = []

        def spy(source, *args, **kwargs):
            calls.append(kwargs.get('formats'))
            return real(source, *args, **kwargs)

        with patch.object(APP.Image, 'open', side_effect=spy):
            for fmt in ('JPEG', 'PNG', 'WEBP'):
                self.post(encoded(fmt))
        self.assertEqual(calls, [('JPEG',), ('PNG',), ('WEBP',)])

    # ---- damaged files ----
    def test_damaged_and_truncated_files_are_refused_without_details(self):
        whole = {fmt: encoded(fmt, (200, 120)) for fmt in ('JPEG', 'PNG', 'WEBP')}
        samples = {f'truncated {fmt}': data[:len(data) // 2] for fmt, data in whole.items()}
        samples.update({'JPEG signature only': b'\xff\xd8\xff' + b'x' * 100,
                        'PNG signature only': b'\x89PNG\r\n\x1a\n' + b'x' * 100,
                        'WEBP header only': b'RIFF\x10\x00\x00\x00WEBPVP8 ' + b'x' * 20})
        for label, data in samples.items():
            with self.subTest(label):
                response = self.post(data)
                self.assert_rejected(response, GENERIC)
                text = json.dumps(response.get_json())
                for leak in ('Traceback', 'PIL', 'Error:', 'Exception', 'truncated', '/'.join(('site', 'packages'))):
                    self.assertNotIn(leak, text)

    def test_unexpected_decoder_errors_become_a_plain_rejection(self):
        for error in (SyntaxError, IndexError, TypeError, MemoryError, RuntimeError):
            with self.subTest(error.__name__), patch.object(APP.Image, 'open', side_effect=error('internal detail')):
                response = self.post(encoded('JPEG'))
                self.assert_rejected(response, GENERIC)
                self.assertNotIn('internal detail', json.dumps(response.get_json()))

    # ---- size and dimensions ----
    def test_ten_megabytes_is_the_file_limit(self):
        photo = encoded('JPEG')
        exact = photo + bytes(10 * MB - len(photo))
        self.assert_accepted(self.post(exact))
        self.seen.clear()
        response = self.post(exact + b'\x00')
        self.assertEqual((response.status_code, response.get_json()['error_code']), (413, 'image_too_large'))
        self.assertEqual(self.seen, [])

    def test_whole_request_over_twelve_megabytes_is_refused(self):
        response = self.post(encoded('JPEG') + bytes(12 * MB))
        self.assertEqual(response.status_code, 413)
        self.assertEqual(self.seen, [])

    def test_pixel_limit_boundary(self):
        self.assert_accepted(self.post(encoded('PNG', (5000, 5000), mode='L')), (1600, 1600))
        self.seen.clear()
        self.assert_rejected(self.post(encoded('PNG', (5001, 5000), mode='L')), TOO_LARGE)

    def test_decompression_bomb_sizes_are_refused(self):
        # Plain single-colour pictures: above the limit (warning) and above twice the limit (error).
        for size in ((6000, 6000), (8000, 8000)):
            with self.subTest(size=size):
                self.assert_rejected(self.post(encoded('PNG', size, mode='L')), TOO_LARGE)

    def test_side_limit(self):
        self.assert_accepted(self.post(encoded('PNG', (16384, 2), mode='L')))
        self.seen.clear()
        for size in ((16385, 2), (2, 16385)):
            with self.subTest(size=size):
                self.assert_rejected(self.post(encoded('PNG', size, mode='L')), TOO_LARGE)

    def test_pillow_guard_matches_the_route_limit(self):
        self.assertEqual(APP.Image.MAX_IMAGE_PIXELS, APP.RECOGNITION_MAX_PIXELS)

    # ---- resources, logging, access ----
    def test_decoded_file_is_closed(self):
        real = Image.open
        opened = []

        def spy(*args, **kwargs):
            opened.append(real(*args, **kwargs))
            return opened[-1]

        with patch.object(APP.Image, 'open', side_effect=spy):
            self.assert_accepted(self.post(encoded('PNG')))
        self.assertIsNone(getattr(opened[0], 'fp', None))

    def test_rejection_is_audited_with_a_fixed_code_only(self):
        with self.assertLogs('makkah.recognition', level='INFO') as logs:
            self.post(b'GIF89a secret-file-content', name='private-name.gif')
        self.assertEqual(len(logs.output), 1)
        self.assertIn('result=image_rejected error_code=unsupported_format', logs.output[0])
        self.assertNotIn('private', logs.output[0])
        self.assertNotIn('secret', logs.output[0])

    def test_signed_out_caller_is_refused_before_the_file_is_looked_at(self):
        with patch.dict(APP.app.config, {'RECOGNITION_TEST_SKIP_ACCESS': False}), \
                patch.object(APP, 'decode_recognition_upload', side_effect=AssertionError('decoded')) as decode:
            response = self.post(b'anything')
        self.assertEqual(response.status_code, 401)
        decode.assert_not_called()


if __name__ == '__main__':
    unittest.main()
