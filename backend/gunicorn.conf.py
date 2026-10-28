"""Start from backend/: gunicorn --config gunicorn.conf.py app:app."""
import os

bind = '0.0.0.0:' + str(int(os.getenv('PORT', '5000')))
# Keep recognition's existing in-process coalescing/cache semantics.
workers = 1
worker_class = 'gthread'
threads = 4
timeout = 120
graceful_timeout = 30
accesslog = '-'
errorlog = '-'
# Deliberately omit query strings and headers from the access log.
access_log_format = '%(h)s %(m)s %(U)s %(s)s %(L)s'
preload_app = False
