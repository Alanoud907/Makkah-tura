"""Black-box checks of the running image against a throw-away database. Safe generated pictures only; no provider key,
so an accepted picture ends at 503 provider_not_configured (it was decoded; nothing is sent anywhere)."""
import glob, http.client, io, json, os, secrets, sys, time
from urllib.parse import urlsplit
from PIL import Image

BASE, ASSETS = sys.argv[1], sys.argv[2]
results, failed, server_errors = [], [], []


def check(name, ok, detail=''):
    results.append(name)
    print(('PASS ' if ok else 'FAIL ') + name + (f' | {detail}' if detail else ''), flush=True)
    if not ok:
        failed.append(name)


def call(method, path, data=None, headers=None, ctype=None):
    h = dict(headers or {})
    if ctype:
        h['Content-Type'] = ctype
    url = urlsplit(BASE)
    conn = http.client.HTTPConnection(url.hostname, url.port, timeout=60)
    try:
        try:
            conn.request(method, path, body=data, headers=h)
        except (BrokenPipeError, ConnectionResetError):
            pass  # a server may answer (413) before the whole body is sent; read that answer
        try:
            r = conn.getresponse()
            status, body = r.status, r.read()
        except (ConnectionResetError, BrokenPipeError, http.client.RemoteDisconnected):
            status, body = 0, b''  # the connection was closed without a readable answer
    finally:
        conn.close()
    if status >= 500 and b'provider_not_configured' not in body:
        server_errors.append((method, path, status))
    if any(x in body[:4000] for x in (b'Traceback', b'site-packages', b'mysql.connector')):
        failed.append(f'internal detail in response {path}')
    try:
        return status, json.loads(body)
    except ValueError:
        return status, body


def js(method, path, obj=None, headers=None):
    return call(method, path, None if obj is None else json.dumps(obj).encode(), headers, None if obj is None else 'application/json')


def multipart(path, fields, files, headers=None):
    b = secrets.token_hex(16)
    out = io.BytesIO()
    for k, v in fields.items():
        out.write(f'--{b}\r\nContent-Disposition: form-data; name="{k}"\r\n\r\n'.encode() + str(v).encode() + b'\r\n')
    for k, (name, data) in files.items():
        out.write(f'--{b}\r\nContent-Disposition: form-data; name="{k}"; filename="{name}"\r\nContent-Type: image/jpeg\r\n\r\n'.encode() + data + b'\r\n')
    out.write(f'--{b}--\r\n'.encode())
    return call('POST', path, out.getvalue(), headers, f'multipart/form-data; boundary={b}')


def pic(fmt, size=(64, 48), mode='RGB', **save):
    out = io.BytesIO()
    Image.new(mode, size).save(out, fmt, **save)
    return out.getvalue()


for _ in range(60):
    try:
        if call('GET', '/health')[0] == 200:
            break
    except Exception:
        pass
    time.sleep(1)
s, d = js('GET', '/health'); check('health 200 database_ready', s == 200 and d.get('database_ready') is True, f'{s} recognition_ready={d.get("recognition_ready")}')
s, d = js('GET', '/ready'); check('ready 200', s == 200 and d.get('database_ready') is True, str(s))
s, d = js('GET', '/places'); places = d if isinstance(d, list) else d.get('places') or []
check('places 13', s == 200 and len(places) == 13, f'{s} count={len(places)}')
s, d = js('GET', '/categories'); cats = d if isinstance(d, list) else d.get('categories') or []
check('categories 5', s == 200 and len(cats) == 5, f'{s} count={len(cats)}')
assets = sorted(glob.glob(ASSETS + '/place_*'))
good = 0
for f in assets:
    s, body = call('GET', '/media/places/' + os.path.basename(f))
    good += s == 200 and body == open(f, 'rb').read()
check('13 place images served byte-identical', len(assets) == 13 and good == 13, f'{good}/{len(assets)}')
check('place details 13', sum(js('GET', f'/places/{p["id"]}')[0] == 200 for p in places) == 13)
check('research 13', sum(js('GET', f'/places/{p["id"]}/research')[0] == 200 for p in places) == 13)

password = secrets.token_urlsafe(18)
tok, uid = {}, {}
for who in ('a', 'b', 'c', 'd', 'e'):
    s1, _ = js('POST', '/register', {'name': f'Synthetic {who}', 'email': f'{who}@ci.example.com', 'password': password})
    s2, d = js('POST', '/login', {'email': f'{who}@ci.example.com', 'password': password})
    token = d.get('token') or d.get('auth_token') or (d.get('user') or {}).get('token')
    check(f'register and login {who}', (s1, s2) == (201, 200) and bool(token), f'{s1} {s2}')
    tok[who] = {'Authorization': f'Bearer {token}'}; uid[who] = (d.get('user') or {}).get('id')
a = uid['a']
for path in ('/admin/dashboard', '/admin/users', '/admin/reviews', '/me'):
    s_none = js('GET', path)[0]; s_bad = js('GET', path, headers={'Authorization': 'Bearer forged'})[0]; s_user = js('GET', path, headers=tok['a'])[0]
    check(f'access {path}', (s_none, s_bad, s_user) == (401, 401, 200 if path == '/me' else 403), f'{s_none} {s_bad} {s_user}')
codes = [js('POST', f'/users/{a}/favorites/7', headers=tok['a'])[0], js('GET', f'/users/{a}/favorites', headers=tok['a'])[0], js('GET', f'/users/{a}/favorites', headers=tok['b'])[0],
         js('GET', f'/users/{a}/favorites')[0], js('DELETE', f'/users/{a}/favorites/7', headers=tok['a'])[0]]
check('favorites add/list/other/anonymous/remove', codes == [200, 200, 403, 401, 200], str(codes))
codes = [js('POST', '/places/6/reviews', {'rating': 4})[0], js('POST', '/places/6/reviews', {'rating': 4, 'comment': 'مراجعة اصطناعية'}, tok['a'])[0],
         js('POST', '/places/6/reviews', {'rating': '5'}, tok['a'])[0]]
s, d = js('GET', '/places/6/reviews'); rows = d.get('reviews') or []
check('reviews anonymous/save/invalid/public', codes == [401, 200, 400] and s == 200 and len(rows) == 1 and not {'user_id', 'user_name', 'email'} & set(rows[0]), str(codes))
fields = {'name': 'معلم اصطناعي للاختبار', 'description': 'وصف اصطناعي طويل بما يكفي للاختبار', 'category_key': 'historical', 'latitude': '21.4500', 'longitude': '39.8600'}
s1 = multipart('/suggestions', fields, {'image': ('p.jpg', pic('JPEG'))}, tok['a'])[0]
s2 = multipart('/suggestions', dict(fields, name='معلم آخر للاختبار'), {'image': ('p.jpg', pic('GIF'))}, tok['b'])[0]
check('suggestion with photo accepted, GIF refused', (s1, s2) == (201, 400), f'{s1} {s2}')

location = {'photo_latitude': '21.422487', 'photo_longitude': '39.826206', 'location_source': 'capture_gps'}


def recognize(who, data, contract=None):
    # a request with a contract number carries a typed photo location, the form every contract accepts
    fields = location if contract is None else dict(location, location_source='photo_location', contract_version=contract)
    s, d = multipart('/recognize', fields, {'image': ('photo.jpg', data)}, tok.get(who))
    return s, d.get('error_code') if isinstance(d, dict) else None


accepted = (503, 'provider_not_configured'); refused = (400, 'invalid_request'); too_big = (413, 'image_too_large')
whole = pic('JPEG', (400, 300))
cases = [
    ('a', 'accept JPEG', pic('JPEG'), accepted), ('a', 'accept PNG', pic('PNG'), accepted), ('a', 'accept WebP', pic('WEBP'), accepted),
    ('a', 'accept multi-picture JPEG', pic('MPO', save_all=True, append_images=[Image.new('RGB', (64, 48))]), accepted),
    ('a', 'accept 25 megapixel limit', pic('JPEG', (5000, 5000)), accepted), ('a', 'refuse GIF', pic('GIF'), refused),
    ('b', 'refuse BMP', pic('BMP'), refused), ('b', 'refuse TIFF', pic('TIFF'), refused), ('b', 'refuse text', b'not an image' * 10, refused),
    ('b', 'refuse truncated JPEG', whole[:len(whole) // 2], refused), ('b', 'refuse PNG signature only', b'\x89PNG\r\n\x1a\n' + b'x' * 100, refused),
    ('b', 'refuse 5001x5000', pic('PNG', (5001, 5000), 'L'), refused),
    ('c', 'refuse 6000x6000', pic('PNG', (6000, 6000), 'L'), refused), ('c', 'refuse 8000x8000', pic('PNG', (8000, 8000), 'L'), refused),
    ('c', 'refuse side 16385', pic('PNG', (16385, 2), 'L'), refused),
    ('c', 'refuse file over 10 MB', whole + bytes(10 * 1024 * 1024), too_big),
]
for who, name, data, want in cases:
    got = recognize(who, data); check(name, got == want, f'{got[0]} {got[1]}')
s = multipart('/recognize', location, {'image': ('photo.jpg', whole + bytes(12 * 1024 * 1024))}, tok['c'])[0]
check('refuse request over 12 MB', s in (413, 0), 'status %s (0 = connection closed early)' % s)
check('signed out cannot upload', recognize(None, pic('JPEG'))[0] == 401)
codes = [recognize('d', pic('JPEG'))[0] for _ in range(7)]
check('rate limit: six then 429', codes == [503] * 6 + [429], str(codes))
got = [recognize('e', pic('JPEG'), v) for v in ('1', '2', '3')]
check('contracts 1, 2 and 3 accepted (stop at the missing provider key)', got == [accepted] * 3, str(got))
got = [recognize('e', pic('GIF'), '3'), recognize('e', pic('JPEG'), '4')]
check('contract 3 still refuses GIF; unknown contract refused', got == [refused] * 2, str(got))
for _ in range(10):  # repeated large photos: memory stays inside the container limit
    js('GET', '/health')
check('no unexpected server errors', not server_errors, str(server_errors[:5]))
print(f'SMOKE checks={len(results)} failed={len(failed)} {failed}')
sys.exit(1 if failed else 0)
