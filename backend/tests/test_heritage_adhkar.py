"""Migration 002 (place_heritage, adhkar) and its public read endpoints.

Unit tests use the Flask test client with an in-memory fake cursor (no real DB, no network).
The integration test runs only when Docker and a local mariadb:11.4 image are available; it
loads schema.sql + seed_public.sql into a throwaway container, applies 002 + rollback and
removes the container. It never pulls images and never touches a shared database.
"""
import os
import secrets
import shutil
import subprocess
import time
import unittest
from pathlib import Path

import mysql.connector
from mysql.connector import errors as mysql_errors
from flask import Flask

from test_recognition import APP as MODULE
from heritage_content import register_heritage_routes

BACKEND = Path(__file__).resolve().parents[1]
DB_DIR = BACKEND / 'db'
MIGRATION = DB_DIR / 'migrations' / '002_heritage_adhkar.sql'
ROLLBACK = DB_DIR / 'migrations' / '002_heritage_adhkar.rollback.sql'

HERITAGE_ROWS = [
    {'place_id': 6, 'review_status': 'approved', 'origin_ar': 'أصل', 'origin_en': 'Origin',
     'history_ar': 'تاريخ', 'history_en': 'History', 'significance_ar': 'مكانة',
     'significance_en': 'Significance', 'source_ar': 'مصدر', 'source_en': 'Source',
     'reviewed_on': '2026-10-31'},
    {'place_id': 7, 'review_status': 'pending', 'origin_ar': 'غير مراجع', 'origin_en': 'Unreviewed'},
    {'place_id': 8, 'review_status': 'rejected', 'origin_ar': 'مرفوض', 'origin_en': 'Rejected'},
]
ADHKAR_ROWS = [
    {'id': 2, 'slug': 'approved-b', 'review_status': 'approved', 'sort_order': 2, 'title_ar': 'ب',
     'title_en': 'B', 'text_ar': 'نص ب', 'text_en': 'Text B', 'meaning_ar': None, 'meaning_en': None,
     'target': 3, 'source': 'S'},
    {'id': 1, 'slug': 'approved-a', 'review_status': 'approved', 'sort_order': 1, 'title_ar': 'أ',
     'title_en': 'A', 'text_ar': 'نص أ', 'text_en': 'Text A', 'meaning_ar': 'معنى', 'meaning_en': 'Meaning',
     'target': 33, 'source': 'S'},
    {'id': 3, 'slug': 'pending', 'review_status': 'pending', 'sort_order': 0, 'title_ar': 'معلق',
     'title_en': 'Pending', 'text_ar': 'لم يراجع', 'text_en': 'Not reviewed'},
    {'id': 4, 'slug': 'rejected', 'review_status': 'rejected', 'sort_order': 0, 'title_ar': 'مرفوض',
     'title_en': 'Rejected', 'text_ar': 'مرفوض', 'text_en': 'Rejected'},
]


def missing_table_error():
    return mysql_errors.ProgrammingError(msg="Table 'makkah_tura.adhkar' doesn't exist", errno=1146)


class FakeCursor:
    """Read-only; filters by review_status only if the SQL asks for it, like the database."""

    def __init__(self, places=(6, 7, 8), fail=None):
        self.places, self.fail, self.statements, self.result = set(places), fail, [], None

    def execute(self, sql, params=None):
        self.statements.append(sql)
        if not sql.lstrip().upper().startswith('SELECT'):
            raise AssertionError('Database writes forbidden')
        if 'FROM places' in sql:
            self.result = [{'id': params[0]}] if params[0] in self.places else []
            return
        if self.fail is not None:
            raise self.fail
        approved_only = "review_status = 'approved'" in sql
        if 'FROM place_heritage' in sql:
            rows = [r for r in HERITAGE_ROWS if r['place_id'] == params[0]]
        else:
            rows = sorted(ADHKAR_ROWS, key=lambda r: (r['sort_order'], r['id']))
        rows = [r for r in rows if r['review_status'] == 'approved' or not approved_only]
        self.result = [{k: v for k, v in r.items() if k != 'review_status'} for r in rows]

    def fetchone(self):
        return self.result[0] if self.result else None

    def fetchall(self):
        return list(self.result)

    def close(self):
        pass


class HeritageAdhkarEndpointTests(unittest.TestCase):
    def setUp(self):
        self.client = MODULE.app.test_client()
        self.addCleanup(setattr, MODULE._test_connect, 'side_effect', MODULE._test_connect.side_effect)
        self.use_cursor(FakeCursor())

    def use_cursor(self, cursor):
        self.cursor = cursor
        connection = type('Conn', (), {'cursor': lambda _self, **_kw: cursor, 'close': lambda _self: None})()
        MODULE._test_connect.side_effect = lambda: connection

    def test_heritage_returns_approved_row_with_ar_and_en_fields(self):
        response = self.client.get('/places/6/heritage')
        self.assertEqual(response.status_code, 200)
        body = response.get_json()
        self.assertTrue(body['success'])
        self.assertTrue(body['available'])
        for field in ('origin', 'history', 'significance', 'source'):
            self.assertIn(field + '_ar', body['heritage'])
            self.assertIn(field + '_en', body['heritage'])
        self.assertEqual(body['heritage']['history_en'], 'History')
        self.assertEqual(body['heritage']['origin_ar'], 'أصل')
        self.assertNotIn('reviewed_by', body['heritage'])

    def test_pending_and_rejected_heritage_are_hidden(self):
        for place_id in (7, 8):
            with self.subTest(place_id=place_id):
                body = self.client.get(f'/places/{place_id}/heritage').get_json()
                self.assertEqual(body, {'success': True, 'available': True, 'heritage': None})

    def test_adhkar_only_approved_in_order(self):
        response = self.client.get('/adhkar')
        self.assertEqual(response.status_code, 200)
        body = response.get_json()
        self.assertTrue(body['success'] and body['available'])
        self.assertEqual([d['slug'] for d in body['adhkar']], ['approved-a', 'approved-b'])
        for key in ('title_ar', 'title_en', 'text_ar', 'text_en', 'meaning_ar', 'meaning_en', 'target', 'source'):
            self.assertIn(key, body['adhkar'][0])
        self.assertNotIn('Not reviewed', response.get_data(as_text=True))
        self.assertNotIn('Rejected', response.get_data(as_text=True))

    def test_unknown_place_is_404(self):
        response = self.client.get('/places/999/heritage')
        self.assertEqual(response.status_code, 404)
        self.assertFalse(response.get_json()['success'])

    def test_missing_tables_answer_available_false(self):
        self.use_cursor(FakeCursor(fail=missing_table_error()))
        heritage = self.client.get('/places/6/heritage')
        self.assertEqual(heritage.status_code, 200)
        self.assertEqual(heritage.get_json(), {'success': True, 'available': False, 'heritage': None})
        adhkar = self.client.get('/adhkar')
        self.assertEqual(adhkar.status_code, 200)
        self.assertEqual(adhkar.get_json(), {'success': True, 'available': False, 'adhkar': []})

    def test_missing_table_still_404_for_unknown_place(self):
        self.use_cursor(FakeCursor(fail=missing_table_error()))
        self.assertEqual(self.client.get('/places/999/heritage').status_code, 404)

    def test_other_database_errors_stay_500(self):
        for error in (mysql_errors.ProgrammingError(msg='Unknown column', errno=1054),
                      mysql_errors.OperationalError(msg='Lost connection', errno=2013),
                      RuntimeError('unexpected')):
            with self.subTest(error=type(error).__name__):
                self.use_cursor(FakeCursor(fail=error))
                for path in ('/places/6/heritage', '/adhkar'):
                    with self.assertLogs(MODULE.app.logger, 'ERROR'):
                        response = self.client.get(path)
                    self.assertEqual(response.status_code, 500)
                    self.assertFalse(response.get_json()['success'])
                    self.assertNotIn('Lost connection', response.get_data(as_text=True))

    def test_connection_failure_is_500(self):
        MODULE._test_connect.side_effect = mysql_errors.InterfaceError(msg='refused', errno=2003)
        with self.assertLogs(MODULE.app.logger, 'ERROR'):
            self.assertEqual(self.client.get('/adhkar').status_code, 500)

    def test_no_auth_needed_and_bad_token_ignored(self):
        for headers in ({}, {'Authorization': 'Bearer not-a-token'}):
            with self.subTest(headers=headers):
                self.assertEqual(self.client.get('/adhkar', headers=headers).status_code, 200)
                self.assertEqual(self.client.get('/places/6/heritage', headers=headers).status_code, 200)
        self.assertFalse(any('users' in sql for sql in self.cursor.statements))

    def test_get_only(self):
        self.assertEqual(self.client.post('/adhkar').status_code, 405)
        self.assertEqual(self.client.delete('/places/6/heritage').status_code, 405)


def _docker_ready():
    if os.getenv('MAKKAH_SKIP_DOCKER_TESTS') or not shutil.which('docker'):
        return False
    try:
        return subprocess.run(['docker', 'image', 'inspect', 'mariadb:11.4'], capture_output=True,
                              timeout=20).returncode == 0
    except (OSError, subprocess.SubprocessError):
        return False


@unittest.skipUnless(_docker_ready(), 'Docker or local mariadb:11.4 image unavailable')
class Migration002IntegrationTests(unittest.TestCase):
    """Throwaway mariadb:11.4 on 127.0.0.1; container removed in cleanup."""

    @classmethod
    def setUpClass(cls):
        cls.password = secrets.token_hex(16)
        cls.name = 'makkah_mig002_test_' + secrets.token_hex(4)
        subprocess.run(['docker', 'run', '-d', '--rm', '--name', cls.name, '-p', '127.0.0.1::3306',
                        '-e', 'MARIADB_ROOT_PASSWORD=' + cls.password, 'mariadb:11.4'],
                       check=True, capture_output=True, timeout=60)
        cls.addClassCleanup(subprocess.run, ['docker', 'rm', '-f', cls.name], capture_output=True, timeout=60)
        port = subprocess.run(['docker', 'port', cls.name, '3306/tcp'], check=True, capture_output=True,
                              text=True, timeout=20).stdout.split()[0].rsplit(':', 1)[1]
        cls.options = dict(host='127.0.0.1', port=int(port), user='root', password=cls.password,
                           connection_timeout=5)
        deadline = time.time() + 120
        while True:  # TCP only answers once the init server has been replaced by the real one.
            try:
                mysql.connector.connect(**cls.options).close()
                break
            except mysql_errors.Error:
                if time.time() > deadline:
                    raise
                time.sleep(1)
        cls.sql_file(DB_DIR / 'schema.sql', database=None)
        cls.sql_file(DB_DIR / 'seed_public.sql')

    @classmethod
    def sql_file(cls, path, database='makkah_tura'):
        command = ['docker', 'exec', '-i', '-e', 'MYSQL_PWD=' + cls.password, cls.name,
                   'mariadb', '-uroot', '--default-character-set=utf8mb4']
        if database:
            command.append(database)
        result = subprocess.run(command, input=path.read_bytes(), capture_output=True, timeout=120)
        if result.returncode:
            raise AssertionError(f'{path.name} failed: {result.stderr.decode(errors="replace")[:500]}')

    def connect(self):
        return mysql.connector.connect(database='makkah_tura', **self.options)

    def query(self, sql, params=(), write=False):
        connection = self.connect()
        try:
            cursor = connection.cursor()
            cursor.execute(sql, params)
            rows = None if write else cursor.fetchall()
            connection.commit()
            return rows
        finally:
            connection.close()

    def columns(self, table):
        return {row[0] for row in self.query(
            'SELECT column_name FROM information_schema.columns WHERE table_schema=%s AND table_name=%s',
            ('makkah_tura', table))}

    def client(self):
        app = Flask('migration002')
        register_heritage_routes(app, self.connect)
        return app.test_client()

    def test_apply_use_and_rollback(self):
        client = self.client()
        place_ids = [row[0] for row in self.query('SELECT id FROM places ORDER BY id LIMIT 3')]
        self.assertEqual(len(place_ids), 3, 'seed_public.sql should provide places')
        before = self.query('SELECT COUNT(*) FROM places')[0][0]

        # Before 002: tables missing -> real MariaDB 1146 -> available false.
        self.assertEqual(client.get('/adhkar').get_json(), {'success': True, 'available': False, 'adhkar': []})
        self.assertEqual(client.get(f'/places/{place_ids[0]}/heritage').get_json()['available'], False)
        self.assertEqual(client.get('/places/999999/heritage').status_code, 404)

        self.sql_file(MIGRATION)
        self.sql_file(MIGRATION)  # idempotent
        for table in ('place_heritage', 'adhkar'):
            self.assertTrue({'review_status', 'reviewed_by', 'reviewed_on'} <= self.columns(table))
        charset = self.query("SELECT table_collation FROM information_schema.tables WHERE table_schema="
                             "'makkah_tura' AND table_name IN ('place_heritage','adhkar')")
        self.assertEqual({row[0] for row in charset}, {'utf8mb4_unicode_ci'})

        # Defaults to pending; approval without reviewer is refused.
        self.query('INSERT INTO adhkar (slug,title_ar,text_ar) VALUES (%s,%s,%s)', ('p', 'معلق', 'نص'), write=True)
        self.assertEqual(self.query("SELECT review_status FROM adhkar WHERE slug='p'")[0][0], 'pending')
        with self.assertRaises(mysql_errors.Error):
            self.query("INSERT INTO adhkar (slug,title_ar,text_ar,review_status) VALUES ('x','x','x','approved')",
                       write=True)
        self.query("INSERT INTO adhkar (slug,title_ar,title_en,text_ar,text_en,sort_order,review_status,"
                   "reviewed_by,reviewed_on) VALUES ('a','سبحان الله','Glory be to Allah','نص','Text',1,"
                   "'approved','Reviewer','2026-10-31'),('r','مرفوض','Rejected','نص','Text',0,'rejected',"
                   "'Reviewer','2026-10-31')", write=True)
        insert = ("INSERT INTO place_heritage (place_id,origin_ar,origin_en,review_status,reviewed_by,reviewed_on)"
                  " VALUES (%s,%s,%s,%s,%s,%s)")
        self.query(insert, (place_ids[0], 'أصل', 'Origin', 'approved', 'Reviewer', '2026-10-31'), write=True)
        self.query(insert, (place_ids[1], 'معلق', 'Pending', 'pending', None, None), write=True)
        self.query(insert, (place_ids[2], 'مرفوض', 'Rejected', 'rejected', 'Reviewer', '2026-10-31'), write=True)

        adhkar = client.get('/adhkar').get_json()
        self.assertEqual([d['slug'] for d in adhkar['adhkar']], ['a'])
        self.assertEqual(adhkar['adhkar'][0]['title_ar'], 'سبحان الله')
        self.assertEqual(adhkar['adhkar'][0]['reviewed_on'], '2026-10-31')
        approved = client.get(f'/places/{place_ids[0]}/heritage').get_json()
        self.assertEqual((approved['available'], approved['heritage']['origin_en']), (True, 'Origin'))
        for hidden in place_ids[1:]:
            self.assertIsNone(client.get(f'/places/{hidden}/heritage').get_json()['heritage'])

        # FK: ON DELETE CASCADE (throwaway database only).
        self.query('DELETE FROM places WHERE id=%s', (place_ids[2],), write=True)
        self.assertEqual(self.query('SELECT COUNT(*) FROM place_heritage WHERE place_id=%s', (place_ids[2],))[0][0], 0)
        with self.assertRaises(mysql_errors.Error):
            self.query(insert, (999999, 'x', 'x', 'pending', None, None), write=True)

        self.sql_file(ROLLBACK)
        self.sql_file(ROLLBACK)  # idempotent
        self.assertEqual(self.columns('place_heritage') | self.columns('adhkar'), set())
        self.assertEqual(self.query('SELECT COUNT(*) FROM places')[0][0], before - 1)
        self.assertEqual(client.get('/adhkar').get_json()['available'], False)

        # Upgrade path: tables created from the earlier draft gain the review columns, rows stay pending.
        self.query("CREATE TABLE place_heritage (id int(11) NOT NULL AUTO_INCREMENT, place_id int(11) NOT NULL,"
                   " origin_ar text, origin_en text, history_ar text, history_en text, significance_ar text,"
                   " significance_en text, source_ar text, source_en text, base44_id varchar(32),"
                   " PRIMARY KEY (id), UNIQUE KEY uq_place_heritage_place (place_id), CONSTRAINT"
                   " fk_place_heritage_place FOREIGN KEY (place_id) REFERENCES places (id) ON DELETE CASCADE)"
                   " ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci", write=True)
        self.query('INSERT INTO place_heritage (place_id, origin_en) VALUES (%s, %s)', (place_ids[0], 'Draft'),
                   write=True)
        self.sql_file(MIGRATION)
        self.assertTrue({'review_status', 'reviewed_by', 'reviewed_on'} <= self.columns('place_heritage'))
        self.assertEqual(self.query('SELECT review_status FROM place_heritage')[0][0], 'pending')
        self.assertIsNone(client.get(f'/places/{place_ids[0]}/heritage').get_json()['heritage'])
        self.sql_file(ROLLBACK)


if __name__ == '__main__':
    unittest.main()
