"""Six landmark categories on the production-equivalent code (V4, 2026-11-24): code change in landmark_catalog.py + migration 012.

Real MariaDB, isolated test database only (never makkah_tura / production). Covers: /categories answers six keys in order; a library
suggestion FAILS cleanly while the `libraries` row is missing (code deployed before the migration) and WORKS after migration 012; the
suggestion -> admin approval -> /places?category=libraries cycle; migration 012 is idempotent, touches only place_categories, and its
rollback refuses to delete a category that is still referenced. No Gemini, no network. Synthetic rows are removed in tearDownClass.
"""
import os
import re
import secrets
import socket
import unittest
from pathlib import Path
from unittest.mock import patch

import mysql.connector

from test_place_reviews import APP
import landmark_catalog as LC

SOCKET = os.getenv('MAKKAH_W11_SOCKET', '/Applications/XAMPP/xamppfiles/var/mysql/mysql.sock')
DB = os.getenv('MAKKAH_W11_TEST_DB', 'makkah_tura_w11_test')
assert DB not in ('makkah_tura', 'makkah_tura_db', 'makkah_tura_staging'), 'refusing a non-test database'
MIGRATIONS = Path(__file__).resolve().parents[1] / 'db' / 'migrations'
SIX = ['historical', 'mosques', 'museums_culture', 'markets', 'libraries', 'sacred_sites']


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


def run_sql(path):
    text = (MIGRATIONS / path).read_text(encoding='utf-8')
    text = re.sub(r'^\s*--.*$', '', text, flags=re.M)
    c = connect()
    cur = c.cursor()
    for statement in [s.strip() for s in text.split(';') if s.strip()]:
        cur.execute(statement)
    c.commit()
    c.close()


def categories_rows():
    c = connect()
    cur = c.cursor(dictionary=True)
    cur.execute('SELECT category_key, sort_order FROM place_categories ORDER BY sort_order, category_key')
    rows = cur.fetchall()
    c.close()
    return rows


@unittest.skipUnless(os.path.exists(SOCKET) and available(), 'isolated MariaDB test database with migration 003 not available')
class SixCategoriesRealDBTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tag = secrets.token_hex(3)
        c = connect()
        cur = c.cursor()
        cls.users = {}
        for key, role in (('user', 'user'), ('admin', 'admin')):
            cur.execute("INSERT INTO users (name, email, password_hash, user_type, role) VALUES (%s,%s,%s,%s,%s)",
                        (f'اختبار {key}', f'{key}-{cls.tag}@six.invalid', 'not-a-real-hash', 'visitor', role))
            cls.users[key] = cur.lastrowid
        c.commit()
        c.close()
        # Start from the PRODUCTION state: no `libraries` row (003 only).
        run_sql('012_add_libraries_category.rollback.sql')

    @classmethod
    def tearDownClass(cls):
        c = connect()
        cur = c.cursor()
        ids = list(cls.users.values())
        marks = ','.join(['%s'] * len(ids))
        cur.execute(f"SELECT approved_place_id FROM place_suggestions WHERE user_id IN ({marks}) AND approved_place_id IS NOT NULL", ids)
        for (pid,) in cur.fetchall():
            cur.execute('DELETE FROM places WHERE id = %s', (pid,))
        cur.execute(f"DELETE FROM users WHERE id IN ({marks})", ids)
        c.commit()
        c.close()
        run_sql('012_add_libraries_category.rollback.sql')

    def setUp(self):
        for guard in (patch.object(APP, 'get_db_connection', connect),
                      patch.object(socket.socket, 'connect_ex', side_effect=AssertionError('Network forbidden'))):
            guard.start()
            self.addCleanup(guard.stop)
        APP.app.config['SUGGESTION_LIMITER'].entries.clear()
        self.client = APP.app.test_client()

    def auth(self, key):
        return {'Authorization': 'Bearer ' + APP._create_auth_token(self.users[key])}

    def suggest(self, name):
        return self.client.post('/suggestions', data=dict(name=name, category_key='libraries',
                                                          description='اقتراح مكتبة للاختبار المعزول فقط.',
                                                          latitude='21.4200', longitude='39.8300'),
                                headers=self.auth('user'), content_type='multipart/form-data')

    def test_1_categories_endpoint_answers_six_in_order(self):
        body = self.client.get('/categories').get_json()
        self.assertEqual([c['key'] for c in body['categories']], SIX)
        self.assertEqual([c['sort_order'] for c in body['categories']], [1, 2, 3, 4, 5, 6])
        self.assertTrue(all(c['show_on_landmark_map'] for c in body['categories']))
        self.assertEqual({c['key']: c['name_ar'] for c in body['categories']},
                         {'historical': 'المعالم التاريخية', 'mosques': 'المساجد', 'museums_culture': 'المتاحف',
                          'markets': 'الأسواق والمحلات', 'libraries': 'المكتبات', 'sacred_sites': 'المشاعر المقدسة'})
        self.assertEqual(LC.legacy_key('مكتبات'), 'libraries')
        self.assertEqual(LC.KEY_TO_LEGACY['libraries'], 'مكتبات')

    def test_2_before_migration_library_suggestion_does_not_succeed_and_creates_nothing(self):
        self.assertNotIn('libraries', [r['category_key'] for r in categories_rows()])
        before = self.count('place_suggestions')
        response = self.suggest(f'مكتبة قبل الترحيل {self.tag}')
        self.assertNotEqual(response.status_code, 201, response.get_data(as_text=True))
        self.assertEqual(self.count('place_suggestions'), before)  # nothing half-written
        self.assertEqual(self.client.get('/places?category=libraries').status_code, 200)  # reading never breaks

    def test_3_migration_is_idempotent_and_only_touches_place_categories(self):
        snapshot = {t: self.count(t) for t in ('places', 'users', 'place_reviews', 'place_category_links')}
        run_sql('012_add_libraries_category.sql')
        run_sql('012_add_libraries_category.sql')
        rows = categories_rows()
        self.assertEqual([r['category_key'] for r in rows if r['category_key'] in SIX], SIX)
        self.assertEqual(sum(1 for r in rows if r['category_key'] == 'libraries'), 1)
        self.assertEqual({r['category_key']: r['sort_order'] for r in rows}['sacred_sites'], 6)
        names = {r['category_key']: r['name_ar'] for r in self.names()}
        self.assertEqual(names['markets'], 'الأسواق والمحلات')
        self.assertEqual(names['libraries'], 'المكتبات')
        self.assertEqual({t: self.count(t) for t in snapshot}, snapshot)

    def test_4_after_migration_suggestion_approval_and_category_filter_work(self):
        run_sql('012_add_libraries_category.sql')
        created = self.suggest(f'مكتبة اختبار {self.tag}')
        self.assertEqual(created.status_code, 201, created.get_json())
        sid = created.get_json()['suggestion']['id']
        approved = self.client.post(f'/admin/suggestions/{sid}/approve', json={'note': 'اختبار معزول'}, headers=self.auth('admin'))
        self.assertEqual(approved.status_code, 200, approved.get_json())
        place_id = approved.get_json()['suggestion']['place_id']
        listed = self.client.get('/places?category=libraries').get_json()['places']
        mine = [p for p in listed if p['id'] == place_id]
        self.assertEqual(len(mine), 1)
        self.assertEqual(mine[0]['categories'], ['libraries'])
        self.assertEqual(mine[0]['category_key'], 'libraries')
        c = connect()
        cur = c.cursor()
        cur.execute('SELECT category FROM places WHERE id=%s', (place_id,))
        self.assertEqual(cur.fetchone()[0], 'مكتبات')  # legacy text keeps older clients working
        c.close()
        # Other categories are unaffected.
        self.assertNotIn(place_id, [p['id'] for p in self.client.get('/places?category=markets').get_json()['places']])
        self.assertEqual(self.client.get('/places?category=hotels').status_code, 400)

    def test_5_rollback_refuses_to_remove_a_referenced_category(self):
        run_sql('012_add_libraries_category.sql')
        c = connect()
        cur = c.cursor()
        cur.execute("SELECT COUNT(*) FROM place_category_links WHERE category_key='libraries'")
        referenced = cur.fetchone()[0]
        c.close()
        run_sql('012_add_libraries_category.rollback.sql')
        still = 'libraries' in [r['category_key'] for r in categories_rows()]
        self.assertEqual(still, referenced > 0)  # kept while referenced (by test_4's place), removed only when free

    def names(self):
        c = connect()
        cur = c.cursor(dictionary=True)
        cur.execute('SELECT category_key, name_ar FROM place_categories')
        rows = cur.fetchall()
        c.close()
        return rows

    def count(self, table):
        c = connect()
        cur = c.cursor()
        cur.execute(f'SELECT COUNT(*) FROM {table}')
        n = cur.fetchone()[0]
        c.close()
        return n


if __name__ == '__main__':
    unittest.main()
