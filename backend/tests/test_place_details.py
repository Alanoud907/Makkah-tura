"""Place read contracts using in-memory SQL; no MariaDB, secrets or Gemini."""
import socket
import unittest
from unittest.mock import patch

from test_place_reviews import APP, Store


class PlaceDetailsTests(unittest.TestCase):
    def setUp(self):
        self.store = Store()
        self.store.read_only = True
        self.addCleanup(self.store.db.close)
        for guard in (
            patch.object(APP, 'get_db_connection', self.store.connect),
            patch('mysql.connector.connect', side_effect=AssertionError('Real DB forbidden')),
            patch.object(socket.socket, 'connect', side_effect=AssertionError('Network forbidden')),
            patch.object(socket.socket, 'connect_ex', side_effect=AssertionError('Network forbidden')),
            patch.object(APP.client.models, 'generate_content',
                         side_effect=AssertionError('Gemini forbidden')),
        ):
            guard.start()
            self.addCleanup(guard.stop)
        self.client = APP.app.test_client()

    def tearDown(self):
        self.assertEqual(self.store.commits, 0)
        self.assertTrue(all(sql.startswith('SELECT') for sql in self.store.statements))
        for connection in self.store.connections:
            self.assertTrue(connection.closed)
            self.assertTrue(all(cursor.closed for cursor in connection.cursors))

    def test_existing_place_matches_every_list_field_and_review_summary(self):
        self.store.seed(1, 5)
        self.store.seed(2, 3)
        listing = self.client.get('/places')
        detail = self.client.get('/places/1')
        self.assertEqual(listing.status_code, 200)
        self.assertEqual(detail.status_code, 200)
        self.assertEqual(set(listing.json), {'success', 'places'})
        self.assertEqual(set(detail.json), {'success', 'place'})
        self.assertTrue(detail.json['success'])
        self.assertEqual(detail.json['place'], listing.json['places'][0])
        self.assertEqual(detail.json['place']['rating'], 4)
        self.assertEqual(detail.json['place']['review_count'], 2)
        self.assertEqual([p['id'] for p in listing.json['places']], [1, 2])

    def test_selects_requested_place_without_reviews(self):
        response = self.client.get('/places/2')
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json['place']['id'], 2)
        self.assertEqual(response.json['place']['rating'], 0)
        self.assertEqual(response.json['place']['review_count'], 0)

    def test_missing_place_returns_json_404(self):
        for place_id in (0, 999):
            with self.subTest(place_id=place_id):
                response = self.client.get(f'/places/{place_id}')
                self.assertEqual(response.status_code, 404)
                self.assertTrue(response.is_json)
                self.assertEqual(response.json,
                                 {'success': False, 'error': 'المعلم غير موجود'})

    def test_gallery_order_and_fields_match_list(self):
        self.store.db.executemany(
            'INSERT INTO place_images VALUES (?,?,?,?)',
            [(1, 1, 'second.jpg', 2), (2, 1, 'first.jpg', 1),
             (3, 1, '', 0), (4, 2, 'other.jpg', 0)],
        )
        self.store.db.commit()
        detail = self.client.get('/places/1').json['place']
        self.assertEqual(detail['images'], ['first.jpg', 'second.jpg'])
        self.assertEqual(detail, self.client.get('/places').json['places'][0])

    def test_main_image_fallback_and_empty_images(self):
        self.assertEqual(self.client.get('/places/1').json['place']['images'],
                         ['assets/test.png'])
        self.store.db.execute('UPDATE places SET image=NULL WHERE id=1')
        self.store.db.commit()
        self.assertEqual(self.client.get('/places/1').json['place']['images'], [])

    def test_missing_gallery_table_preserves_existing_fallback(self):
        self.store.db.execute('DROP TABLE place_images')
        self.store.db.commit()
        detail = self.client.get('/places/1')
        self.assertEqual(detail.status_code, 200)
        self.assertEqual(detail.json['place']['images'], ['assets/test.png'])
        self.assertEqual(detail.json['place'],
                         self.client.get('/places').json['places'][0])

    def test_query_failure_returns_json_500_and_closes_resources(self):
        self.store.fail_summary = True
        for path in ('/places', '/places/1'):
            with self.subTest(path=path):
                response = self.client.get(path)
                self.assertEqual(response.status_code, 500)
                self.assertTrue(response.is_json)
                self.assertFalse(response.json['success'])
                self.assertIn('error', response.json)

    def test_empty_list_contract_is_unchanged(self):
        self.store.db.execute('DELETE FROM places')
        self.store.db.commit()
        response = self.client.get('/places')
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json, {'success': True, 'places': []})
        self.assertEqual(self.client.get('/places/1').status_code, 404)

    def test_absolute_image_fields_are_additive_for_list_detail_and_gallery(self):
        from flask import Flask
        from pathlib import Path
        from public_images import configure_images
        url = configure_images(Flask('public_test'), Path(APP.__file__).parent / 'public_place_assets',
                               'https://example.test')
        self.store.db.execute("UPDATE places SET image='assets/images/places/masjid_haram.png' WHERE id=1")
        self.store.db.executemany('INSERT INTO place_images VALUES (?,?,?,?)', [
            (1, 1, 'assets/images/places/jabal_thawr.png', 1), (2, 1, '../.env', 2)])
        self.store.db.commit()
        with patch.object(APP, 'public_image_url', url):
            detail = self.client.get('/places/1').json['place']
            self.assertEqual(detail, self.client.get('/places').json['places'][0])
            self.assertEqual(detail['image'], 'assets/images/places/masjid_haram.png')
            self.assertEqual(detail['images'], ['assets/images/places/jabal_thawr.png', '../.env'])
            self.assertEqual(detail['image_url'], 'https://example.test/media/places/masjid_haram.png')
            self.assertEqual(detail['image_urls'], ['https://example.test/media/places/jabal_thawr.png'])
