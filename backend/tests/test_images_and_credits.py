"""Week 11: real photos for the landmarks. JPG, JPEG, PNG and WebP must be served by Flask and must survive the Docker
build context (backend/.dockerignore is an allowlist: a file type that is not re-included silently disappears from the
image — the same failure class as the 2026-11-02 incident), and every credited image carries photographer, source and licence."""
import tempfile
import unittest
from pathlib import Path

from flask import Flask

import landmark_catalog as LC
from public_images import configure_images

BACKEND = Path(__file__).resolve().parents[1]
JPEG = b'\xff\xd8\xff\xe0' + b'0' * 16
PNG = b'\x89PNG\r\n\x1a\n' + b'0' * 16
WEBP = b'RIFF\x1a\x00\x00\x00WEBPVP8 ' + b'0' * 16


class ServedImageTypesTests(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        root = Path(self.dir.name)
        for name, data in (('a.jpg', JPEG), ('b.jpeg', JPEG), ('c.png', PNG), ('d.webp', WEBP), ('e.gif', b'GIF89a'),
                           ('f.svg', b'<svg/>'), ('.hidden.jpg', JPEG)):
            (root / name).write_bytes(data)
        self.app = Flask(__name__)
        self.image_url = configure_images(self.app, root, 'https://example.test')
        self.client = self.app.test_client()

    def test_jpg_jpeg_png_and_webp_are_served_with_the_right_type(self):
        expected = {'a.jpg': 'image/jpeg', 'b.jpeg': 'image/jpeg', 'c.png': 'image/png', 'd.webp': 'image/webp'}
        for name, mime in expected.items():
            with self.subTest(name=name):
                self.assertEqual(self.image_url('assets/images/places/' + name), 'https://example.test/media/places/' + name)
                response = self.client.get('/media/places/' + name)
                self.assertEqual((response.status_code, response.mimetype), (200, mime))
                self.assertEqual(response.headers['X-Content-Type-Options'], 'nosniff')

    def test_other_types_and_hidden_files_are_never_served(self):
        for name in ('e.gif', 'f.svg', '.hidden.jpg', '../app.py', 'missing.jpg'):
            with self.subTest(name=name):
                self.assertEqual(self.client.get('/media/places/' + name).status_code, 404)
                self.assertIsNone(self.image_url('assets/images/places/' + name))


class DockerContextTests(unittest.TestCase):
    patterns = [line.strip() for line in (BACKEND / '.dockerignore').read_text(encoding='utf8').splitlines()]

    def test_every_served_image_extension_is_re_included_in_the_build_context(self):
        for ext in ('png', 'jpg', 'jpeg', 'webp'):
            self.assertIn(f'!public_place_assets/*.{ext}', self.patterns, ext)

    def test_every_file_in_the_assets_folder_would_reach_the_image(self):
        allowed = {p.rsplit('.', 1)[1] for p in self.patterns if p.startswith('!public_place_assets/*.')}
        for path in (BACKEND / 'public_place_assets').iterdir():
            self.assertIn(path.suffix.lstrip('.').lower(), allowed, f'{path.name} would be dropped by the Docker build context')

    def test_dockerfile_copies_the_whole_assets_folder(self):
        self.assertIn('COPY public_place_assets/ ./public_place_assets/', (BACKEND / 'Dockerfile').read_text(encoding='utf8'))


class FakeCursor:
    def __init__(self, rows=None, error=None):
        self.rows, self.error = rows or [], error

    def execute(self, sql, params=None):
        if self.error:
            raise self.error

    def fetchall(self):
        return self.rows


def credit(place_id, image, **extra):
    row = dict(place_id=place_id, image=image, title='File.jpg', author='A. Photographer', license='CC BY-SA 4.0',
               license_url='https://creativecommons.org/licenses/by-sa/4.0', source_name='Wikimedia Commons',
               source_url='https://commons.wikimedia.org/wiki/File:File.jpg', attribution_required=1)
    row.update(extra)
    return row


class ImageCreditTests(unittest.TestCase):
    url = staticmethod(lambda value: ('https://x.test/media/places/' + value.rsplit('/', 1)[1]) if value else None)

    def test_each_credited_image_carries_author_licence_and_source(self):
        places = [dict(id=6, image='assets/images/places/a.jpg', images=['assets/images/places/a.jpg', 'assets/images/places/b.jpg']),
                  dict(id=7, image='', images=[])]
        cursor = FakeCursor([credit(6, 'assets/images/places/a.jpg'),
                             credit(6, 'assets/images/places/b.jpg', author='B', license='CC0', attribution_required=0)])
        LC.attach_image_credits(places, cursor, self.url)
        first = places[0]
        self.assertEqual([c['author'] for c in first['image_credits']], ['A. Photographer', 'B'])
        self.assertEqual(first['image_credit']['image_url'], 'https://x.test/media/places/a.jpg')
        self.assertEqual(first['image_credit']['attribution'], 'A. Photographer · CC BY-SA 4.0 · Wikimedia Commons')
        self.assertFalse(first['image_credits'][1]['attribution_required'])
        for entry in first['image_credits']:  # CC BY / BY-SA: say that the shown copy was modified; title + licence link are sent for the apps
            self.assertIs(entry['modified'], True)
            self.assertEqual(entry['changes'], 'Resized and cropped for display')
            self.assertIn('title', entry)
            self.assertIn('license_url', entry)
        self.assertEqual((places[1]['image_credits'], places[1]['image_credit']), ([], None))

    def test_an_image_without_a_credit_row_is_not_credited_and_never_invented(self):
        places = [dict(id=6, image='assets/images/places/a.jpg', images=['assets/images/places/a.jpg'])]
        LC.attach_image_credits(places, FakeCursor([credit(6, 'assets/images/places/other.jpg')]), self.url)
        self.assertEqual((places[0]['image_credits'], places[0]['image_credit']), ([], None))

    def test_before_migration_006_the_lists_are_empty_and_nothing_fails(self):
        from mysql.connector import errorcode
        from mysql.connector import Error as MySQLError
        missing = MySQLError(msg='no table', errno=errorcode.ER_NO_SUCH_TABLE)
        places = [dict(id=6, image='assets/images/places/a.jpg', images=['assets/images/places/a.jpg'])]
        LC.attach_image_credits(places, FakeCursor(error=missing), self.url)
        self.assertEqual((places[0]['image_credits'], places[0]['image_credit']), ([], None))
        LC.attach_image_credits(places, None, self.url)
        self.assertEqual(places[0]['image_credits'], [])


if __name__ == '__main__':
    unittest.main()
