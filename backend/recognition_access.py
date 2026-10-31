"""Account-based, bounded, thread-safe rate limit for the single-worker deployment."""
import math
import time
from collections import OrderedDict, deque
from threading import Lock
from flask import jsonify, request


class AccountLimiter:
    def __init__(self, limit=6, window=60, capacity=10000, clock=time.monotonic):
        self.limit, self.window, self.capacity, self.clock = limit, window, capacity, clock
        self.entries = OrderedDict()
        self.lock = Lock()

    def admit(self, user_id):
        with self.lock:
            now = self.clock()
            # Entries are ordered by last admitted request. Never evict active quotas.
            while self.entries and self.entries[next(iter(self.entries))][-1] <= now - self.window:
                self.entries.popitem(last=False)
            times = self.entries.get(user_id)
            if times is None:
                if len(self.entries) >= self.capacity:
                    return self.window
                times = self.entries[user_id] = deque()
            while times and times[0] <= now - self.window:
                times.popleft()
            if len(times) >= self.limit:
                return max(1, math.ceil(times[0] + self.window - now))
            times.append(now)
            self.entries.move_to_end(user_id)
            return 0


DENIAL_LOG_INTERVAL = 10  # seconds between audit lines for the same denial reason


def configure_recognition_access(app, read_user, audit=None, clock=time.monotonic):
    limiter = AccountLimiter()
    app.extensions['recognition_limiter'] = limiter
    denied = {}  # reason -> (last logged at, skipped since); at most one entry per reason code
    denied_lock = Lock()

    def note_denied(code, status, **extra):
        """One bounded audit line per reason every few seconds; never user, token, address or request data."""
        if audit is None:
            return
        with denied_lock:
            now = clock()
            last, skipped = denied.get(code, (None, 0))
            if last is not None and now - last < DENIAL_LOG_INTERVAL:
                denied[code] = (last, skipped + 1)
                return
            denied[code] = (now, 0)
        try:
            audit(result='access_denied', error_code=code, status=status, suppressed=skipped or None, **extra)
        except Exception:
            pass  # diagnostics must never change the response

    @app.before_request
    def recognition_access():
        if request.endpoint != 'recognize' or request.method != 'POST':
            return None
        # Explicit isolation for historical provider/identity tests only.
        if app.testing and app.config.get('RECOGNITION_TEST_SKIP_ACCESS', False):
            return None
        try:
            user, error = read_user()
        except Exception:
            note_denied('auth_unavailable', 503)
            return jsonify(success=False, error='تعذر التحقق من الجلسة / Authentication unavailable',
                           error_code='auth_unavailable'), 503
        if error is not None:
            note_denied('unauthorized', 401)
            return jsonify(success=False, error='تسجيل الدخول مطلوب / Sign in again',
                           error_code='unauthorized'), 401
        retry = limiter.admit(int(user['id']))
        if retry:
            note_denied('recognition_rate_limited', 429, retry_after=retry)
            response = jsonify(success=False, error='انتظري قليلًا ثم أعيدي المحاولة / Try again later',
                               error_code='recognition_rate_limited')
            response.status_code = 429
            response.headers['Retry-After'] = str(retry)
            return response
        return None
