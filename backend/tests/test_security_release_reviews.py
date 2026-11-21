"""Compatibility tests for the minimal review-privacy security release.

Uses the Flask test client with a scripted fake DB cursor (no SQLite, no MariaDB,
no network). The fake rows deliberately CONTAIN user_id / user_name / email even
when the SQL does not select them, so the response allowlist is tested on its own.
All names and addresses below are synthetic.
"""
import datetime
import importlib.util
import json
import os
from pathlib import Path
import socket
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
        spec = importlib.util.spec_from_file_location('security_release_reviews_app', BACKEND / 'app.py')
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
    return module


APP = load_app()

CREATED = datetime.datetime(2026, 11, 1, 12, 30, 0)
SYNTHETIC_NAME = 'Zzfixture Reviewer'
REVIEW_KEYS = {'id', 'rating', 'comment', 'created_at'}
ENVELOPE_KEYS = {'success', 'rating', 'review_count', 'reviews', 'user_review'}


def leaky_row(review_id, user_id, rating, comment):
    """A DB row that still carries identity columns (worst case)."""
    return {
        'id': review_id, 'user_id': user_id, 'user_name': SYNTHETIC_NAME,
        'user_email': 'zzfixture@example.test', 'rating': rating,
        'comment': comment, 'created_at': CREATED,
    }


class FakeDB:
    def __init__(self):
        self.statements = []
        self.inserts = []
        self.commits = 0
        self.rollbacks = 0
        self.connections = []

    def connect(self):
        connection = FakeConnection(self)
        self.connections.append(connection)
        return connection


class FakeConnection:
    def __init__(self, db):
        self.db = db
        self.closed = False
        self.cursors = []

    def cursor(self, **kwargs):
        cursor = FakeCursor(self.db)
        self.cursors.append(cursor)
        return cursor

    def commit(self):
        self.db.commits += 1

    def rollback(self):
        self.db.rollbacks += 1

    def close(self):
        self.closed = True


class FakeCursor:
    def __init__(self, db):
        self.db = db
        self.result = None
        self.closed = False

    def execute(self, sql, params=None):
        compact = ' '.join(sql.split())
        upper = compact.upper()
        self.db.statements.append(compact)
        if 'FROM USERS' in upper and 'FROM PLACE_REVIEWS' not in upper:
            self.result = {'id': 7, 'name': SYNTHETIC_NAME, 'email': 'zzfixture@example.test',
                           'user_type': 'visitor', 'role': 'user', 'created_at': CREATED}
        elif upper.startswith('SELECT ID FROM PLACES'):
            self.result = {'id': 1}
        elif 'AVG(RATING)' in upper:
            self.result = {'average_rating': 4.5, 'total_reviews': 2}
        elif upper.startswith('INSERT INTO PLACE_REVIEWS'):
            self.db.inserts.append(tuple(params))
            self.result = None
        elif upper.startswith('SELECT') and 'FROM PLACE_REVIEWS PR' in upper and 'LIMIT 50' in upper:
            self.result = [leaky_row(2, 7, 4, 'second'), leaky_row(1, 9, 5, 'first')]
        elif upper.startswith('SELECT') and 'FROM PLACE_REVIEWS PR' in upper and 'LIMIT 1' in upper:
            self.result = leaky_row(2, 7, 4, 'second')
        else:
            raise AssertionError('SQL outside release-test scope: ' + compact)

    def fetchone(self):
        return self.result if isinstance(self.result, dict) else None

    def fetchall(self):
        return list(self.result) if isinstance(self.result, list) else []

    def close(self):
        self.closed = True


class ReviewSecurityReleaseTests(unittest.TestCase):
    def setUp(self):
        self.db = FakeDB()
        patches = [
            patch.object(APP, 'get_db_connection', self.db.connect),
            patch('mysql.connector.connect', side_effect=AssertionError('Real DB forbidden')),
            patch.object(socket.socket, 'connect', side_effect=AssertionError('Network forbidden')),
        ]
        for item in patches:
            item.start()
            self.addCleanup(item.stop)
        self.client = APP.app.test_client()

    def tearDown(self):
        for connection in self.db.connections:
            self.assertTrue(connection.closed)
            self.assertTrue(all(cursor.closed for cursor in connection.cursors))

    def headers(self):
        return {'Authorization': 'Bearer ' + APP._create_auth_token(7)}

    def post(self, rating, **extra):
        return self.client.post('/places/1/reviews', headers=self.headers(),
                                json={'rating': rating, 'comment': 'fixture', **extra})

    # ---- privacy ---------------------------------------------------------

    def assert_no_identity(self, response):
        raw = response.get_data(as_text=True)
        self.assertNotIn(SYNTHETIC_NAME, raw)
        self.assertNotIn('zzfixture@example.test', raw)
        self.assertNotIn('user_name', raw)
        self.assertNotIn('user_email', raw)
        self.assertNotIn('"user_id"', raw)

    def test_get_review_keys_are_exactly_the_allowlist_even_if_row_has_identity(self):
        for headers in ({}, self.headers()):
            with self.subTest(authenticated=bool(headers)):
                response = self.client.get('/places/1/reviews', headers=headers)
                self.assertEqual(response.status_code, 200)
                payload = response.get_json()
                self.assertEqual(len(payload['reviews']), 2)
                for review in payload['reviews']:
                    self.assertEqual(set(review), REVIEW_KEYS)
                self.assert_no_identity(response)

    def test_user_review_keys_are_exactly_the_allowlist_for_get_and_post(self):
        response = self.client.get('/places/1/reviews', headers=self.headers())
        self.assertEqual(set(response.get_json()['user_review']), REVIEW_KEYS)
        response = self.post(4)
        self.assertEqual(response.status_code, 200)
        self.assertEqual(set(response.get_json()['user_review']), REVIEW_KEYS)
        for review in response.get_json()['reviews']:
            self.assertEqual(set(review), REVIEW_KEYS)
        self.assert_no_identity(response)

    def test_review_select_lists_do_not_read_identity_columns(self):
        self.client.get('/places/1/reviews', headers=self.headers())
        selects = [s for s in self.db.statements
                   if s.upper().startswith('SELECT') and 'FROM place_reviews pr' in s
                   and 'AVG(' not in s.upper()]
        self.assertEqual(len(selects), 2)  # list + user_review
        for statement in selects:
            select_list = statement[:statement.upper().index(' FROM ')].lower()
            self.assertNotIn('user_id', select_list)
            self.assertNotIn('user_name', select_list)
            self.assertNotIn('u.name', select_list)
            self.assertNotIn('email', select_list)

    # ---- cache headers ---------------------------------------------------

    def test_cache_headers_on_get_and_post(self):
        responses = [
            self.client.get('/places/1/reviews'),
            self.client.get('/places/1/reviews', headers=self.headers()),
            self.post(5),
        ]
        for response in responses:
            self.assertEqual(response.status_code, 200)
            directives = {d.strip().lower() for d in response.headers['Cache-Control'].split(',')}
            self.assertEqual(directives, {'private', 'no-store'})
            vary = {v.strip().lower() for v in response.headers.get('Vary', '').split(',')}
            self.assertIn('authorization', vary)

    # ---- envelope the Flutter app and the Base44 site read ---------------

    def test_get_envelope_is_unchanged(self):
        payload = self.client.get('/places/1/reviews', headers=self.headers()).get_json()
        self.assertEqual(set(payload), ENVELOPE_KEYS)
        self.assertIs(payload['success'], True)
        self.assertEqual(payload['rating'], 4.5)
        self.assertIsInstance(payload['rating'], float)
        self.assertEqual(payload['review_count'], 2)
        self.assertIsInstance(payload['reviews'], list)
        self.assertIsInstance(payload['reviews'][0]['rating'], float)
        self.assertEqual(payload['reviews'][0]['comment'], 'second')
        self.assertEqual(payload['reviews'][0]['created_at'], '2026-11-01 12:30:00')
        self.assertEqual(payload['user_review']['id'], 2)
        anonymous = self.client.get('/places/1/reviews').get_json()
        self.assertEqual(set(anonymous), ENVELOPE_KEYS)

    def test_post_envelope_adds_only_message(self):
        payload = self.post(4).get_json()
        self.assertEqual(set(payload), ENVELOPE_KEYS | {'message'})
        self.assertIs(payload['success'], True)

    # ---- rating validation ----------------------------------------------

    def test_rating_4_point_0_is_accepted_and_stored_as_integer_4(self):
        for value in (4.0, 4):
            self.db.inserts.clear()
            response = self.post(value)
            self.assertEqual(response.status_code, 200, value)
            self.assertEqual(len(self.db.inserts), 1)
            user_id, place_id, stored, comment = self.db.inserts[0]
            self.assertEqual((user_id, place_id, stored), (7, 1, 4))
            self.assertIs(type(stored), int)
        self.assertEqual(self.db.commits, 2)

    def test_invalid_ratings_get_400_and_nothing_is_written(self):
        for value in (4.5, True, False, '4', 0, 6, None, [], {}, float('nan'), float('inf')):
            with self.subTest(value=repr(value)):
                response = self.post(value)
                self.assertEqual(response.status_code, 400)
                self.assertFalse(response.get_json()['success'])
        self.assertEqual(self.db.inserts, [])
        self.assertEqual(self.db.commits, 0)

    def test_body_must_be_an_object_and_comment_a_string(self):
        for body in ([4], '4', 4, None):
            with self.subTest(body=repr(body)):
                response = self.client.post('/places/1/reviews', headers=self.headers(),
                                            data=json.dumps(body), content_type='application/json')
                self.assertEqual(response.status_code, 400)
        response = self.client.post('/places/1/reviews', headers=self.headers(),
                                    json={'rating': 4, 'comment': 12})
        self.assertEqual(response.status_code, 400)
        self.assertEqual(self.db.inserts, [])

    def test_owner_is_the_token_user_never_the_body(self):
        self.post(4, user_id=9, user_name='someone else')
        self.assertEqual(self.db.inserts[0][0], 7)


if __name__ == '__main__':
    unittest.main()
