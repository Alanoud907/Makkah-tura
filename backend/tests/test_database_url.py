"""Connection configuration tests: no .env loading or real database/network."""
import importlib.util
import os
from pathlib import Path
import socket
import traceback
import unittest
from unittest.mock import patch


with patch('dotenv.load_dotenv'):
    spec = importlib.util.spec_from_file_location(
        'database_url_under_test', Path(__file__).resolve().parents[1] / 'database.py'
    )
    DATABASE = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(DATABASE)


class DatabaseUrlTests(unittest.TestCase):
    def setUp(self):
        environment = patch.dict(os.environ, {}, clear=True)
        environment.start()
        self.addCleanup(environment.stop)
        connector = patch.object(DATABASE.mysql.connector, 'connect')
        self.connect = connector.start()
        self.addCleanup(connector.stop)
        network = patch.object(socket.socket, 'connect', side_effect=AssertionError('Network forbidden'))
        network.start()
        self.addCleanup(network.stop)

    def test_valid_url_takes_precedence_over_local_settings(self):
        os.environ.update(DATABASE_URL='mysql://test:fake@db.internal:3306/staging',
                          DB_HOST='local.invalid', DB_NAME='local', DB_PORT='invalid')
        self.assertIs(DATABASE.get_db_connection(), self.connect.return_value)
        self.connect.assert_called_once_with(
            host='db.internal', user='test', password='fake', database='staging',
            port=3306, connection_timeout=5
        )

    def test_encoded_user_password_and_database_are_decoded_once(self):
        os.environ['DATABASE_URL'] = 'mysql://test%40team:p%40ss%3A%2F%23%25%2B@db.internal/test%20db'
        DATABASE.get_db_connection()
        self.connect.assert_called_once_with(
            host='db.internal', user='test@team', password='p@ss:/#%+', database='test db',
            port=3306, connection_timeout=5
        )

    def test_encoded_percent_is_not_decoded_twice(self):
        os.environ['DATABASE_URL'] = 'mysql://test:p%2540ss@db.internal/staging'
        DATABASE.get_db_connection()
        self.assertEqual(self.connect.call_args.kwargs['password'], 'p%40ss')

    def test_missing_url_port_defaults_to_3306(self):
        os.environ['DATABASE_URL'] = 'mysql://test:fake@db.internal/staging'
        DATABASE.get_db_connection()
        self.assertEqual(self.connect.call_args.kwargs['port'], 3306)

    def test_explicit_url_port_is_used(self):
        os.environ['DATABASE_URL'] = 'mysql://test:fake@db.internal:3307/staging'
        DATABASE.get_db_connection()
        self.assertEqual(self.connect.call_args.kwargs['port'], 3307)

    def test_bracketed_ipv6_hostname(self):
        os.environ['DATABASE_URL'] = 'mysql://test:fake@[::1]:3307/staging'
        DATABASE.get_db_connection()
        self.assertEqual(self.connect.call_args.kwargs['host'], '::1')

    def test_invalid_urls_never_connect_or_fall_back(self):
        invalid = [
            '', ' ', 'not-a-url', 'postgresql://test:fake@host/db',
            'mysql://test:fake@/db', 'mysql://:fake@host/db', 'mysql://test@host/db',
            'mysql://test:fake@host', 'mysql://test:fake@host/',
            'mysql://test:fake@host/db/extra', 'mysql://test:fake@host/db%2Fextra',
            'mysql://test:fake@host:invalid/db', 'mysql://test:fake@host:0/db',
            'mysql://test:fake@host:/db',
            'mysql://test:fake@host:65536/db', 'mysql://test:fake@[bad/db',
            'mysql://test:fake@host/db?ssl=false', 'mysql://test:fake@host/db#fragment',
            'mysql://test:fake@host/db?', 'mysql://test:fake@host/db#',
            'mysql://test:bad%ZZ@host/db', 'mysql://test:bad%FF@host/db',
            'mysql://test:bad%00@host/db', 'mysql://test:bad\nvalue@host/db',
            'mysql://test:unescaped@value@host/db',
        ]
        for value in invalid:
            with self.subTest(case=invalid.index(value)):
                os.environ.update(DATABASE_URL=value, DB_HOST='local.invalid', DB_NAME='local')
                with self.assertRaisesRegex(ValueError, '^Invalid DATABASE_URL configuration\\.$'):
                    DATABASE.get_db_connection()
                self.connect.assert_not_called()

    def test_invalid_url_error_and_traceback_hide_input(self):
        marker = 'synthetic-private-marker'
        os.environ['DATABASE_URL'] = 'mysql://test:' + marker + '@host:' + marker + '/db'
        try:
            DATABASE.get_db_connection()
        except ValueError as error:
            self.assertEqual(str(error), 'Invalid DATABASE_URL configuration.')
            self.assertNotIn(marker, traceback.format_exc())
            self.assertTrue(error.__suppress_context__)
        else:
            self.fail('Invalid URL was accepted')
        self.connect.assert_not_called()

    def test_local_xampp_settings_are_preserved(self):
        os.environ.update(DB_HOST='127.0.0.1', DB_PORT='3307', DB_USER='test',
                          DB_PASSWORD='', DB_NAME='local_test')
        DATABASE.get_db_connection()
        self.connect.assert_called_once_with(
            host='127.0.0.1', port=3307, user='test', password='',
            database='local_test', connection_timeout=5
        )

    def test_local_default_port_is_preserved(self):
        os.environ.update(DB_HOST='localhost', DB_USER='test', DB_PASSWORD='fake', DB_NAME='local_test')
        DATABASE.get_db_connection()
        self.assertEqual(self.connect.call_args.kwargs['port'], 3306)

    def test_local_invalid_port_keeps_existing_failure_behavior(self):
        os.environ['DB_PORT'] = ''
        with self.assertRaises(ValueError):
            DATABASE.get_db_connection()
        self.connect.assert_not_called()


if __name__ == '__main__':
    unittest.main()
