"""Deployment safety helpers; no database writes or provider calls."""
import os
import re
from urllib.parse import urlsplit

from flask import jsonify
from flask_cors import CORS

PUBLIC_ORIGIN = 'https://makkah-vision-path.base44.app'
LOCAL_ORIGINS = ('http://127.0.0.1:8080', 'http://localhost:8080')
SERVER_ERROR = 'تعذر إكمال الطلب / Unable to complete request'


def allowed_origins():
    default = [PUBLIC_ORIGIN]
    if os.getenv('APP_ENV', 'development').lower() == 'development':
        default.extend(LOCAL_ORIGINS)
    value = os.getenv('CORS_ALLOWED_ORIGINS')
    origins = default if value is None else [item.strip() for item in value.split(',') if item.strip()]
    for origin in origins:
        parsed = urlsplit(origin)
        if (parsed.scheme not in ('http', 'https') or not parsed.hostname or
                parsed.username or parsed.password or parsed.path or parsed.query or parsed.fragment or
                '*' in origin or
                (parsed.scheme == 'http' and parsed.hostname not in ('localhost', '127.0.0.1', '::1'))):
            raise ValueError('CORS_ALLOWED_ORIGINS must contain exact HTTPS origins or local HTTP origins.')
    return list(dict.fromkeys(origins))


def configure_production(app):
    origins = [re.compile(r'\A' + re.escape(origin) + r'\Z') for origin in allowed_origins()]
    CORS(app, origins=origins, allow_headers=['Content-Type', 'Authorization'],
         supports_credentials=False, vary_header=True, always_send=False)

    @app.errorhandler(500)
    def internal_error(_error):
        return jsonify(success=False, error=SERVER_ERROR), 500


def register_readiness(app, connect):
    @app.get('/ready')
    def ready():
        connection = cursor = None
        available = False
        try:
            connection = connect()
            cursor = connection.cursor()
            cursor.execute('SELECT 1')
            available = cursor.fetchone() == (1,)
        except Exception:
            available = False
        finally:
            for resource in (cursor, connection):
                if resource is not None:
                    try:
                        resource.close()
                    except Exception:
                        available = False
        response = jsonify(success=available, database_ready=available)
        response.headers['Cache-Control'] = 'no-store'
        return response, 200 if available else 503
