"""Brute-force protection for the credential endpoints (single gunicorn worker, in memory, bounded).

Keyed by the account behind the email in the JSON body, plus a small per-endpoint global ceiling as a backstop.
The remote address is never used by default: the app runs behind a proxy and forwarded headers are not trusted.

Account key (release 4): the database decides which spellings are the same address. resolve_identity() asks MariaDB
for the users.id of the typed address (WHERE email = ... uses the column collation, utf8mb4_unicode_ci) and, for an
unknown address, for HEX(WEIGHT_STRING(... COLLATE utf8mb4_unicode_ci)); known accounts are keyed by id, unknown
addresses by the SHA-256 of those weights. This closes the gap of the Python approximation canonical_email (about 241
non-Latin collation classes, e.g. 4 Arabic letter groups, were not unified). In production a failed lookup answers the
same generic 500 SERVER_ERROR that a database outage gives every other endpoint (fail closed: it must never turn a
known account into a fresh bucket). Only when app.testing is True the failure falls back to canonical_email, so the
DB-less/mocked tests keep their meaning; tests of the real path set AUTH_RATE_IDENTITY_TEST_FALLBACK=False. When no
resolver is configured (standalone use) canonical_email is the key. There is deliberately no setting that turns the
lookup off: the Python key alone lets short look-alike spellings open new allowances. Addresses longer than
MAX_EMAIL_INPUT or holding lone surrogates are refused with 400 before any lookup or handler.

Optional per-client limiter (S-12, default OFF). With AUTH_RATE_CLIENT_HEADER unset behaviour is exactly the one above.
Set it to the NAME of the request header in which the TRUSTED proxy puts the client address, e.g. "CF-Connecting-IP"
(a single address) or "X-Forwarded-For" (comma list; each proxy appends the address it saw, so the entry added by the
last trusted proxy is the RIGHTMOST one: AUTH_RATE_CLIENT_TRUSTED_HOPS=1 takes the last entry, 2 the second to last).
Never configure a header the proxy does not overwrite/append itself: a client could then pick its own bucket.
When the header is configured AND holds a valid address: that client gets its own bucket per endpoint
(AUTH_RATE_CLIENT_LIMIT / _WINDOW, default 60 / 60 s) and the shared '*' backstop is replaced by a much higher
ceiling (AUTH_RATE_CLIENT_CEILING, default 2000 per AUTH_RATE_GLOBAL_WINDOW), so one client can only exhaust its own
bucket. Requests without a valid header keep the original strict backstop (AUTH_RATE_GLOBAL_LIMIT). The value is
bounded (512 bytes, ASCII, must parse as an IP address), IPv6 is bucketed by /64, and only a SHA-256 digest is kept in
a capacity-bounded table; when that table is full new clients are not denied (they only meet the shared ceiling).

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
import ipaddress
import math
import os
import re
import time
import unicodedata
from threading import Lock

from flask import g, jsonify, request

from production import SERVER_ERROR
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


class ClientLimiter(AccountLimiter):
    """Per-client bucket. A full table never denies a NEW client (that would turn a wrongly trusted header into a
    lockout tool): the request only has to pass the shared ceiling then."""

    def admit(self, key):
        with self.lock:
            now = self.clock()
            while self.entries and self.entries[next(iter(self.entries))][-1] <= now - self.window:
                self.entries.popitem(last=False)
            if key not in self.entries and len(self.entries) >= self.capacity:
                return 0
        return super().admit(key)


MAX_CLIENT_HEADER_VALUE = 512
_HEADER_NAME = re.compile(r'^[A-Za-z0-9-]{1,64}$')


def client_bucket(values, hops=1):
    """Digest of the client address carried by the trusted proxy header, or None when absent/invalid.

    `values` are the raw header values (a repeated header counts as one comma list). The entry `hops` from the right
    is used (1 = added by the last trusted proxy). It must be an ASCII IPv4/IPv6 literal (optionally [v6]:port or
    v4:port); IPv4-mapped IPv6 collapses to IPv4 and IPv6 is bucketed by its /64 prefix. Only a hash is returned."""
    raw = ','.join(values)
    if not raw or len(raw) > MAX_CLIENT_HEADER_VALUE or not raw.isascii() or not raw.isprintable():
        return None
    parts = [part.strip() for part in raw.split(',')]
    if not 1 <= hops <= len(parts):
        return None
    host = parts[-hops]
    port = ''
    if host.startswith('['):
        host, _, rest = host[1:].partition(']')
        port = rest[1:] if rest.startswith(':') else rest
        if rest and not rest.startswith(':'):
            return None
    elif host.count(':') == 1:
        host, _, port = host.partition(':')
    if (port and not (port.isdigit() and len(port) <= 5)) or '%' in host:  # no junk ports, no IPv6 zone ids
        return None
    try:
        address = ipaddress.ip_address(host)
    except ValueError:
        return None
    if address.version == 6 and address.ipv4_mapped is not None:
        address = address.ipv4_mapped
    if address.version == 6:
        canonical = '6|%x' % (int(address) >> 64)
    else:
        canonical = '4|%s' % address
    return 'c:' + hashlib.sha256(canonical.encode('ascii')).hexdigest()[:32]


ACCOUNT_COLLATION = 'utf8mb4_unicode_ci'
_IDENTITY_SQL = (
    'SELECT (SELECT id FROM users WHERE email = %s LIMIT 1) AS id, '
    'HEX(WEIGHT_STRING(CONVERT(%s USING utf8mb4) COLLATE utf8mb4_unicode_ci)) AS weight, '
    "(SELECT COLLATION_NAME FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() "
    "AND TABLE_NAME = 'users' AND COLUMN_NAME = 'email' LIMIT 1) AS collation_name")


def resolve_identity(connect, email):
    """(users.id or None, HEX collation weights) of `email`, decided by MariaDB itself in ONE round trip.

    `email` must be what the handlers look up (strip().lower()). The users.email collation is checked in the same
    statement and anything but utf8mb4_unicode_ci raises (fail closed on schema drift; SQL identifiers cannot be
    bound, so the contract is an allowlist). No alias cache: a deleted/renamed account is seen on the next request.
    Neither the id nor the weights are ever exposed in a response."""
    connection = cursor = None
    try:
        connection = connect()
        cursor = connection.cursor(dictionary=True)
        cursor.execute(_IDENTITY_SQL, (email, email.rstrip()))
        row = cursor.fetchone()
        if not row or row['collation_name'] != ACCOUNT_COLLATION:
            raise RuntimeError('Unsupported account collation')
        weight = row['weight']
        if not isinstance(weight, (str, bytes)):
            raise ValueError('Missing collation weights')
        return (int(row['id']) if row['id'] is not None else None), weight
    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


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


def configure_auth_rate_limit(app, audit=None, clock=time.monotonic, read_user=None, connect=None,
                              resolve_account=None):
    if resolve_account is None and connect is not None:
        def resolve_account(email):
            return resolve_identity(connect, email)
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
    # Opt-in per-client limiter (S-12). Off unless the header NAME is configured and valid.
    client_header = os.getenv('AUTH_RATE_CLIENT_HEADER', '').strip()
    if client_header and not _HEADER_NAME.match(client_header):
        client_header = ''
    client_hops = min(_env_int('AUTH_RATE_CLIENT_TRUSTED_HOPS', 1), 10)
    per_client, ceiling = {}, {}
    if client_header:
        for endpoint in PROTECTED:
            per_client[endpoint] = ClientLimiter(
                _env_int('AUTH_RATE_CLIENT_LIMIT', 60), _env_int('AUTH_RATE_CLIENT_WINDOW', 60),
                capacity=10000, clock=clock)
            ceiling[endpoint] = AccountLimiter(
                _env_int('AUTH_RATE_CLIENT_CEILING', 2000), _env_int('AUTH_RATE_GLOBAL_WINDOW', GLOBAL_WINDOW),
                capacity=1, clock=clock)
    app.extensions['auth_rate_limiters'] = {'email': per_email, 'global': backstop, 'signed_in': {'login': signed_in}}
    if client_header:
        app.extensions['auth_rate_limiters'].update(client=per_client, client_ceiling=ceiling)
    denied, denied_lock = {}, Lock()

    def note_denied(endpoint, scope, retry, status=429, code='auth_rate_limited'):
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
            audit(result='access_denied', error_code=code, status=status, endpoint=endpoint,
                  scope=scope, retry_after=retry, suppressed=skipped or None)
        except Exception:
            pass

    def same_user_signed_in(typed, account_id=None, resolved=False):
        """True only for a valid Bearer token whose account owns the typed address (read-only lookup).
        With a DB-resolved identity the accounts are compared by id (the DB decides which spellings are one account;
        another account never inherits the allowance). Without it (standalone/mocked tests) the comparison is the
        literal strip + lower, NOT the Python collation-like key: a look-alike such as 'ₐlice' must not inherit it."""
        if read_user is None or not request.headers.get('Authorization') or not isinstance(typed, str):
            return False
        try:
            user, error = read_user()
        except Exception:
            return False
        if error is not None or user is None:
            return False
        if resolved:
            return account_id is not None and int(user['id']) == account_id
        return str(user.get('email') or '').strip().lower() == typed.strip().lower()

    @app.before_request
    def auth_rate_limit():
        endpoint = request.endpoint
        if endpoint not in PROTECTED or request.method != 'POST':
            return None
        if app.testing and app.config.get('AUTH_RATE_LIMIT_TEST_SKIP', True):
            return None
        client_key = None
        if client_header:
            client_key = client_bucket(request.headers.getlist(client_header), client_hops)
        if client_key is not None:
            retry, scope = per_client[endpoint].admit(client_key), 'client'
            if not retry:
                retry, scope = ceiling[endpoint].admit('*'), 'global'
        else:
            retry, scope = backstop[endpoint].admit('*'), 'global'
        if not retry:
            payload = request.get_json(silent=True)
            # Refuse, before any work, an address that cannot be a real one (users.email is varchar(150)). Measured on
            # the raw text: padding would otherwise skip the account lookup while the handler still finds the account.
            typed = payload.get('email') if isinstance(payload, dict) else None
            if isinstance(typed, str) and (len(typed) > MAX_EMAIL_INPUT
                                           or any(0xD800 <= ord(ch) <= 0xDFFF for ch in typed)):
                return jsonify(success=False, error='البريد الإلكتروني غير صالح / Invalid email address'), 400
            email = normalize_email(payload)
            if email is not None:
                # surrogatepass: المحدِّد نفسه لا يرمي UnicodeEncodeError عند surrogate منفرد (\ud800).
                # (الطلب قد يبقى 500 عامًا لاحقًا من طبقة القاعدة؛ حالة قديمة منخفضة موثقة في وثيقة التسليم.)
                digest = hashlib.sha256(email.encode('utf-8', 'surrogatepass')).hexdigest()[:32]
                typed = payload.get('email')
                account_id, resolved = None, False
                # Oversize addresses already share one fixed bucket and lone surrogates cannot exist in the DB:
                # neither needs (or may trigger) a lookup.
                if (resolve_account is not None and len(typed) <= MAX_EMAIL_INPUT
                        and not any(0xD800 <= ord(ch) <= 0xDFFF for ch in typed)):
                    try:
                        account_id, weight = resolve_account(typed.strip().lower())
                        if account_id is not None:
                            account_id = int(account_id)
                        if not isinstance(weight, (str, bytes)):
                            raise ValueError('Missing collation weights')
                        weight = weight if isinstance(weight, bytes) else weight.encode('utf-8')
                        digest = ('account:%d' % account_id if account_id is not None else
                                  'missing:' + hashlib.sha256(weight).hexdigest()[:32])
                        resolved = True
                    except Exception:
                        if not (app.testing and app.config.get('AUTH_RATE_IDENTITY_TEST_FALLBACK', True)):
                            # Fail closed: a failed lookup must not turn a known account into a fresh bucket.
                            note_denied(endpoint, 'identity', None, 500, 'auth_identity_unavailable')
                            return jsonify(success=False, error=SERVER_ERROR), 500
                        # app.testing only: keep the Python key so DB-less/mocked tests keep their meaning.
                if endpoint == 'login':
                    # Only failures count (recorded in after_request); here we just peek.
                    retry, scope = per_email[endpoint].check(digest), 'email'
                    g.auth_rl_login_key = digest
                    if retry and same_user_signed_in(typed, account_id, resolved):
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
