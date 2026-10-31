"""Brute-force protection for the credential endpoints (single gunicorn worker, in memory, bounded).

Keyed by the normalized email in the JSON body, plus a small per-endpoint global ceiling as a backstop.
The remote address is never used: the app runs behind a proxy and forwarded headers are not trusted.

Limits (env-tunable AUTH_RATE_<PREFIX>_LIMIT / _WINDOW; defaults):
  /login              10 FAILED (401) attempts / 600 s per email; success resets that email's counter
  /login signed-in    30 attempts / 600 s per email, only for a valid Bearer token of the SAME account
                      (AUTH_RATE_SIGNEDIN_LIMIT / _WINDOW), used only when the normal limit is hit
  /register            5 / 600 s     /forgot-password 3 / 900 s
  /verify-reset-code   5 / 900 s     /reset-password  5 / 900 s   (all requests count)
  backstop: 120 requests / 60 s per endpoint, any email (AUTH_RATE_GLOBAL_LIMIT / _WINDOW)

Residual risk (honest): someone who only knows a victim's email can still send 10 wrong passwords and
block that email's /login for up to 10 minutes (repeatable), even for the right password, because
answering the right password while blocked would re-open brute force. Already-signed-in sessions are
unaffected and can re-authenticate; the victim can also recover via the reset flow (separate counters,
but the same lockout idea applies to those). A Bearer token of a different user never bypasses the
limit. Counters are per process and reset on restart; concurrent in-flight requests can slightly
overshoot the limit. A true fix needs per-device secrets or CAPTCHA, which is out of scope here.
"""
import hashlib
import math
import os
import time
from threading import Lock

from flask import g, jsonify, request

from recognition_access import AccountLimiter

# endpoint -> (env prefix, per-email limit, per-email window seconds)
PROTECTED = {
    'login': ('LOGIN', 10, 600),
    'register': ('REGISTER', 5, 600),
    'forgot_password': ('FORGOT', 3, 900),
    'verify_reset_code': ('VERIFY_CODE', 5, 900),
    'reset_password': ('RESET', 5, 900),
}
GLOBAL_LIMIT, GLOBAL_WINDOW = 120, 60
DENIAL_LOG_INTERVAL = 10


class FailureLimiter(AccountLimiter):
    """AccountLimiter that can also be peeked (no recording) and reset."""

    def check(self, key):
        with self.lock:
            now = self.clock()
            times = self.entries.get(key)
            if not times:
                return 0
            while times and times[0] <= now - self.window:
                times.popleft()
            if not times:
                self.entries.pop(key, None)  # never leave an empty deque (admit() assumes non-empty)
                return 0
            if len(times) >= self.limit:
                return max(1, math.ceil(times[0] + self.window - now))
            return 0

    def reset(self, key):
        with self.lock:
            self.entries.pop(key, None)


def _env_int(name, default):
    try:
        value = int(os.getenv(name, '').strip())
    except ValueError:
        return default
    return value if value > 0 else default


def normalize_email(payload):
    email = payload.get('email') if isinstance(payload, dict) else None
    if not isinstance(email, str):
        return None
    email = email.strip().lower()
    return email[:320] or None


def configure_auth_rate_limit(app, audit=None, clock=time.monotonic, read_user=None):
    per_email, backstop = {}, {}
    for endpoint, (prefix, limit, window) in PROTECTED.items():
        per_email[endpoint] = FailureLimiter(
            _env_int(f'AUTH_RATE_{prefix}_LIMIT', limit), _env_int(f'AUTH_RATE_{prefix}_WINDOW', window),
            capacity=10000, clock=clock)
        backstop[endpoint] = AccountLimiter(
            _env_int('AUTH_RATE_GLOBAL_LIMIT', GLOBAL_LIMIT), _env_int('AUTH_RATE_GLOBAL_WINDOW', GLOBAL_WINDOW),
            capacity=1, clock=clock)
    signed_in = FailureLimiter(_env_int('AUTH_RATE_SIGNEDIN_LIMIT', 30), _env_int('AUTH_RATE_SIGNEDIN_WINDOW', 600),
                               capacity=10000, clock=clock)
    app.extensions['auth_rate_limiters'] = {'email': per_email, 'global': backstop, 'signed_in': {'login': signed_in}}
    denied, denied_lock = {}, Lock()

    def note_denied(endpoint, scope, retry):
        """Bounded audit: one line per endpoint/scope every few seconds; no email, token or address."""
        if audit is None:
            return
        key = (endpoint, scope)
        with denied_lock:
            now = clock()
            last, skipped = denied.get(key, (None, 0))
            if last is not None and now - last < DENIAL_LOG_INTERVAL:
                denied[key] = (last, skipped + 1)
                return
            denied[key] = (now, 0)
        try:
            audit(result='access_denied', error_code='auth_rate_limited', status=429, endpoint=endpoint,
                  scope=scope, retry_after=retry, suppressed=skipped or None)
        except Exception:
            pass

    def same_user_signed_in(email):
        """True only for a valid Bearer token whose account owns this email (read-only lookup)."""
        if read_user is None or not request.headers.get('Authorization'):
            return False
        try:
            user, error = read_user()
        except Exception:
            return False
        return error is None and user is not None and str(user.get('email') or '').strip().lower() == email

    @app.before_request
    def auth_rate_limit():
        endpoint = request.endpoint
        if endpoint not in PROTECTED or request.method != 'POST':
            return None
        if app.testing and app.config.get('AUTH_RATE_LIMIT_TEST_SKIP', True):
            return None
        retry, scope = backstop[endpoint].admit('*'), 'global'
        if not retry:
            email = normalize_email(request.get_json(silent=True))
            if email is not None:
                digest = hashlib.sha256(email.encode('utf-8')).hexdigest()[:32]
                if endpoint == 'login':
                    # Only failures count (recorded in after_request); here we just peek.
                    retry, scope = per_email[endpoint].check(digest), 'email'
                    g.auth_rl_login_key = digest
                    if retry and same_user_signed_in(email):
                        retry = signed_in.admit(digest)
                        g.auth_rl_login_key = None  # bypassed attempts are not counted as failures
                else:
                    retry, scope = per_email[endpoint].admit(digest), 'email'
        if not retry:
            return None
        g.auth_rl_login_key = None
        note_denied(endpoint, scope, retry)
        response = jsonify(success=False, error='محاولات كثيرة، حاولي لاحقًا / Too many attempts, try again later',
                           error_code='auth_rate_limited')
        response.status_code = 429
        response.headers['Retry-After'] = str(retry)
        return response

    @app.after_request
    def auth_rate_limit_record(response):
        key = g.pop('auth_rl_login_key', None)
        if key is not None and request.endpoint == 'login':
            if response.status_code == 200:
                per_email['login'].reset(key)
            elif response.status_code == 401:
                per_email['login'].admit(key)
        return response
