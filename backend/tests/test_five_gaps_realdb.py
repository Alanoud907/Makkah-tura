"""Markets, shops, libraries, official sources and the disabled-by-default Google rating route, on real MariaDB.

Isolated test database only (never makkah_tura / production). No network, no Google call: the rating transport is a
stub. Migrations 012-016 are applied twice, checked through the public routes, then rolled back to the starting rows.
"""
import importlib.util
import os
import re
import socket
import sys
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

import mysql.connector

BACKEND = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(BACKEND))
import landmark_catalog as LC
from google_ratings import GoogleRatingsService

SOCKET = os.getenv('MAKKAH_W11_SOCKET', '/Applications/XAMPP/xamppfiles/var/mysql/mysql.sock')
DB = os.getenv('MAKKAH_W11_TEST_DB', 'makkah_tura_w11_test')
assert DB not in ('makkah_tura', 'makkah_tura_db', 'makkah_tura_staging'), 'refusing a non-test database'
MIGRATIONS = BACKEND / 'db' / 'migrations'
APPLY = ('012_add_libraries_category.sql', '013_google_place_ids.sql', '014_markets_libraries_shops_DATA.sql',
         '015_official_sources.sql', '016_source_aligned_texts_NEEDS_SPECIALIST.sql', '018_google_place_ids_DATA.sql')
UNDO = ('018_google_place_ids_DATA.rollback.sql', '016_source_aligned_texts_NEEDS_SPECIALIST.rollback.sql', '015_official_sources.rollback.sql',
        '014_markets_libraries_shops_DATA.rollback.sql', '013_google_place_ids.rollback.sql',
        '012_add_libraries_category.rollback.sql')
MARKETS = {'مول جبل عمر (سوق الخليل)', 'الحجاز مول (مول الحجاز)', 'مول أبراج البيت (أبراج مكة)',
           'عبدالصمد القرشي – سوق الخليل', 'تمور مكة – سوق الخليل', 'ريف للعطور – سوق الخليل',
           'متاجر الهدايا في حي حراء الثقافي'}
LIBRARIES = {'مكتبة الحرم المكي الشريف (بطحاء قريش)', 'مكتبة المسجد الحرام', 'مكتبة ابن باز العامة'}
SNAPSHOT = {
    'places': 'SELECT id,name,name_en,description,description_en,historical_info,historical_info_en,category,latitude,'
              'longitude,recognition_enabled FROM places ORDER BY id',
    'research': 'SELECT * FROM place_research ORDER BY place_id',
    'links': 'SELECT * FROM place_category_links ORDER BY place_id,category_key',
    'relations': 'SELECT * FROM place_relations ORDER BY place_id,related_place_id',
    'geo': 'SELECT place_id,source_name,source_url,latitude,longitude,confirmed,is_display FROM place_geo '
           'ORDER BY place_id,source_name',
    'categories': 'SELECT * FROM place_categories ORDER BY category_key',
    'reviews': 'SELECT id,place_id,rating FROM place_reviews ORDER BY id',
}


def connect():
    return mysql.connector.connect(unix_socket=SOCKET, user='root', database=DB)


def load_app():
    """A private copy of the app whose every route (including those that capture the factory) uses the test database."""
    environment = {'APP_SECRET_KEY': 'synthetic-five-gaps-secret-0123456789', 'GEMINI_API_KEY': ''}
    with patch.dict(os.environ, environment, clear=True), patch('dotenv.load_dotenv'), \
            patch('google.genai.Client', return_value=Mock()), patch('database.get_db_connection', connect):
        spec = importlib.util.spec_from_file_location('app_five_gaps_under_test', BACKEND / 'app.py')
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
    return module


def rows(sql, params=()):
    connection = connect()
    cursor = connection.cursor(dictionary=True)
    cursor.execute(sql, params)
    result = cursor.fetchall()
    connection.close()
    return result


def run_sql(name):
    text = re.sub(r'^\s*--.*$', '', (MIGRATIONS / name).read_text(encoding='utf-8'), flags=re.M)
    connection = connect()
    cursor = connection.cursor()
    changed = 0
    for statement in [s.strip() for s in re.split(r';\s*$', text, flags=re.M) if s.strip()]:
        cursor.execute(statement)
        changed += max(cursor.rowcount, 0)
    connection.commit()
    connection.close()
    return changed


def snapshot():
    return {key: rows(sql) for key, sql in SNAPSHOT.items()}


def available():
    try:
        return bool(rows("SELECT 1 AS ok FROM information_schema.tables WHERE table_schema=%s AND "
                         "table_name='place_research'", (DB,))) and len(rows('SELECT id FROM places')) == 13
    except Exception:
        return False


@unittest.skipUnless(os.path.exists(SOCKET) and available(), 'isolated 13-place MariaDB test database not available')
class FiveGapsRealDBTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.app = load_app().app
        cls.before = snapshot()
        cls.addClassCleanup(lambda: [run_sql(name) for name in UNDO])
        cls.first = {name: run_sql(name) for name in APPLY}
        cls.once = snapshot()
        cls.second = {name: run_sql(name) for name in APPLY}

    def setUp(self):
        guard = patch.object(socket.socket, 'connect_ex', side_effect=AssertionError('Network forbidden'))
        guard.start()
        self.addCleanup(guard.stop)
        self.client = self.app.test_client()

    def places(self, query=''):
        response = self.client.get('/places' + query)
        self.assertEqual(response.status_code, 200, response.get_data(as_text=True)[:300])
        return response.get_json()['places']

    def place(self, name):
        return next(p for p in self.places() if p['name'] == name)

    def test_1_migrations_are_idempotent(self):
        self.assertEqual(snapshot(), self.once)
        self.assertEqual(self.second['015_official_sources.sql'], 0)
        self.assertEqual(self.second['016_source_aligned_texts_NEEDS_SPECIALIST.sql'], 0)
        self.assertEqual(self.first['015_official_sources.sql'], 13, 'every published source row must match its guard')
        self.assertEqual(self.first['016_source_aligned_texts_NEEDS_SPECIALIST.sql'], 24, 'published text drifted')

    def test_2_categories_markets_shops_and_libraries(self):
        self.assertEqual(len(self.places()), 23)
        self.assertEqual({p['name'] for p in self.places('?category=markets')}, MARKETS)
        self.assertEqual({p['name'] for p in self.places('?category=libraries')}, LIBRARIES)
        keys = [c['key'] for c in self.client.get('/categories').get_json()['categories']]
        self.assertEqual(keys, ['historical', 'mosques', 'museums_culture', 'markets', 'libraries', 'sacred_sites'])
        self.assertTrue(all(p['show_on_landmark_map'] for p in self.places('?scope=landmarks')))
        self.assertEqual(len(self.places('?scope=landmarks')), 23)

    def test_3_new_records_have_map_points_sources_and_details(self):
        before = {p['id'] for p in self.before['places']}
        new = [p for p in self.places() if p['id'] not in before]
        self.assertEqual({p['name'] for p in new}, MARKETS | LIBRARIES)
        for p in new:
            with self.subTest(place=p['name_en']):
                self.assertTrue(p['name_en'] and p['description'] and p['description_en'])
                self.assertTrue(21.2 < float(p['latitude']) < 21.6 and 39.7 < float(p['longitude']) < 40.1)
                self.assertTrue(p['google_maps_url'].startswith('https://www.google.com/maps/'))
                self.assertEqual(self.client.get(f"/places/{p['id']}").status_code, 200)
                research = self.client.get(f"/places/{p['id']}/research").get_json()['research']
                self.assertTrue(research['source_url'].startswith('https://'))
                self.assertEqual((p['rating'], p['review_count']), (0, 0))
        mall = self.place('مول جبل عمر (سوق الخليل)')['id']
        for name in ('عبدالصمد القرشي – سوق الخليل', 'تمور مكة – سوق الخليل', 'ريف للعطور – سوق الخليل'):
            self.assertIn(dict(id=mall, relation='part_of'), self.place(name)['related_places'])

    def test_4_search_terms_the_owner_uses_match_a_name(self):
        names = ' | '.join(p['name'] for p in self.places('?category=markets'))
        for term in ('مول جبل عمر', 'مول الحجاز', 'أبراج مكة', 'سوق الخليل', 'حراء'):
            self.assertIn(term, names)

    def test_5_new_records_stay_out_of_recognition(self):
        pool = {p['name'] for p in LC.recognition_pool(rows('SELECT * FROM places'))}
        self.assertFalse(pool & (MARKETS | LIBRARIES))

    def test_6_no_published_source_is_wikipedia(self):
        for p in self.places():
            research = self.client.get(f"/places/{p['id']}/research").get_json()['research']
            self.assertIsNotNone(research, p['name'])
            blob = (research['source_name'] + research['source_url']).lower()
            self.assertNotIn('wikipedia', blob)
            self.assertNotIn('ويكيبيديا', blob)
            self.assertNotIn('arabnews', blob)
        self.assertNotIn('مدينة الخيام', self.place('منى')['description'])

    def test_7_existing_records_keep_identity_position_and_reviews(self):
        now = snapshot()
        keep = lambda row: (row['id'], row['name'], row['category'], row['latitude'], row['longitude'],
                            row['recognition_enabled'])
        old = {r['id']: keep(r) for r in self.before['places']}
        self.assertEqual({r['id']: keep(r) for r in now['places'] if r['id'] in old}, old)
        self.assertEqual(now['reviews'], self.before['reviews'])
        self.assertTrue(all(row in now['geo'] for row in self.before['geo']))

    def test_8_google_rating_is_off_by_default_and_never_invented(self):
        body = self.client.get('/places/6/external-ratings/google')
        self.assertEqual(body.status_code, 200)
        google = body.get_json()['google']
        self.assertEqual((google['status'], google['rating'], google['user_rating_count']), ('disabled', None, None))
        self.assertEqual(body.headers['Cache-Control'], 'private, no-store')
        # Enabled with a stub provider: only a mapped place gets a value, separate from the internal rating.
        calls = []

        def provider(url, headers):
            calls.append(url)
            return 200, {'rating': 4.5, 'userRatingCount': 7, 'googleMapsUri': 'https://maps.google.com/?cid=1',
                         'attributions': [{'provider': 'Synthetic', 'providerUri': 'https://example.invalid/a'}]}

        service = GoogleRatingsService(enabled=True, billing_approved=True, api_key='test-only', daily_limit=5,
                                       transport=provider)
        mapped_ids = rows("SELECT place_id, external_id FROM place_external_ids WHERE provider='google_places'")
        self.assertEqual(len(mapped_ids), 19)
        self.assertEqual(len({r['external_id'] for r in mapped_ids}), 19)
        self.assertNotIn(12, {r['place_id'] for r in mapped_ids})
        live = self.app.extensions['google_ratings']
        with patch.multiple(live, enabled=True, key=service.key, daily_limit=service.daily_limit, transport=provider):
            mapped = self.client.get('/places/6/external-ratings/google').get_json()['google']
            unmapped = self.client.get('/places/12/external-ratings/google').get_json()['google']
        self.assertEqual((mapped['status'], mapped['rating'], mapped['user_rating_count']), ('available', 4.5, 7))
        self.assertEqual(mapped['attributions'], ['Synthetic'])
        self.assertEqual(mapped['attribution_links'], [{'provider': 'Synthetic', 'url': 'https://example.invalid/a'}])
        self.assertEqual((unmapped['status'], unmapped['rating']), ('unmapped', None))
        self.assertEqual(calls, ['https://places.googleapis.com/v1/places/ChIJk7Q_TbcEwhURhUcJjk_50VU'])
        internal = next(p for p in self.places() if p['id'] == 6)
        self.assertEqual(internal['rating_source'], 'makkah_tura')

    def test_9_rollbacks_restore_the_starting_rows(self):
        try:
            for name in UNDO:
                run_sql(name)
            self.assertEqual(snapshot(), self.before)
        finally:
            for name in APPLY:
                run_sql(name)


if __name__ == '__main__':
    unittest.main()
