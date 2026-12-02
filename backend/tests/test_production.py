"""Offline deployment contracts: no project database or provider access."""
import ast
import importlib.util
import json
import os
from pathlib import Path
import socket
import sys
import unittest
from unittest.mock import Mock, patch

from flask import Flask
from mysql.connector.errors import DatabaseError
BACKEND = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(BACKEND))
from production import PUBLIC_ORIGIN, SERVER_ERROR, allowed_origins, configure_production
from test_place_reviews import APP


class CorsTests(unittest.TestCase):
    def app(self, **environment):
        app = Flask('cors_test')
        with patch.dict(os.environ, environment, clear=True):
            configure_production(app)
        app.add_url_rule('/places', view_func=lambda: {'success': True})
        return app.test_client()

    def test_production_defaults_to_exact_base44_origin(self):
        client = self.app(APP_ENV='production')
        for origin, allowed in ((PUBLIC_ORIGIN, True), ('https://evil.invalid', False),
                                (PUBLIC_ORIGIN + '.evil.invalid', False),
                                ('http://localhost:8080', False)):
            with self.subTest(origin=origin):
                response = client.get('/places', headers={'Origin': origin})
                self.assertEqual(response.headers.get('Access-Control-Allow-Origin'), origin if allowed else None)

    def test_development_keeps_both_local_web_origins(self):
        client = self.app()
        for origin in ('http://localhost:8080', 'http://127.0.0.1:8080', PUBLIC_ORIGIN):
            self.assertEqual(client.get('/places', headers={'Origin': origin}).headers['Access-Control-Allow-Origin'], origin)

    def test_explicit_origins_replace_defaults_and_allow_auth_preflight(self):
        client = self.app(APP_ENV='production', CORS_ALLOWED_ORIGINS='https://preview.example.invalid')
        response = client.options('/places', headers={
            'Origin': 'https://preview.example.invalid', 'Access-Control-Request-Method': 'POST',
            'Access-Control-Request-Headers': 'Authorization, Content-Type'})
        self.assertEqual(response.headers['Access-Control-Allow-Origin'], 'https://preview.example.invalid')
        self.assertIn('Authorization', response.headers['Access-Control-Allow-Headers'])
        self.assertIn('Content-Type', response.headers['Access-Control-Allow-Headers'])
        self.assertNotIn('Access-Control-Allow-Credentials', response.headers)
        self.assertNotIn('Access-Control-Allow-Origin', client.get('/places', headers={'Origin': PUBLIC_ORIGIN}).headers)

    def test_invalid_wildcard_or_non_origin_configuration_fails_closed(self):
        for value in ('*', 'https://*.example.invalid', 'https://example.invalid/path',
                      'https://user:private@example.invalid', 'http://example.invalid'):
            with self.subTest(value=value), patch.dict(os.environ, {'CORS_ALLOWED_ORIGINS': value}, clear=True):
                self.assertRaises(ValueError, allowed_origins)

    def test_non_browser_client_still_gets_response(self):
        self.assertEqual(self.app(APP_ENV='production').get('/places').status_code, 200)


class ReadinessAndErrorsTests(unittest.TestCase):
    def setUp(self):
        self.client = APP.app.test_client()
        for guard in (
            patch('mysql.connector.connect', side_effect=AssertionError('Real DB forbidden')),
            patch.object(socket.socket, 'connect', side_effect=AssertionError('Network forbidden')),
            patch.object(APP.client.models, 'generate_content', side_effect=AssertionError('Provider forbidden')),
        ):
            guard.start(); self.addCleanup(guard.stop)

    def connection(self, result=(1,)):
        connection = Mock()
        connection.cursor.return_value.fetchone.return_value = result
        return connection

    def test_ready_queries_database_and_closes_without_writes(self):
        connection = self.connection()
        with patch.object(APP, 'get_db_connection', return_value=connection):
            response = self.client.get('/ready')
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json, {'success': True, 'database_ready': True})
        self.assertEqual(response.headers['Cache-Control'], 'no-store')
        connection.cursor.return_value.execute.assert_called_once_with('SELECT 1')
        connection.cursor.return_value.close.assert_called_once()
        connection.close.assert_called_once()
        connection.commit.assert_not_called()

    def test_ready_connection_failure_is_503_without_details(self):
        with patch.object(APP, 'get_db_connection', side_effect=DatabaseError('PRIVATE_CONNECTION_DETAIL')):
            response = self.client.get('/ready')
        self.assertEqual(response.status_code, 503)
        self.assertEqual(response.json, {'success': False, 'database_ready': False})
        self.assertNotIn('PRIVATE', response.get_data(as_text=True))

    def test_ready_uses_actual_database_url_connector_not_local_settings(self):
        connection = self.connection()
        with patch('dotenv.load_dotenv'):
            spec = importlib.util.spec_from_file_location(
                'readiness_database_under_test', BACKEND / 'database.py'
            )
            database = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(database)
        with patch.dict(os.environ, {
            'DATABASE_URL': 'mysql://test:fake@db.internal:3307/staging',
            'DB_HOST': 'wrong-local.invalid', 'DB_PORT': 'invalid',
        }, clear=True), patch('mysql.connector.connect', return_value=connection) as connector, \
                patch.object(APP, 'get_db_connection', database.get_db_connection):
            response = self.client.get('/ready')
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json, {'success': True, 'database_ready': True})
        connector.assert_called_once_with(
            host='db.internal', port=3307, user='test', password='fake',
            database='staging', connection_timeout=5
        )
        connection.cursor.return_value.execute.assert_called_once_with('SELECT 1')
        connection.cursor.return_value.close.assert_called_once()
        connection.close.assert_called_once()
        connection.commit.assert_not_called()

    def test_ready_successful_select_can_fail_during_cursor_cleanup(self):
        connection = self.connection(result=(1,))
        cursor = connection.cursor.return_value
        cursor.close.side_effect = DatabaseError('PRIVATE_CLEANUP_DETAIL')
        with patch.object(APP, 'get_db_connection', return_value=connection):
            response = self.client.get('/ready')
        cursor.fetchone.assert_called_once()
        self.assertEqual(response.status_code, 503)
        self.assertEqual(response.json, {'success': False, 'database_ready': False})
        self.assertNotIn('PRIVATE', response.get_data(as_text=True))
        connection.close.assert_called_once()

    def test_ready_successful_select_can_fail_during_connection_cleanup(self):
        connection = self.connection(result=(1,))
        connection.close.side_effect = DatabaseError('PRIVATE_CLEANUP_DETAIL')
        with patch.object(APP, 'get_db_connection', return_value=connection):
            response = self.client.get('/ready')
        connection.cursor.return_value.fetchone.assert_called_once()
        connection.cursor.return_value.close.assert_called_once()
        connection.close.assert_called_once()
        self.assertEqual(response.status_code, 503)
        self.assertNotIn('PRIVATE', response.get_data(as_text=True))

    def test_ready_failed_query_and_bad_result_are_not_ready(self):
        for fail in ('query', 'result', 'close'):
            connection = self.connection(result=(0,) if fail == 'result' else (1,))
            if fail == 'query': connection.cursor.return_value.execute.side_effect = DatabaseError('PRIVATE')
            if fail == 'close': connection.cursor.return_value.close.side_effect = RuntimeError('PRIVATE')
            with self.subTest(fail=fail), patch.object(APP, 'get_db_connection', return_value=connection):
                self.assertEqual(self.client.get('/ready').status_code, 503)
            connection.close.assert_called_once()

    def test_health_keeps_existing_200_and_flags_on_database_failure(self):
        with patch.object(APP, 'get_db_connection', side_effect=DatabaseError('PRIVATE')):
            response = self.client.get('/health')
        self.assertEqual(response.status_code, 200)
        self.assertTrue(response.json['success'])
        self.assertFalse(response.json['database_ready'])
        self.assertIn('recognition_ready', response.json)
        self.assertIn('scope', response.json)

    def test_public_and_auth_database_failures_keep_status_but_hide_details(self):
        with patch.object(APP, 'get_db_connection', side_effect=DatabaseError('PRIVATE_SQL_PASSWORD')):
            responses = [self.client.get('/places'), self.client.get('/places/1'),
                         self.client.get('/places/1/reviews'),
                         self.client.post('/login', json={'email': 'test@example.invalid', 'password': 'test-only'})]
        for response in responses:
            self.assertEqual(response.status_code, 500)
            self.assertEqual(response.json, {'success': False, 'error': SERVER_ERROR})

    def test_authenticated_database_failure_does_not_leak(self):
        token = APP._create_auth_token(1)
        with patch.object(APP, 'get_db_connection', side_effect=DatabaseError('PRIVATE_SQL_PASSWORD')), \
                self.assertLogs(APP.app.logger, level='ERROR'):
            response = self.client.get('/admin/places', headers={'Authorization': 'Bearer ' + token})
        self.assertEqual(response.status_code, 500)
        self.assertNotIn('PRIVATE', response.get_data(as_text=True))

    def test_unhandled_failure_has_json_error(self):
        app = Flask('unhandled_test')
        configure_production(app)
        @app.get('/failure')
        def fail():
            raise RuntimeError('PRIVATE_UNHANDLED_DETAIL')
        with self.assertLogs(app.logger, level='ERROR'):
            response = app.test_client().get('/failure')
        self.assertEqual(response.status_code, 500)
        self.assertEqual(response.json, {'success': False, 'error': SERVER_ERROR})

    def test_all_500_return_expressions_exclude_exception_stringification(self):
        tree = ast.parse((BACKEND / 'app.py').read_text())
        for node in ast.walk(tree):
            if isinstance(node, ast.Return) and isinstance(node.value, ast.Tuple):
                values = node.value.elts
                if len(values) == 2 and isinstance(values[1], ast.Constant) and values[1].value == 500:
                    self.assertNotIn('str(e)', ast.unparse(values[0]))


class DeploymentFilesTests(unittest.TestCase):
    def test_gunicorn_binds_injected_port(self):
        spec = importlib.util.spec_from_file_location('gunicorn_test_config', BACKEND / 'gunicorn.conf.py')
        config = importlib.util.module_from_spec(spec)
        with patch.dict(os.environ, {'PORT': '12345'}): spec.loader.exec_module(config)
        self.assertEqual(config.bind, '0.0.0.0:12345')
        self.assertEqual(config.workers, 1)
        self.assertNotIn('%(q)', config.access_log_format)

    def test_railway_uses_readiness_and_production_server(self):
        config = json.loads((BACKEND / 'railway.json').read_text())
        self.assertEqual(config['deploy']['healthcheckPath'], '/ready')
        self.assertIn('gunicorn', config['deploy']['startCommand'])
        self.assertEqual(config['build']['builder'], 'DOCKERFILE')

    def test_docker_only_copies_allowlisted_runtime_files(self):
        dockerfile = (BACKEND / 'Dockerfile').read_text()
        copies = [line.split()[1:-1] for line in dockerfile.splitlines() if line.startswith('COPY ')]
        allowed = {'requirements.txt', 'requirements.lock', 'app.py', 'database.py', 'admin_content.py',
                   'review_content.py', 'production.py', 'public_images.py', 'recognition_access.py', 'google_ratings.py',
                   'auth_rate_limit.py', 'heritage_content.py', 'landmark_catalog.py', 'recognition_v3.py', 'place_suggestions.py',
                   'public_place_assets/', 'gunicorn.conf.py'}
        self.assertEqual({name for group in copies for name in group}, allowed)
        self.assertIn('USER appuser', dockerfile)
        patterns = (BACKEND / '.dockerignore').read_text().splitlines()
        self.assertEqual(patterns[0], '**')
        self.assertTrue(all('!' + name in patterns for name in allowed))

    def test_example_has_names_only_and_upload_excludes_private_files(self):
        for line in (BACKEND / '.env.example').read_text().splitlines():
            if line and not line.startswith('#'): self.assertEqual(line.split('=', 1)[1], '')
        patterns = (BACKEND / '.railwayignore').read_text().splitlines()
        for required in ('.env', '*.sql', '*.tar.gz', '*.zip'):
            self.assertIn(required, patterns)

    def test_direct_pins_match_resolved_lock_and_python_matches_docker(self):
        def pins(name):
            return {line.split('==')[0].lower().replace('_', '-'): '==' + line.split('==')[1]
                    for line in (BACKEND / name).read_text().splitlines()
                    if line and not line.startswith('#')}
        locked = pins('requirements.lock')
        for name, specifier in pins('requirements.txt').items():
            self.assertTrue(specifier.startswith('=='))
            self.assertEqual(specifier, locked[name])
        version = (BACKEND / '.python-version').read_text().strip()
        self.assertIn('FROM python:' + version + '-slim', (BACKEND / 'Dockerfile').read_text())
