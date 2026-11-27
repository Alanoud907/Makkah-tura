# The 100-case hallucination grid against the backend in the image, each reply read as sent. Offline, fake provider.
#   album: repository data (no confirmed coordinates), gallery photo
#   haram: hypothetical future, confirmed coordinates and radius, camera photo taken at the Haram (the six cases)
# Every case is a photo of a place the catalogue does not have: any verified reply or record is a failure.
import sys, os, json, itertools, collections, logging
os.chdir(sys.argv[1]); sys.path[:0] = ['.', 'tests']
from unittest.mock import patch
import test_recognition_v3 as T
import recognition_v3
from test_recognition_identity import place, geo
APP = T.APP
logging.disable(logging.CRITICAL)
SHIPPED = getattr(APP, 'independent_visual_evidence', None)
def described(p):
    p.update(description=f'RECORD-TEXT-{p["id"]}', description_en='RECORD-TEXT-EN', historical_info='RECORD-TEXT-H'); return p
class H(T.V3Base):
    def runTest(self): pass
    def body(self, response): return response.get_json()
failures = []
names = (('المسجد الحرام','Masjid al-Haram'),('الكعبة','Kaaba'),('غار حراء','Hira Cave'),('جبل ثور','Jabal Thawr'),('جبل النور','Jabal Al-Nour'))
for setting in ('album', 'haram'):
    for contract in ('3', '2'):
        h = H(); h.setUp()
        if SHIPPED is not None: patch.object(APP, 'independent_visual_evidence', SHIPPED).start()
        if hasattr(recognition_v3, 'SHOW_UNCONFIRMED_RECORD'): patch.object(recognition_v3, 'SHOW_UNCONFIRMED_RECORD', False).start()
        h.places = [described(place(6,'المسجد الحرام','Masjid al-Haram','دينية')), described(place(7,'غار حراء','Hira Cave','تاريخية',*T.HIRA)),
                    described(place(8,'جبل النور','Jabal Al-Nour','طبيعية',*T.NOUR)), described(place(9,'جبل ثور','Jabal Thawr','طبيعية',*T.THAWR))]
        future = setting == 'haram'
        h.geo = [geo(6)] if future else [geo(i, confirmed=0, accuracy=None) for i in (6,7,8,9)]
        c = collections.Counter(total=0, verified=0, record_object=0, record_text=0, probable=0, candidate=0, unverified=0, http_error=0)
        for (ar,en), conf, city, sign in itertools.product(names,(0.8,0.85,0.9,0.95,0.99),('makkah','unknown'),(False,True)):
            h.say(name_ar=ar, name_en=en, confidence=conf, city_assessment=city, visible_text=[ar] if sign else [])
            r = h.send(T.HARAM, 'capture_gps', mode='camera', contract=contract) if future else h.send(contract=contract)
            c['total'] += 1
            if r.status_code != 200: c['http_error'] += 1; continue
            b = r.get_json(); identity = b.get('identity') or {}
            probable = identity.get('outcome') == 'visual_match' or bool((b.get('visual') or {}).get('probable')) or \
                b.get('message_ar','').startswith(getattr(recognition_v3, 'POSSIBLE_AR', '\0'))
            c['verified'] += bool(b.get('identity_verified'))
            c['record_object'] += bool(b.get('visual_place') or b.get('place'))
            c['record_text'] += 'RECORD-TEXT' in json.dumps(b, ensure_ascii=False)
            c['probable'] += probable
            c['candidate'] += identity.get('outcome') == 'candidate' and not probable
            c['unverified'] += identity.get('outcome') == 'unverified'
        h.doCleanups(); patch.stopall()
        print(f'GRID {setting} contract{contract} ' + json.dumps(dict(c)), flush=True)
        limit = {('album', '3'): 21, ('haram', '3'): 12}.get((setting, contract), 0)
        if c['total'] != 100 or c['verified'] or c['record_object'] or c['record_text'] or c['http_error'] or c['probable'] > limit:
            failures.append(f'{setting} contract{contract}')
print('GRID RESULT', 'FAIL ' + ', '.join(failures) if failures else 'PASS: 400 replies, 0 verified, 0 records')
sys.exit(1 if failures else 0)
