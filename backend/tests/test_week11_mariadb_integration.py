"""Week 11 end-to-end on a REAL MariaDB: migrations 003 + 004 + 005 (hotels removed) + 006 + 008 (Hira district and Quran museum removed) + Flask routes, real SQL.

Runs only when the isolated local test database exists (never makkah_tura, never production):
  MAKKAH_W11_TEST_DB=makkah_tura_w11_test  (default)  via the XAMPP socket below.
Creates its own users/suggestions/places and removes them in tearDownClass. No Gemini, no network.
"""
import os
import secrets
import socket
import unittest
from unittest.mock import patch

import mysql.connector

from test_place_reviews import APP
import landmark_catalog as LC

SOCKET = os.getenv('MAKKAH_W11_SOCKET', '/Applications/XAMPP/xamppfiles/var/mysql/mysql.sock')
DB = os.getenv('MAKKAH_W11_TEST_DB', 'makkah_tura_w11_test')
assert DB not in ('makkah_tura', 'makkah_tura_db', 'makkah_tura_staging'), 'refusing a non-test database'


def connect():
    return mysql.connector.connect(unix_socket=SOCKET, user='root', database=DB)


def available():
    try:
        c = connect()
        cur = c.cursor()
        cur.execute("SELECT COUNT(*) FROM information_schema.tables WHERE table_schema=%s AND table_name='place_suggestions'", (DB,))
        ok = cur.fetchone()[0] == 1
        c.close()
        return ok
    except Exception:
        return False


@unittest.skipUnless(os.path.exists(SOCKET) and available(), 'isolated MariaDB test database with migration 003 not available')
class Week11MariaDBTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tag = secrets.token_hex(3)
        c = connect()
        cur = c.cursor()
        cls.users = {}
        for key, role in (('user', 'user'), ('other', 'user'), ('admin', 'admin')):
            cur.execute("INSERT INTO users (name, email, password_hash, user_type, role) VALUES (%s,%s,%s,%s,%s)",
                        (f'اختبار {key}', f'{key}-{cls.tag}@w11test.invalid', 'not-a-real-hash', 'visitor', role))
            cls.users[key] = cur.lastrowid
        c.commit()
        c.close()
        cls.created_places = []

    @classmethod
    def tearDownClass(cls):
        c = connect()
        cur = c.cursor()
        ids = list(cls.users.values())
        cur.execute(f"SELECT approved_place_id FROM place_suggestions WHERE user_id IN ({','.join(['%s'] * len(ids))}) AND approved_place_id IS NOT NULL", ids)
        for (pid,) in cur.fetchall():
            cur.execute('DELETE FROM places WHERE id = %s', (pid,))
        cur.execute(f"DELETE FROM users WHERE id IN ({','.join(['%s'] * len(ids))})", ids)  # cascades suggestions
        c.commit()
        c.close()

    def setUp(self):
        for guard in (patch.object(APP, 'get_db_connection', connect),
                      patch.object(socket.socket, 'connect_ex', side_effect=AssertionError('Network forbidden'))):
            guard.start()
            self.addCleanup(guard.stop)
        APP.app.config['SUGGESTION_LIMITER'].entries.clear()
        self.client = APP.app.test_client()

    def auth(self, key):
        return {'Authorization': 'Bearer ' + APP._create_auth_token(self.users[key])}

    def places(self, query=''):
        response = self.client.get('/places' + query)
        self.assertEqual(response.status_code, 200, response.get_json())
        return response.get_json()['places']

    def test_catalogue_after_003_and_004(self):
        everything = self.places()
        names = {p['name'] for p in everything}
        for name in ('منى', 'مزدلفة', 'جبل عرفات (جبل الرحمة)', 'مسجد الخيف', 'مسجد نمرة', 'مسجد المشعر الحرام',
                     'مسجد التنعيم (مسجد عائشة)', 'مسجد الجن', 'معرض عمارة الحرمين الشريفين'):
            self.assertIn(name, names)
        self.assertFalse({'حي حراء الثقافي', 'متحف القرآن الكريم'} & names)  # removed by owner decision (migration 008)
        landmarks = self.places('?scope=landmarks')
        self.assertFalse([p for p in landmarks if 'hotels' in p['categories']])
        self.assertEqual(len(everything), len(landmarks))  # after 005 every place is a landmark
        sacred = {p['name'] for p in self.places('?category=sacred_sites')}
        self.assertTrue({'منى', 'مزدلفة', 'جبل عرفات (جبل الرحمة)', 'مسجد الخيف', 'مسجد نمرة', 'مسجد المشعر الحرام'} <= sacred)
        self.assertEqual({p['name'] for p in self.places('?category=museums_culture')},
                         {'معرض عمارة الحرمين الشريفين'})
        historical = {p['name'] for p in self.places('?category=historical')}
        self.assertTrue({'غار حراء', 'جبل النور', 'جبل ثور', 'جبل عرفات (جبل الرحمة)'} <= historical)

    def test_count_thirteen_landmarks_no_duplicates_no_hotels(self):
        landmarks = self.places('?scope=landmarks')
        self.assertEqual(len(landmarks), 13)  # 4 original + 9 week-11; the five hotels and the Hira district + Quran museum are gone
        self.assertEqual(len({p['name'] for p in landmarks}), 13)
        self.assertEqual(len({p['id'] for p in landmarks}), 13)
        self.assertEqual(len({(round(float(p['latitude']), 4), round(float(p['longitude']), 4)) for p in landmarks}), 13)
        self.assertFalse([p['name'] for p in landmarks if 'hotels' in p['categories'] or not p['categories']])
        self.assertEqual(self.client.get('/places?category=hotels').status_code, 400)  # the category no longer exists
        self.assertEqual(len(self.places()), 13)  # 13 landmarks, zero hotels
        self.assertFalse({18, 19} & {p['id'] for p in self.places()})  # ids are never reused or renumbered

    def test_area_points_are_marked_as_representative(self):
        c = connect()
        cur = c.cursor(dictionary=True)
        cur.execute("SELECT p.name, g.accuracy_m FROM places p JOIN place_geo g ON g.place_id = p.id AND g.is_display = 1 "
                    "WHERE g.source_ref LIKE 'week11-004:%'")
        acc = {r['name']: float(r['accuracy_m']) for r in cur.fetchall()}
        c.close()
        self.assertGreaterEqual(acc['مزدلفة'], 2000)
        self.assertGreaterEqual(acc['منى'], 2000)
        for building in ('مسجد الخيف', 'مسجد المشعر الحرام', 'مسجد التنعيم (مسجد عائشة)', 'مسجد الجن'):
            self.assertLessEqual(acc[building], 75)

    def test_photo_is_stored_in_mysql_not_on_disk(self):
        import io
        from pathlib import Path
        jpeg = b'\xff\xd8\xff\xe0' + secrets.token_bytes(256)
        data = dict(name=f'سوق مقترح بصورة {self.tag}', category_key='markets', description='اقتراح بصورة للاختبار المعزول.',
                    latitude='21.4100', longitude='39.8200', image=(io.BytesIO(jpeg), 'x.jpg'))
        created = self.client.post('/suggestions', data=data, headers=self.auth('other'), content_type='multipart/form-data')
        self.assertEqual(created.status_code, 201, created.get_json())
        sid = created.get_json()['suggestion']['id']
        self.assertFalse((Path(__file__).resolve().parents[1] / 'uploads').exists())
        c = connect()  # an independent connection, like the server after a restart
        cur = c.cursor()
        cur.execute('SELECT mime, LENGTH(data) FROM place_suggestion_images WHERE suggestion_id = %s', (sid,))
        self.assertEqual(cur.fetchone(), ('image/jpeg', len(jpeg)))
        c.close()
        self.assertEqual(self.client.get(f'/admin/suggestions/{sid}/image', headers=self.auth('other')).status_code, 403)
        image = self.client.get(f'/admin/suggestions/{sid}/image', headers=self.auth('admin'))
        self.assertEqual((image.status_code, image.data), (200, jpeg))
        self.client.post(f'/admin/suggestions/{sid}/reject', json={'reason': 'اختبار'}, headers=self.auth('admin'))

    def test_photo_size_limits_and_listing_stays_light(self):
        import io
        import time
        from place_suggestions import MAX_IMAGE_BYTES
        big = b'\xff\xd8\xff\xe0' + b'\x00' * (MAX_IMAGE_BYTES - 4)  # exactly 5 MB
        form = lambda name, img: dict(name=name, category_key='museums_culture', description='اختبار حد حجم الصورة فقط.',
                                      latitude='21.4400', longitude='39.8100', image=(io.BytesIO(img), 'x.jpg'))
        over = self.client.post('/suggestions', data=form(f'صورة أكبر {self.tag}', big + b'\x00'), headers=self.auth('user'),
                                content_type='multipart/form-data')
        self.assertEqual(over.status_code, 413)
        c = connect(); cur = c.cursor(); cur.execute('SELECT @@max_allowed_packet'); packet = cur.fetchone()[0]; c.close()
        fits = len(big) * 2 <= packet - 64 * 1024  # worst-case escaping, same rule as the server
        ok = self.client.post('/suggestions', data=form(f'صورة 5MB {self.tag}', big), headers=self.auth('user'),
                              content_type='multipart/form-data')
        if not fits:  # e.g. local XAMPP max_allowed_packet = 1 MB: clear 413, not 500; Blitz default is 16 MB
            self.assertEqual((ok.status_code, ok.get_json()['error_code']), (413, 'image_too_large'))
            big = big[:(packet - 128 * 1024) // 2]
            ok = self.client.post('/suggestions', data=form(f'صورة أصغر {self.tag}', big), headers=self.auth('user'),
                                  content_type='multipart/form-data')
        self.assertEqual(ok.status_code, 201, ok.get_json())
        sid = ok.get_json()['suggestion']['id']
        t = time.perf_counter()
        listed = self.client.get('/admin/suggestions?status=all', headers=self.auth('admin'))
        list_seconds = time.perf_counter() - t
        self.assertLess(len(listed.data), 100_000)  # the list never carries photo bytes
        self.assertLess(list_seconds, 1.0)
        t = time.perf_counter()
        self.assertEqual(len(self.client.get('/places?scope=landmarks').get_json()['places']), 13)
        self.assertLess(time.perf_counter() - t, 1.0)
        image = self.client.get(f'/admin/suggestions/{sid}/image', headers=self.auth('admin'))
        self.assertEqual((image.status_code, len(image.data)), (200, len(big)))
        self.client.post(f'/admin/suggestions/{sid}/reject', json={'reason': 'اختبار'}, headers=self.auth('admin'))

    def test_coordinates_explained_two_sources_within_stated_radius(self):
        import math
        c = connect()
        cur = c.cursor(dictionary=True)
        cur.execute("SELECT g.place_id, g.latitude, g.longitude, g.accuracy_m, g.is_display, g.notes FROM place_geo g "
                    "WHERE g.source_ref LIKE 'week11-004:%' ORDER BY g.place_id, g.is_display DESC")
        rows = cur.fetchall()
        c.close()
        def dist(a, b):
            la1, lo1, la2, lo2 = map(math.radians, (a[0], a[1], b[0], b[1]))
            h = math.sin((la2 - la1) / 2) ** 2 + math.cos(la1) * math.cos(la2) * math.sin((lo2 - lo1) / 2) ** 2
            return 2 * 6371000 * math.asin(math.sqrt(h))
        display = {r['place_id']: r for r in rows if r['is_display']}
        self.assertEqual(len(display), 9)
        for r in display.values():
            self.assertTrue(r['notes'] and r['accuracy_m'], r['place_id'])  # every point says what it represents
        for r in (r for r in rows if not r['is_display']):
            d = display[r['place_id']]
            gap = dist((float(d['latitude']), float(d['longitude'])), (float(r['latitude']), float(r['longitude'])))
            self.assertLessEqual(gap, float(d['accuracy_m']), f"place {r['place_id']}: {gap:.0f} m > {d['accuracy_m']}")

    def test_relations_and_google_link_and_rating_source(self):
        by_name = {p['name']: p for p in self.places()}
        mina = by_name['منى']['id']
        self.assertIn({'id': mina, 'relation': 'part_of'}, by_name['مسجد الخيف']['related_places'])
        self.assertIn({'id': by_name['جبل النور']['id'], 'relation': 'located_on'}, by_name['غار حراء']['related_places'])
        self.assertIn({'id': by_name['غار حراء']['id'], 'relation': 'contains'}, by_name['جبل النور']['related_places'])
        self.assertEqual(by_name['جبل النور']['related_places'], [{'id': by_name['غار حراء']['id'], 'relation': 'contains'}])  # no Hira district any more
        khayf = by_name['مسجد الخيف']
        self.assertTrue(khayf['google_maps_url'].startswith('https://www.google.com/maps/search/?api=1&query='))
        self.assertEqual((khayf['rating_source'], khayf['rating'], khayf['review_count']), ('makkah_tura', 0.0, 0))

    def test_new_landmarks_stay_out_of_recognition_until_checked(self):
        c = connect()
        cur = c.cursor(dictionary=True)
        cur.execute('SELECT * FROM places ORDER BY id')
        pool = {p['name'] for p in LC.recognition_pool(cur.fetchall())}
        c.close()
        self.assertIn('المسجد الحرام', pool)
        self.assertNotIn('منى', pool)
        self.assertFalse({'متحف القرآن الكريم', 'حي حراء الثقافي'} & pool)
        self.assertEqual(len(pool), 4)  # recognition still sees only the four original landmarks

    def test_suggestion_lifecycle_with_real_sql(self):
        name = f'معلم تجريبي {self.tag}'
        body = dict(name=name, category_key='markets', description='سوق مقترح للاختبار المعزول فقط.',
                    latitude=21.4300, longitude=39.8300)
        self.assertEqual(self.client.post('/suggestions', json=body).status_code, 401)
        created = self.client.post('/suggestions', json=body, headers=self.auth('user'))
        self.assertEqual(created.status_code, 201, created.get_json())
        sid = created.get_json()['suggestion']['id']
        self.assertNotIn(name, {p['name'] for p in self.places()})
        dup = self.client.post('/suggestions', json={**body, 'latitude': 21.44}, headers=self.auth('other'))
        self.assertEqual(dup.get_json()['error_code'], 'duplicate_pending')
        exists = self.client.post('/suggestions', json={**body, 'name': 'مسجد نمرة', 'latitude': 21.36}, headers=self.auth('other'))
        self.assertEqual(exists.get_json()['error_code'], 'already_exists')
        self.assertEqual(self.client.get('/admin/suggestions', headers=self.auth('user')).status_code, 403)
        listed = self.client.get('/admin/suggestions', headers=self.auth('admin')).get_json()['suggestions']
        self.assertIn(sid, [s['id'] for s in listed])
        approved = self.client.post(f'/admin/suggestions/{sid}/approve', json={'note': 'اختبار معزول'}, headers=self.auth('admin'))
        self.assertEqual(approved.status_code, 200, approved.get_json())
        place_id = approved.get_json()['suggestion']['place_id']
        public = {p['name']: p for p in self.places('?scope=landmarks')}
        self.assertEqual(public[name]['categories'], ['markets'])
        c = connect()
        cur = c.cursor(dictionary=True)
        cur.execute('SELECT recognition_enabled, category FROM places WHERE id=%s', (place_id,))
        self.assertEqual(cur.fetchone(), {'recognition_enabled': 0, 'category': 'أسواق'})
        cur.execute('SELECT status, reviewed_by, reviewed_at IS NOT NULL AS decided FROM place_suggestions WHERE id=%s', (sid,))
        self.assertEqual(cur.fetchone(), {'status': 'approved', 'reviewed_by': self.users['admin'], 'decided': 1})
        c.close()
        self.assertEqual(self.client.post(f'/admin/suggestions/{sid}/approve', json={}, headers=self.auth('admin')).status_code, 409)

    def test_reject_requires_reason_and_check_constraint_enforced(self):
        body = dict(name=f'اقتراح مرفوض {self.tag}', category_key='historical', description='اقتراح سيُرفض في الاختبار.',
                    latitude=21.4000, longitude=39.8500)
        sid = self.client.post('/suggestions', json=body, headers=self.auth('other')).get_json()['suggestion']['id']
        self.assertEqual(self.client.post(f'/admin/suggestions/{sid}/reject', json={}, headers=self.auth('admin')).status_code, 400)
        self.assertEqual(self.client.post(f'/admin/suggestions/{sid}/reject', json={'reason': 'لا مصدر'}, headers=self.auth('admin')).status_code, 200)
        mine = self.client.get('/suggestions/mine', headers=self.auth('other')).get_json()['suggestions']
        self.assertEqual([(s['status'], s['decision_reason']) for s in mine if s['id'] == sid], [('rejected', 'لا مصدر')])
        c = connect()
        cur = c.cursor()
        with self.assertRaises(mysql.connector.Error):  # CHECK chk_ps_reason, enforced by MariaDB
            cur.execute("UPDATE place_suggestions SET decision_reason = NULL WHERE id = %s", (sid,))
        c.rollback()
        c.close()


if __name__ == '__main__':
    unittest.main()
