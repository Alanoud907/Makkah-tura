"""Week 11: landmark categories, hotels off the landmark map, «اقترح معلمًا» with admin review.

Real SQL from landmark_catalog.py / place_suggestions.py runs on transactional in-memory SQLite
(only MySQL placeholders, FOR UPDATE and NOW() are adapted), like test_place_reviews.py.
No MariaDB, no network, no Gemini. This does not replace a MariaDB run of migration 003.
"""
import io
import re
import socket
import sqlite3
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from mysql.connector import errors as mysql_errors

from test_place_reviews import APP
import landmark_catalog as LC
import place_suggestions as PS

BACKEND = Path(__file__).resolve().parents[1]
MIGRATION = BACKEND / 'db' / 'migrations' / '003_landmark_categories_suggestions.sql'
JPEG = b'\xff\xd8\xff\xe0' + b'\x00' * 64
HARAM = (21.422487, 39.826206)


class Store:
    def __init__(self, migrated=True):
        self.db = sqlite3.connect(':memory:')
        self.db.row_factory = sqlite3.Row
        self.db.execute('PRAGMA foreign_keys=ON')
        self.db.executescript('''
            CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT, email TEXT, user_type TEXT, role TEXT, created_at TEXT);
            CREATE TABLE places (
                id INTEGER PRIMARY KEY, name TEXT NOT NULL, name_en TEXT, description TEXT NOT NULL DEFAULT '',
                description_en TEXT, image TEXT NOT NULL DEFAULT '', category TEXT NOT NULL,
                latitude NUMERIC, longitude NUMERIC, created_at TEXT, address TEXT, address_en TEXT,
                national_address TEXT, national_address_en TEXT, building_number TEXT, district TEXT,
                district_en TEXT, city TEXT, city_en TEXT, postal_code TEXT, additional_number TEXT,
                historical_info TEXT, historical_info_en TEXT);
            CREATE TABLE place_reviews (id INTEGER PRIMARY KEY, user_id INTEGER, place_id INTEGER, rating INTEGER, comment TEXT, created_at TEXT);
            CREATE TABLE place_images (id INTEGER PRIMARY KEY, place_id INTEGER, image TEXT, sort_order INTEGER);
            CREATE TABLE place_geo (id INTEGER PRIMARY KEY, place_id INTEGER NOT NULL REFERENCES places(id) ON DELETE CASCADE,
                source_name TEXT NOT NULL, source_url TEXT, source_ref TEXT, latitude NUMERIC NOT NULL, longitude NUMERIC NOT NULL,
                accuracy_m NUMERIC, confirmed INTEGER NOT NULL DEFAULT 0, is_display INTEGER NOT NULL DEFAULT 0,
                checked_on TEXT NOT NULL, notes TEXT, created_at TEXT);
            INSERT INTO users VALUES (1,'مستخدمة','u1@example.test','visitor','user','2026-01-01');
            INSERT INTO users VALUES (2,'أخرى','u2@example.test','visitor','user','2026-01-01');
            INSERT INTO users VALUES (3,'مشرفة','admin@example.test','visitor','admin','2026-01-01');
            INSERT INTO places (id,name,name_en,description,category,latitude,longitude) VALUES
              (1,'موفنبيك برج هاجر مكة','Mövenpick Hotel & Residences Hajar Tower Makkah','فندق','فنادق',21.4191140,39.8246080),
              (6,'المسجد الحرام','Masjid al-Haram','مسجد','دينية',21.4245589,39.8248709),
              (7,'غار حراء','Hira Cave','غار','تاريخية',21.4573709,39.8591955),
              (8,'جبل النور','Jabal Al-Nour','جبل','طبيعية',21.4577836,39.8597322);
        ''')
        if migrated:
            self.db.executescript('''
                ALTER TABLE places ADD COLUMN recognition_enabled INTEGER NOT NULL DEFAULT 1;
                CREATE TABLE place_categories (category_key TEXT PRIMARY KEY, name_ar TEXT, name_en TEXT, show_on_landmark_map INTEGER, sort_order INTEGER);
                INSERT INTO place_categories VALUES ('historical','','',1,1),('mosques','','',1,2),('museums_culture','','',1,3),
                    ('markets','','',1,4),('sacred_sites','','',1,5),('hotels','','',0,90);
                CREATE TABLE place_category_links (place_id INTEGER NOT NULL REFERENCES places(id) ON DELETE CASCADE,
                    category_key TEXT NOT NULL REFERENCES place_categories(category_key), is_primary INTEGER NOT NULL DEFAULT 0,
                    PRIMARY KEY (place_id, category_key));
                INSERT INTO place_category_links VALUES (1,'hotels',1),(6,'mosques',1),(6,'sacred_sites',0),(7,'historical',1),(8,'historical',1);
                CREATE TABLE place_relations (place_id INTEGER, related_place_id INTEGER, relation TEXT, PRIMARY KEY (place_id, related_place_id));
                INSERT INTO place_relations VALUES (7,8,'located_on');
                CREATE TABLE place_suggestions (
                    id INTEGER PRIMARY KEY, user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                    name TEXT NOT NULL, name_normalized TEXT NOT NULL,
                    category_key TEXT NOT NULL REFERENCES place_categories(category_key), description TEXT NOT NULL,
                    latitude NUMERIC NOT NULL, longitude NUMERIC NOT NULL, source_url TEXT,
                    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected')),
                    decision_reason TEXT, reviewed_by INTEGER REFERENCES users(id) ON DELETE SET NULL, reviewed_at TEXT,
                    approved_place_id INTEGER REFERENCES places(id) ON DELETE SET NULL, created_at TEXT DEFAULT CURRENT_TIMESTAMP,
                    CHECK (status = 'pending' OR reviewed_at IS NOT NULL),
                    CHECK (status <> 'rejected' OR decision_reason IS NOT NULL));
                CREATE TABLE place_suggestion_images (suggestion_id INTEGER PRIMARY KEY REFERENCES place_suggestions(id) ON DELETE CASCADE,
                    mime TEXT NOT NULL CHECK (mime IN ('image/jpeg','image/png','image/webp')), data BLOB NOT NULL, created_at TEXT);
            ''')
        self.db.commit()
        self.statements, self.commits = [], 0

    def connect(self):
        return Connection(self)


class Cursor:
    def __init__(self, store):
        self.store, self.cursor = store, store.db.cursor()

    def execute(self, sql, params=None):
        self.store.statements.append(' '.join(sql.split()))
        adapted = sql.replace('%s', '?').replace(' FOR UPDATE', '').replace('NOW()', 'CURRENT_TIMESTAMP')
        adapted = adapted.replace('@@max_allowed_packet', str(getattr(self.store, 'packet', 16 * 1024 * 1024)))
        try:
            self.cursor.execute(adapted, tuple(float(p) if hasattr(p, 'as_integer_ratio') and not isinstance(p, (int, bool)) else p for p in (params or ())))
        except sqlite3.OperationalError as error:
            if 'no such table' in str(error):
                raise mysql_errors.ProgrammingError(msg=str(error), errno=1146)
            raise

    @property
    def lastrowid(self):
        return self.cursor.lastrowid

    def fetchone(self):
        row = self.cursor.fetchone()
        return dict(row) if row is not None else None

    def fetchall(self):
        return [dict(r) for r in self.cursor.fetchall()]

    def close(self):
        self.cursor.close()


class Connection:
    def __init__(self, store):
        self.store = store

    def cursor(self, **kwargs):
        return Cursor(self.store)

    def commit(self):
        self.store.db.commit()
        self.store.commits += 1

    def rollback(self):
        self.store.db.rollback()

    def close(self):
        self.store.db.rollback()


class Base(unittest.TestCase):
    migrated = True

    def setUp(self):
        self.store = Store(self.migrated)
        self.addCleanup(self.store.db.close)
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        for guard in (
            patch.object(APP, 'get_db_connection', self.store.connect),
            patch('mysql.connector.connect', side_effect=AssertionError('Real DB forbidden')),
            patch.object(socket.socket, 'connect', side_effect=AssertionError('Network forbidden')),
            patch.dict('os.environ', {'SUGGESTION_UPLOAD_DIR': self.tmp.name}),
        ):
            guard.start()
            self.addCleanup(guard.stop)
        APP.app.config['SUGGESTION_LIMITER'].entries.clear()
        self.client = APP.app.test_client()

    def auth(self, user_id):
        return {'Authorization': 'Bearer ' + APP._create_auth_token(user_id)}

    def suggest(self, user_id=1, **overrides):
        body = dict(name='مسجد الخيف', category_key='mosques', description='مسجد في منى قرب الجمرة الصغرى.',
                    latitude=21.4150, longitude=39.8930, source_url='https://www.example.org/source')
        body.update(overrides)
        return self.client.post('/suggestions', json=body, headers=self.auth(user_id))

    def public_names(self, query=''):
        return [p['name'] for p in self.client.get('/places' + query).get_json()['places']]


class CategoryTests(Base):
    def test_legacy_mapping_mountains_are_historical_hotels_separate(self):
        self.assertEqual(LC.legacy_key('طبيعية'), 'historical')
        self.assertEqual(LC.legacy_key('تاريخية'), 'historical')
        self.assertEqual(LC.legacy_key('دينية'), 'mosques')
        self.assertEqual(LC.legacy_key('فنادق'), 'hotels')
        self.assertEqual(LC.legacy_key('أسواق'), 'markets')
        self.assertNotIn('hotels', LC.LANDMARK_KEYS)
        self.assertEqual({c['key'] for c in LC.categories_payload()},
                         {'historical', 'mosques', 'museums_culture', 'markets', 'sacred_sites', 'hotels'})

    def test_places_default_unchanged_landmarks_scope_hides_hotels_without_deleting(self):
        everything = self.public_names()
        self.assertEqual(len(everything), 4)  # backward compatible: hotels still listed by default
        landmarks = self.public_names('?scope=landmarks')
        self.assertNotIn('موفنبيك برج هاجر مكة', landmarks)
        self.assertEqual(set(landmarks), {'المسجد الحرام', 'غار حراء', 'جبل النور'})
        self.assertEqual(self.store.db.execute('SELECT COUNT(*) FROM places').fetchone()[0], 4)

    def test_multi_category_without_duplicate_rows_and_category_filter(self):
        places = {p['id']: p for p in self.client.get('/places').get_json()['places']}
        self.assertEqual(places[6]['category_key'], 'mosques')
        self.assertEqual(places[6]['categories'], ['mosques', 'sacred_sites'])
        self.assertEqual(self.public_names('?category=sacred_sites'), ['المسجد الحرام'])
        self.assertEqual(set(self.public_names('?category=historical')), {'غار حراء', 'جبل النور'})
        self.assertFalse(places[1]['show_on_landmark_map'])
        self.assertTrue(places[8]['show_on_landmark_map'])

    def test_hira_and_nour_are_related_not_merged(self):
        places = {p['id']: p for p in self.client.get('/places').get_json()['places']}
        self.assertEqual(places[7]['related_places'], [{'id': 8, 'relation': 'located_on'}])
        self.assertEqual(places[8]['related_places'], [{'id': 7, 'relation': 'contains'}])

    def test_invalid_filters_are_rejected(self):
        for query in ('?scope=everything', '?category=hotelz'):
            self.assertEqual(self.client.get('/places' + query).status_code, 400)

    def test_google_maps_link_and_rating_source_are_separate(self):
        place = self.client.get('/places/6').get_json()
        place = place.get('place', place)
        self.assertEqual(place['google_maps_url'], 'https://www.google.com/maps/search/?api=1&query=Masjid%20al-Haram%2C%20Makkah')
        self.assertEqual(place['rating_source'], 'makkah_tura')
        self.assertNotIn('google_rating', place)

    def test_categories_endpoint(self):
        body = self.client.get('/categories').get_json()
        self.assertTrue(body['success'])
        self.assertEqual(body['categories'][0]['key'], 'historical')


class BeforeMigrationTests(Base):
    migrated = False

    def test_public_list_works_from_legacy_column(self):
        places = {p['id']: p for p in self.client.get('/places').get_json()['places']}
        self.assertEqual(places[8]['category_key'], 'historical')
        self.assertEqual(places[1]['category_key'], 'hotels')
        self.assertNotIn('موفنبيك برج هاجر مكة', self.public_names('?scope=landmarks'))
        self.assertEqual(places[7]['related_places'], [])

    def test_suggestions_report_feature_unavailable(self):
        response = self.suggest()
        self.assertEqual((response.status_code, response.get_json()['error_code']), (503, 'feature_unavailable'))


class SuggestionTests(Base):
    def test_guest_cannot_suggest_and_user_gets_pending_message(self):
        self.assertEqual(self.client.post('/suggestions', json={}).status_code, 401)
        response = self.suggest()
        self.assertEqual(response.status_code, 201, response.get_json())
        body = response.get_json()
        self.assertEqual(body['suggestion']['status'], 'pending')
        self.assertIn('قيد المراجعة', body['message'])

    def test_pending_suggestion_never_public_or_in_recognition(self):
        self.suggest()
        self.assertNotIn('مسجد الخيف', self.public_names())
        self.assertNotIn('مسجد الخيف', self.public_names('?scope=landmarks'))
        rows = self.store.db.execute('SELECT * FROM places').fetchall()
        self.assertNotIn('مسجد الخيف', [p['name'] for p in LC.recognition_pool([dict(r) for r in rows])])

    def test_validation(self):
        cases = [dict(name='x'), dict(description='قصير'), dict(category_key='hotels'), dict(category_key='other'),
                 dict(latitude='abc'), dict(latitude=24.4672, longitude=39.6111),  # Madinah: outside scope
                 dict(source_url='javascript:alert(1)')]
        for case in cases:
            with self.subTest(case=case):
                self.assertEqual(self.suggest(**case).status_code, 400)
        self.assertEqual(self.store.db.execute('SELECT COUNT(*) FROM place_suggestions').fetchone()[0], 0)

    def test_duplicates(self):
        self.assertEqual(self.suggest(name='المسجد الحرام').status_code, 409)       # existing place, same name
        self.assertEqual(self.suggest(name='اسم جديد', latitude=21.4245589, longitude=39.8248709).status_code, 409)  # on top of a place
        self.assertEqual(self.suggest().status_code, 201)
        self.assertEqual(self.suggest(user_id=2, name='مَسْجِدُ الخَيْف').status_code, 409)  # same name, diacritics
        self.assertEqual(self.suggest(user_id=2, name='اسم آخر').status_code, 409)       # same spot as a pending one

    def test_rate_limit(self):
        statuses = [self.suggest(name=f'معلم رقم {i}', latitude=21.40 + i * 0.01).status_code for i in range(6)]
        self.assertEqual(statuses, [201] * 5 + [429])

    def test_image_upload_validated_and_admin_only(self):
        data = dict(name='سوق قديم', category_key='markets', description='سوق شعبي في مكة المكرمة.',
                    latitude='21.43', longitude='39.83')
        bad = self.client.post('/suggestions', data={**data, 'image': (io.BytesIO(b'not an image'), 'x.jpg')},
                               headers=self.auth(1), content_type='multipart/form-data')
        self.assertEqual(bad.status_code, 400)
        ok = self.client.post('/suggestions', data={**data, 'image': (io.BytesIO(JPEG), 'x.jpg')},
                              headers=self.auth(1), content_type='multipart/form-data')
        self.assertEqual(ok.status_code, 201, ok.get_json())
        sid = ok.get_json()['suggestion']['id']
        # Stored in the database (survives a server restart), never on the app disk.
        self.assertEqual(list(Path(self.tmp.name).iterdir()), [])
        self.assertEqual(self.store.db.execute('SELECT mime FROM place_suggestion_images WHERE suggestion_id=?', (sid,)).fetchone()[0], 'image/jpeg')
        listed = self.client.get('/admin/suggestions', headers=self.auth(3)).get_json()['suggestions']
        self.assertEqual([s['has_image'] for s in listed if s['id'] == sid], [True])
        self.assertEqual(self.client.get(f'/admin/suggestions/{sid}/image', headers=self.auth(1)).status_code, 403)
        image = self.client.get(f'/admin/suggestions/{sid}/image', headers=self.auth(3))
        self.assertEqual((image.status_code, image.data, image.mimetype), (200, JPEG, 'image/jpeg'))
        self.assertEqual(image.headers['X-Content-Type-Options'], 'nosniff')
        self.assertEqual(self.client.get('/admin/suggestions/9999/image', headers=self.auth(3)).status_code, 404)

    def test_client_cannot_set_status_or_reviewer(self):
        sid = self.suggest(status='approved', reviewed_by=3, approved_place_id=6, user_id_override=3).get_json()['suggestion']['id']
        row = dict(self.store.db.execute('SELECT * FROM place_suggestions WHERE id=?', (sid,)).fetchone())
        self.assertEqual((row['status'], row['reviewed_by'], row['approved_place_id'], row['user_id']), ('pending', None, None, 1))
        for method in ('put', 'delete', 'patch'):
            self.assertEqual(getattr(self.client, method)(f'/admin/suggestions/{sid}/approve', headers=self.auth(1)).status_code, 405)
        self.assertEqual(self.client.get('/admin/suggestions?status=all', headers=self.auth(1)).status_code, 403)
        self.assertEqual(self.client.get('/admin/suggestions?status=drop', headers=self.auth(3)).status_code, 400)

    def test_photo_larger_than_db_packet_is_a_clear_413_and_nothing_is_saved(self):
        self.store.packet = 1024 * 1024  # like a local MariaDB with max_allowed_packet = 1 MB
        big = b'\xff\xd8\xff\xe0' + b'\x00' * (1024 * 1024)
        data = dict(name='صورة كبيرة', category_key='markets', description='اختبار حد الحزمة في قاعدة البيانات.',
                    latitude='21.43', longitude='39.83', image=(io.BytesIO(big), 'x.jpg'))
        response = self.client.post('/suggestions', data=data, headers=self.auth(1), content_type='multipart/form-data')
        self.assertEqual((response.status_code, response.get_json()['error_code']), (413, 'image_too_large'))
        self.assertEqual(self.store.db.execute('SELECT COUNT(*) FROM place_suggestions').fetchone()[0], 0)  # rolled back

    def test_regular_user_cannot_use_admin_routes(self):
        sid = self.suggest().get_json()['suggestion']['id']
        for method, path in (('get', '/admin/suggestions'), ('post', f'/admin/suggestions/{sid}/approve'),
                             ('post', f'/admin/suggestions/{sid}/reject')):
            self.assertEqual(getattr(self.client, method)(path, json={'reason': 'x' * 5}).status_code, 401)
            self.assertEqual(getattr(self.client, method)(path, json={'reason': 'x' * 5}, headers=self.auth(1)).status_code, 403)
        self.assertEqual(self.store.db.execute("SELECT status FROM place_suggestions").fetchone()[0], 'pending')

    def test_admin_approves_place_becomes_public_but_not_recognised_yet(self):
        sid = self.suggest().get_json()['suggestion']['id']
        listed = self.client.get('/admin/suggestions', headers=self.auth(3)).get_json()['suggestions']
        self.assertEqual([(s['id'], s['suggested_by']) for s in listed], [(sid, 'مستخدمة')])
        response = self.client.post(f'/admin/suggestions/{sid}/approve', json={'name_en': 'Al-Khayf Mosque', 'note': 'تحقق من نسك'},
                                    headers=self.auth(3))
        self.assertEqual(response.status_code, 200, response.get_json())
        place_id = response.get_json()['suggestion']['place_id']
        self.assertIn('مسجد الخيف', self.public_names('?scope=landmarks'))
        self.assertIn('مسجد الخيف', self.public_names('?category=mosques'))
        row = dict(self.store.db.execute('SELECT * FROM places WHERE id=?', (place_id,)).fetchone())
        self.assertEqual((row['category'], row['recognition_enabled'], row['name_en']), ('دينية', 0, 'Al-Khayf Mosque'))
        self.assertNotIn(place_id, [p['id'] for p in LC.recognition_pool([row])])
        geo = dict(self.store.db.execute('SELECT * FROM place_geo WHERE place_id=?', (place_id,)).fetchone())
        self.assertEqual(geo['confirmed'], 0)
        decided = dict(self.store.db.execute('SELECT * FROM place_suggestions WHERE id=?', (sid,)).fetchone())
        self.assertEqual((decided['status'], decided['reviewed_by'], decided['approved_place_id']), ('approved', 3, place_id))
        self.assertIsNotNone(decided['reviewed_at'])
        again = self.client.post(f'/admin/suggestions/{sid}/approve', json={}, headers=self.auth(3))
        self.assertEqual(again.status_code, 409)
        self.assertEqual(self.store.db.execute("SELECT COUNT(*) FROM places WHERE name='مسجد الخيف'").fetchone()[0], 1)

    def test_admin_rejects_with_reason_and_user_sees_it(self):
        sid = self.suggest().get_json()['suggestion']['id']
        self.assertEqual(self.client.post(f'/admin/suggestions/{sid}/reject', json={}, headers=self.auth(3)).status_code, 400)
        response = self.client.post(f'/admin/suggestions/{sid}/reject', json={'reason': 'لا يوجد مصدر موثوق'}, headers=self.auth(3))
        self.assertEqual(response.status_code, 200)
        self.assertNotIn('مسجد الخيف', self.public_names())
        mine = self.client.get('/suggestions/mine', headers=self.auth(1)).get_json()['suggestions']
        self.assertEqual((mine[0]['status'], mine[0]['decision_reason']), ('rejected', 'لا يوجد مصدر موثوق'))
        self.assertEqual(self.client.get('/suggestions/mine', headers=self.auth(2)).get_json()['suggestions'], [])
        history = self.client.get('/admin/suggestions?status=rejected', headers=self.auth(3)).get_json()['suggestions']
        self.assertEqual((history[0]['reviewed_by_name'], history[0]['decision_reason']), ('مشرفة', 'لا يوجد مصدر موثوق'))


class MigrationContractTests(unittest.TestCase):
    """The columns used by the SQL in place_suggestions.py and landmark_catalog.py exist in migration 003."""

    def test_columns_exist_in_migration(self):
        ddl = MIGRATION.read_text(encoding='utf8')
        table = re.search(r'CREATE TABLE IF NOT EXISTS `place_suggestions` \((.*?)\) ENGINE', ddl, re.S).group(1)
        columns = set(re.findall(r'^\s*`(\w+)`', table, re.M))
        source = (BACKEND / 'place_suggestions.py').read_text(encoding='utf8')
        self.assertIn('CREATE TABLE IF NOT EXISTS `place_suggestion_images`', ddl)
        self.assertNotIn('write_bytes', source)  # no photos on the app disk
        insert = re.search(r'INSERT INTO place_suggestions \(([^)]*)\)', source.replace("'\n", ' ').replace("' '", '')).group(1)
        used = {c.strip() for c in re.sub(r"['\s]+", ' ', insert).split(',')}
        self.assertTrue(used <= columns, used - columns)
        for column in ('status', 'decision_reason', 'reviewed_by', 'reviewed_at', 'approved_place_id', 'name_normalized'):
            self.assertIn(column, columns)
        self.assertIn('ADD COLUMN IF NOT EXISTS `recognition_enabled`', ddl)
        statements = re.sub(r'--[^\n]*', '', ddl)  # comments may say "deleted"; check statements only
        self.assertNotRegex(statements, r'(?i)DELETE\s+FROM|DROP\s+(TABLE|COLUMN)|TRUNCATE|UPDATE\s+`?places')

    def test_rollback_and_recognition_hook(self):
        rollback = MIGRATION.with_name('003_landmark_categories_suggestions.rollback.sql').read_text(encoding='utf8')
        for table in ('place_suggestion_images', 'place_suggestions', 'place_relations', 'place_category_links', 'place_categories'):
            self.assertIn(f'DROP TABLE IF EXISTS `{table}`', rollback)
        app_source = (BACKEND / 'app.py').read_text(encoding='utf8')
        self.assertIn("places=landmark_catalog.recognition_pool(cursor.fetchall())", app_source)
        self.assertEqual(LC.recognition_pool([{'id': 1}, {'id': 2, 'recognition_enabled': 0}]), [{'id': 1}])


if __name__ == '__main__':
    unittest.main()


class LegacyContractTests(Base):
    """The week-9 clients (installed iPhone build, published site) keep working: GET /places without
    parameters still returns every field production returned on 2026-11-02, with the same JSON types."""

    def test_default_places_is_a_superset_of_the_production_contract(self):
        import json
        evidence = json.loads((BACKEND.parent / 'docs' / 'delivery' / 'evidence' / 'api_places_20261102.json').read_text(encoding='utf8'))
        legacy = evidence['places'][0]
        current = self.client.get('/places').get_json()['places']
        self.assertEqual([p['id'] for p in current], sorted(p['id'] for p in current))  # same ordering
        self.assertIn(1, [p['id'] for p in current])  # hotels still listed by default for old clients
        for place in current:
            missing = set(legacy) - set(place)
            self.assertFalse(missing, missing)
            for key in ('id', 'name', 'category', 'rating', 'review_count', 'images', 'image_urls'):
                self.assertIs(type(place[key]), type(legacy[key]), key)
