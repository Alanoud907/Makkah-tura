"""Real Gunicorn HTTP smoke, always with fake DB/provider and no local .env."""
import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request

BACKEND = Path(__file__).resolve().parents[1]


def main():
    with socket.socket() as probe:
        probe.bind(('127.0.0.1', 0))
        port = probe.getsockname()[1]
    with tempfile.TemporaryDirectory(prefix='makkah_gunicorn_smoke_') as temporary:
        Path(temporary, 'offline_wsgi.py').write_text('''
from unittest.mock import Mock, patch
with patch('dotenv.load_dotenv'), patch('google.genai.Client', return_value=Mock()), \\
     patch('mysql.connector.connect', side_effect=AssertionError('Real DB forbidden')), \\
     patch('database.get_db_connection', side_effect=RuntimeError('Offline DB')):
    from app import app
''')
        environment = {
            'PATH': os.defpath, 'PORT': str(port), 'APP_ENV': 'production',
            'PYTHONDONTWRITEBYTECODE': '1', 'GEMINI_API_KEY': 'offline-test-key',
            'APP_SECRET_KEY': 'offline-test-secret',
        }
        process = subprocess.Popen([
            sys.executable, '-B', '-m', 'gunicorn', '--config', 'gunicorn.conf.py',
            '--pythonpath', temporary, '--bind', f'127.0.0.1:{port}',
            '--log-level', 'error', 'offline_wsgi:app',
        ], cwd=BACKEND, env=environment, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        try:
            def request(path, origin=None, method='GET'):
                headers = {'Origin': origin} if origin else {}
                if method == 'OPTIONS':
                    headers.update({'Access-Control-Request-Method': 'GET',
                                    'Access-Control-Request-Headers': 'Authorization'})
                req = urllib.request.Request(f'http://127.0.0.1:{port}' + path, headers=headers, method=method)
                try: response = urllib.request.urlopen(req, timeout=2)
                except urllib.error.HTTPError as error: response = error
                with response:
                    body = response.read()
                    return response.status, response.headers, json.loads(body) if body else None

            deadline = time.monotonic() + 20
            while True:
                try:
                    status, _, health = request('/health')
                    break
                except (urllib.error.URLError, TimeoutError):
                    if process.poll() is not None or time.monotonic() >= deadline:
                        raise AssertionError('Gunicorn did not start; inspect isolated smoke environment.')
                    time.sleep(0.1)
            assert status == 200 and health['database_ready'] is False
            assert request('/ready')[0] == 503
            status, headers, body = request('/places', 'https://makkah-vision-path.base44.app')
            assert status == 500 and body['success'] is False and 'Offline DB' not in body['error']
            assert headers['Access-Control-Allow-Origin'] == 'https://makkah-vision-path.base44.app'
            assert request('/places', 'https://evil.invalid')[1].get('Access-Control-Allow-Origin') is None
            assert request('/places', 'https://makkah-vision-path.base44.app', 'OPTIONS')[0] == 200
            print('Gunicorn smoke: PASS (health 200, ready 503, sanitized error, allowed/denied CORS, preflight).')
        finally:
            process.terminate()
            try: process.wait(timeout=10)
            except subprocess.TimeoutExpired:
                process.kill(); process.wait(timeout=5)
            if process.stderr is not None: process.stderr.close()


if __name__ == '__main__':
    main()
