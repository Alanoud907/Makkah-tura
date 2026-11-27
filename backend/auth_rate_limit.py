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
import unicodedata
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


# users.email is varchar(150): a longer address can never be a real account. NFKD can expand one character
# into 18 (U+FDFA), so the input is bounded BEFORE normalising (an 11.7 MB body used to cost 13 s and >1 GB).
MAX_EMAIL_INPUT = 1024
OVERSIZE_EMAIL_KEY = '\x00oversize-email'
# utf8mb4_unicode_ci يساوي هذه المحارف رقمًا ASCII رغم أن قيمتها العددية في يونيكود كسرية:
# أنصاف الأرقام التبتية U+0F2A..U+0F32 (=1..9) وU+0F33 (=0)، وبسوط العملة البنغالية U+09F4..U+09F7 (=1..4).
# محارف مُهمَلة في utf8mb4_unicode_ci ولا تدخل في فئات الحذف: التطويل (ينتج أيضًا من تفكيك أشكال عربية مركبة)
# وجزء الذيل العربي وبداية ربع الحزب.
_IGNORABLE = frozenset('\u0640\ufe73\u06de')  # TATWEEL, ARABIC TAIL FRAGMENT, ARABIC START OF RUB EL HIZB
# محارف مفردة تساويها utf8mb4_unicode_ci بتسلسل من حرفين ASCII (مولَّدة بمسح القاعدة لا من الذاكرة؛ BMP):
# œ=oe وʦ=ts وʣ=dz والأرقام المحاطة 10..20. التسلسل => محارفه.
_EXPANSION_GROUPS = {
    '10': '\u24fe\u277f\u2789\u2793',
    '11': '\u24eb',
    '12': '\u24ec',
    '13': '\u24ed',
    '14': '\u24ee',
    '15': '\u24ef',
    '16': '\u24f0',
    '17': '\u24f1',
    '18': '\u24f2',
    '19': '\u24f3',
    '20': '\u24f4',
    'dz': '\u02a3',
    'ls': '\u02aa',
    'lz': '\u02ab',
    'oe': '\u0152\u0153',
    'ts': '\u01be\u02a6',
    'zw': '\u018d',
}
_EXPANSIONS = {ch: seq for seq, chars in _EXPANSION_GROUPS.items() for ch in chars}
_HALF_DIGITS = {**{0x0F2A + i: i + 1 for i in range(9)}, 0x0F33: 0, **{0x09F4 + i: i + 1 for i in range(4)}}


def canonical_email(value):
    """Collation-like form for the limiter key. The DB compares emails with utf8mb4_unicode_ci, so
    'ali@x.com', 'alí@x.com', 'al<ZWSP>i@x.com', 'ALI@X.COM' and 'ali١@x.com' (Arabic-Indic digit) must share one
    counter: NFKD, drop combining/spacing/enclosing marks (Mn/Mc/Me), format characters such as zero-width (Cf)
    and control characters (Cc, incl. U+007F and U+0080-U+009F), map any decimal digit to ASCII, casefold, trim.
    Anything longer than MAX_EMAIL_INPUT shares one fixed bucket (padding with ignorable characters cannot
    escape the limiter, and normalisation work is bounded)."""
    value = value.strip()
    if len(value) > MAX_EMAIL_INPUT:
        return OVERSIZE_EMAIL_KEY
    kept = []
    for ch in unicodedata.normalize('NFKD', value):
        if ord(ch) > 0xFFFF:  # utf8mb4_unicode_ci يساوي كل محرف تكميلي (إيموجي…) بغيره: سلة واحدة
            kept.append('\ufffd')
            continue
        expansion = _EXPANSIONS.get(ch)
        if expansion is not None:
            kept.append(expansion)
            continue
        category = unicodedata.category(ch)
        if category in ('Mn', 'Mc', 'Me', 'Cf', 'Cc'):
            # U+0363..U+036F (combining small latin letters) equal the plain letter in utf8mb4_unicode_ci.
            name = unicodedata.name(ch, '')
            if name.startswith('COMBINING LATIN SMALL LETTER ') and len(name.rsplit(' ', 1)[-1]) == 1:
                kept.append(name[-1].lower())
            continue
        if ch in _IGNORABLE:
            continue
        digit = unicodedata.decimal(ch, None)
        if digit is None:
            digit = unicodedata.digit(ch, None)
        if digit is None:  # أرقام بلا خاصية digit (مثل 〇 و〡) تساوي رقمها في القاعدة
            number = unicodedata.numeric(ch, None)
            if number is not None and number == int(number) and 0 <= number <= 9:
                digit = int(number)
        if digit is None:
            digit = _HALF_DIGITS.get(ord(ch))
        kept.append(str(digit) if digit is not None else ch)
    return ''.join(kept).casefold().strip()


def normalize_email(payload):
    email = payload.get('email') if isinstance(payload, dict) else None
    if not isinstance(email, str):
        return None
    email = canonical_email(email)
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

    def same_user_signed_in(typed):
        """True only for a valid Bearer token whose account owns exactly the typed address (read-only lookup).
        The comparison is literal (strip + lower), NOT the collation-like limiter key: a look-alike account such as
        'ₐlice' shares the normalised key with 'alice' and must not inherit the owner's signed-in allowance."""
        if read_user is None or not request.headers.get('Authorization') or not isinstance(typed, str):
            return False
        try:
            user, error = read_user()
        except Exception:
            return False
        return (error is None and user is not None
                and str(user.get('email') or '').strip().lower() == typed.strip().lower())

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
                # surrogatepass: المحدِّد نفسه لا يرمي UnicodeEncodeError عند surrogate منفرد (\ud800).
                # (الطلب قد يبقى 500 عامًا لاحقًا من طبقة القاعدة؛ حالة قديمة منخفضة موثقة في وثيقة التسليم.)
                digest = hashlib.sha256(email.encode('utf-8', 'surrogatepass')).hexdigest()[:32]
                if endpoint == 'login':
                    # Only failures count (recorded in after_request); here we just peek.
                    retry, scope = per_email[endpoint].check(digest), 'email'
                    g.auth_rl_login_key = digest
                    typed = request.get_json(silent=True)
                    typed = typed.get('email') if isinstance(typed, dict) else None
                    if retry and same_user_signed_in(typed):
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
