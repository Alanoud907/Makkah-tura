"""Offline route regressions using transactional SQLite, never the project DB.

Only MySQL placeholder/upsert syntax is adapted. Real SQL aggregates, uniqueness,
FK/check constraints, missing-column errors and rollback execute in memory.
This does not replace a MariaDB integration test.
"""
import importlib.util
import os
from pathlib import Path
import socket
import sqlite3
import sys
import unittest
from unittest.mock import Mock, patch

BACKEND = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(BACKEND))


def load_app():
    with patch.dict(os.environ, {
        'GEMINI_API_KEY': 'offline-test-key',
        'APP_SECRET_KEY': 'offline-test-secret',
    }, clear=True), patch('dotenv.load_dotenv'), patch(
        'mysql.connector.connect', side_effect=AssertionError('Real DB forbidden')
    ), patch('google.genai.Client', return_value=Mock()), patch.object(
        socket.socket, 'connect', side_effect=AssertionError('Network forbidden')
    ), patch('database.get_db_connection', side_effect=AssertionError('Real DB forbidden')):
        spec = importlib.util.spec_from_file_location('place_reviews_app_under_test', BACKEND / 'app.py')
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
    return module


APP = load_app()


class Cursor:
    def __init__(self, connection):
        self.connection = connection
        self.cursor = connection.store.db.cursor()
        self.closed = False

    def execute(self, sql, params=None):
        store = self.connection.store
        compact = ' '.join(sql.split())
        upper = compact.upper()
        store.statements.append(upper)
        if store.read_only and not upper.startswith('SELECT'):
            raise AssertionError('GET attempted SQL write')
        if not upper.startswith(('SELECT', 'INSERT INTO PLACE_REVIEWS', 'DELETE FROM PLACE_REVIEWS')):
            raise AssertionError('SQL outside review test scope: ' + compact)
        if store.fail_summary and 'AVG(RATING)' in upper:
            raise RuntimeError('Injected aggregate failure')
        if store.fail_write and upper.startswith(('INSERT', 'DELETE')):
            raise RuntimeError('Injected write failure')
        if 'ON DUPLICATE KEY UPDATE' in upper:
            sql = sql[:sql.upper().index('ON DUPLICATE KEY UPDATE')] + '''
                ON CONFLICT(user_id, place_id) DO UPDATE SET
                    rating = excluded.rating,
                    comment = excluded.comment,
                    created_at = CURRENT_TIMESTAMP
            '''
        self.cursor.execute(sql.replace('%s', '?'), params or ())

    def fetchone(self):
        row = self.cursor.fetchone()
        return dict(row) if row is not None else None

    def fetchall(self):
        return [dict(row) for row in self.cursor.fetchall()]

    def close(self):
        self.cursor.close()
        self.closed = True


class Connection:
    def __init__(self, store):
        self.store = store
        self.closed = False
        self.cursors = []

    def cursor(self, **kwargs):
        cursor = Cursor(self)
        self.cursors.append(cursor)
        return cursor

    def commit(self):
        if self.store.fail_commit:
            raise RuntimeError('Injected commit failure')
        self.store.db.commit()
        self.store.commits += 1

    def rollback(self):
        self.store.db.rollback()
        self.store.rollbacks += 1

    def close(self):
        # Match connection close: an uncommitted transaction is not persisted.
        self.store.db.rollback()
        self.closed = True


class Store:
    def __init__(self):
        self.db = sqlite3.connect(':memory:')
        self.db.row_factory = sqlite3.Row
        self.db.execute('PRAGMA foreign_keys=ON')
        self.db.executescript('''
            CREATE TABLE users (
                id INTEGER PRIMARY KEY, name TEXT, email TEXT,
                user_type TEXT, role TEXT, created_at TEXT
            );
            -- Deliberately no rating/review_count in places, like the live DB.
            CREATE TABLE places (
                id INTEGER PRIMARY KEY, name TEXT NOT NULL, name_en TEXT,
                description TEXT, description_en TEXT, image TEXT, category TEXT,
                latitude NUMERIC, longitude NUMERIC, created_at TEXT,
                address TEXT, address_en TEXT, national_address TEXT,
                national_address_en TEXT, building_number TEXT, district TEXT,
                district_en TEXT, city TEXT, city_en TEXT, postal_code TEXT,
                additional_number TEXT, historical_info TEXT, historical_info_en TEXT
            );
            CREATE TABLE place_reviews (
                id INTEGER PRIMARY KEY, user_id INTEGER NOT NULL,
                place_id INTEGER NOT NULL, rating INTEGER NOT NULL
                    CHECK(rating BETWEEN 1 AND 5), comment TEXT,
                created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
                UNIQUE(user_id, place_id),
                FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE,
                FOREIGN KEY(place_id) REFERENCES places(id) ON DELETE CASCADE
            );
            CREATE TABLE place_images (
                id INTEGER PRIMARY KEY, place_id INTEGER, image TEXT, sort_order INTEGER
            );
            INSERT INTO users VALUES (1,'Test one','one@example.test','visitor','user','2026-01-01');
            INSERT INTO users VALUES (2,'Test two','two@example.test','visitor','user','2026-01-01');
            INSERT INTO users VALUES (3,'Test admin','admin@example.test','visitor','admin','2026-01-01');
            INSERT INTO places (id,name,name_en,image,category) VALUES
                (1,'معلم اختبار','Test place','assets/test.png','تاريخية'),
                (2,'معلم آخر','Other place','assets/other.png','طبيعية');
        ''')
        self.db.commit()
        self.statements = []
        self.connections = []
        self.commits = self.rollbacks = 0
        self.read_only = False
        self.fail_summary = self.fail_write = self.fail_commit = False

    def connect(self):
        connection = Connection(self)
        self.connections.append(connection)
        return connection

    def seed(self, user_id, rating, place_id=1):
        self.db.execute('INSERT INTO place_reviews(user_id,place_id,rating) VALUES (?,?,?)',
                        (user_id, place_id, rating))
        self.db.commit()

    def count(self):
        return self.db.execute('SELECT COUNT(*) FROM place_reviews').fetchone()[0]


class PlaceReviewTests(unittest.TestCase):
    def setUp(self):
        self.store = Store()
        self.patches = [
            patch.object(APP, 'get_db_connection', self.store.connect),
            patch('mysql.connector.connect', side_effect=AssertionError('Real DB forbidden')),
            patch.object(socket.socket, 'connect', side_effect=AssertionError('Network forbidden')),
            patch.object(socket.socket, 'connect_ex', side_effect=AssertionError('Network forbidden')),
        ]
        for item in self.patches:
            item.start()
            self.addCleanup(item.stop)
        self.addCleanup(self.store.db.close)
        self.client = APP.app.test_client()

    def tearDown(self):
        for connection in self.store.connections:
            self.assertTrue(connection.closed)
            self.assertTrue(all(cursor.closed for cursor in connection.cursors))

    def headers(self, user_id=1):
        return {'Authorization': 'Bearer ' + APP._create_auth_token(user_id)}

    def save(self, rating=5, user_id=1, **extra):
        return self.client.post('/places/1/reviews', headers=self.headers(user_id),
                                json={'rating': rating, 'comment': 'Test', **extra})

    def assert_summary(self, payload, rating, count):
        self.assertEqual(payload['rating'], rating)
        self.assertIsInstance(payload['rating'], float)
        self.assertEqual(payload['review_count'], count)
        self.assertIsInstance(payload['review_count'], int)
        self.assertTrue(payload['success'])

    def test_schema_has_no_cached_rating_columns(self):
        columns = {row['name'] for row in self.store.db.execute('PRAGMA table_info(places)')}
        self.assertNotIn('rating', columns)
        self.assertNotIn('review_count', columns)

    def test_legacy_refresh_is_select_only_and_returns_empty_summary(self):
        self.store.read_only = True
        connection = self.store.connect()
        cursor = connection.cursor()
        try:
            self.assertEqual(APP._refresh_place_rating(cursor, 1), (0.0, 0))
        finally:
            cursor.close()
            connection.close()

    def test_get_existing_place_without_reviews_is_read_only(self):
        self.store.read_only = True
        response = self.client.get('/places/1/reviews')
        self.assertEqual(response.status_code, 200)
        payload = response.get_json()
        self.assertEqual(set(payload), {'success', 'rating', 'review_count', 'reviews', 'user_review'})
        self.assert_summary(payload, 0.0, 0)
        self.assertEqual(payload['reviews'], [])
        self.assertIsNone(payload['user_review'])
        self.assertEqual(self.store.commits, 0)

    def test_get_and_list_aggregate_all_reviews_consistently(self):
        for user, rating in [(1, 5), (2, 4), (3, 2)]:
            self.store.seed(user, rating)
        self.store.seed(1, 1, place_id=2)
        self.store.read_only = True
        response = self.client.get('/places/1/reviews', headers=self.headers(2))
        self.assertEqual(response.status_code, 200)
        payload = response.get_json()
        self.assert_summary(payload, 3.67, 3)
        # Phase-1 privacy contract: the reviewer identity is never exposed.
        self.assertEqual(set(payload['user_review']), {'id', 'rating', 'comment', 'created_at'})
        self.assertNotIn('user_id', payload['user_review'])
        self.assertNotIn('user_name', payload['user_review'])
        self.assertEqual(payload['user_review']['rating'], 4.0)
        self.assertEqual(self.store.db.execute(
            'SELECT user_id FROM place_reviews WHERE id=?', (payload['user_review']['id'],)).fetchone()[0], 2)
        listing = self.client.get('/places').get_json()['places']
        self.assert_summary({'success': True, **listing[0]}, 3.67, 3)
        self.assert_summary({'success': True, **listing[1]}, 1.0, 1)

    def test_count_and_average_do_not_use_only_latest_fifty(self):
        for user in range(4, 65):
            self.store.db.execute('INSERT INTO users(id,name,role) VALUES (?,?,?)',
                                  (user, 'Synthetic', 'user'))
            self.store.db.execute('INSERT INTO place_reviews(user_id,place_id,rating,created_at) VALUES (?,?,?,?)',
                                  (user, 1, 1 if user == 4 else 5, '2026-01-01'))
        self.store.db.commit()
        self.store.read_only = True
        response = self.client.get('/places/1/reviews')
        payload = response.get_json()
        self.assertEqual(response.status_code, 200)
        self.assert_summary(payload, 4.93, 61)
        self.assertEqual(len(payload['reviews']), 50)
        self.assertEqual(payload['reviews'][0]['id'], 61)

    def test_first_review_save_and_repeat_update_preserve_contract(self):
        response = self.save(5, user_id=1)
        self.assertEqual(response.status_code, 200)
        self.assert_summary(response.get_json(), 5.0, 1)
        self.assertEqual(set(response.get_json()),
                         {'success','rating','review_count','reviews','user_review','message'})
        response = self.save(3, user_id=1)
        self.assertEqual(response.status_code, 200)
        self.assert_summary(response.get_json(), 3.0, 1)
        self.assertNotIn('user_id', response.get_json()['user_review'])
        self.assertEqual(response.get_json()['user_review']['rating'], 3.0)
        self.assertEqual(self.store.count(), 1)
        self.assertEqual(self.store.commits, 2)
        self.assertEqual(sum('AVG(RATING)' in s for s in self.store.statements), 2)

    def test_client_cannot_choose_review_owner(self):
        response = self.client.post(
            '/places/1/reviews', headers=self.headers(1),
            json={'rating': 4, 'user_id': 2, 'comment': 'Test'})
        self.assertEqual(response.status_code, 200)
        self.assertNotIn('user_id', response.get_json()['user_review'])
        # The server-side owner is the token's user (1), never the body's user_id (2).
        rows = self.store.db.execute('SELECT user_id FROM place_reviews').fetchall()
        self.assertEqual([row[0] for row in rows], [1])

    def test_admin_delete_recalculates_and_delete_last_returns_zero(self):
        self.store.seed(1, 5)
        self.store.seed(2, 3)
        first = self.store.db.execute('SELECT id FROM place_reviews WHERE user_id=1').fetchone()[0]
        response = self.client.delete(f'/admin/reviews/{first}', headers=self.headers(3))
        self.assertEqual(response.status_code, 200)
        self.assert_summary(response.get_json(), 3.0, 1)
        self.assertEqual(set(response.get_json()), {'success','rating','review_count'})
        last = self.store.db.execute('SELECT id FROM place_reviews').fetchone()[0]
        response = self.client.delete(f'/admin/reviews/{last}', headers=self.headers(3))
        self.assertEqual(response.status_code, 200)
        self.assert_summary(response.get_json(), 0.0, 0)
        self.assertEqual(self.store.count(), 0)
        self.assertEqual(self.store.commits, 2)

    def test_unknown_place_and_unknown_review(self):
        self.assertEqual(self.client.get('/places/999/reviews').status_code, 404)
        self.assertEqual(self.client.post('/places/999/reviews', headers=self.headers(),
                                         json={'rating': 4}).status_code, 404)
        self.assertEqual(self.client.delete('/admin/reviews/999', headers=self.headers(3)).status_code, 404)
        self.assertEqual(self.store.count(), 0)
        self.assertEqual(self.store.commits, 0)

    def test_authentication_and_admin_permissions_are_unchanged(self):
        for headers in [{}, {'Authorization': 'Bearer invalid'}]:
            self.assertEqual(self.client.post('/places/1/reviews', headers=headers,
                                             json={'rating': 4}).status_code, 401)
            self.assertEqual(self.client.delete('/admin/reviews/1', headers=headers).status_code, 401)
        self.assertEqual(self.client.delete('/admin/reviews/1', headers=self.headers()).status_code, 403)
        self.assertEqual(self.store.count(), 0)

    def test_expired_token_cannot_write_but_public_get_works(self):
        with patch('itsdangerous.timed.time.time', return_value=1):
            headers = self.headers()
        self.assertEqual(self.client.post('/places/1/reviews', headers=headers,
                                         json={'rating': 4}).status_code, 401)
        self.store.read_only = True
        response = self.client.get('/places/1/reviews', headers=headers)
        self.assertEqual(response.status_code, 200)
        self.assertIsNone(response.get_json()['user_review'])

    def test_invalid_rating_and_long_comment_do_not_write(self):
        for value in [None, '', 'bad', 0, 6, float('nan'), float('inf'), True, False, '4', 4.5, [], {}]:
            with self.subTest(value=value):
                self.assertEqual(self.save(value).status_code, 400)
        self.assertEqual(self.save(3, comment='x' * 1001).status_code, 400)
        self.assertEqual(self.store.count(), 0)
        self.assertEqual(self.store.commits, 0)

    def test_save_rolls_back_if_summary_fails(self):
        self.store.fail_summary = True
        self.assertEqual(self.save(5).status_code, 500)
        self.assertEqual(self.store.count(), 0)
        self.assertEqual(self.store.rollbacks, 1)
        self.assertEqual(self.store.commits, 0)

    def test_update_rolls_back_existing_review_if_summary_fails(self):
        self.store.seed(1, 2)
        self.store.fail_summary = True
        self.assertEqual(self.save(5).status_code, 500)
        self.assertEqual(self.store.db.execute('SELECT rating FROM place_reviews').fetchone()[0], 2)
        self.assertEqual(self.store.rollbacks, 1)

    def test_admin_delete_rolls_back_if_summary_fails(self):
        self.store.seed(1, 4)
        self.store.fail_summary = True
        self.assertEqual(self.client.delete('/admin/reviews/1', headers=self.headers(3)).status_code, 500)
        self.assertEqual(self.store.count(), 1)
        self.assertEqual(self.store.rollbacks, 1)
        self.assertEqual(self.store.commits, 0)

    def test_failed_insert_and_failed_commit_are_not_reported_as_saved(self):
        self.store.fail_write = True
        self.assertEqual(self.save().status_code, 500)
        self.store.fail_write = False
        self.store.fail_commit = True
        self.assertEqual(self.save().status_code, 500)
        self.assertEqual(self.store.count(), 0)
        self.assertEqual(self.store.commits, 0)
        self.assertEqual(self.store.rollbacks, 2)


if __name__ == '__main__':
    unittest.main()
