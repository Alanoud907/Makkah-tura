import sys, unittest, io, collections
sys.path[:0] = ['.', 'tests']
pattern = sys.argv[1] if len(sys.argv) > 1 else 'test*.py'
out = {}
class R(unittest.TextTestResult):
    def _s(self, t, v): out[t.id()] = v
    def addSuccess(self, t): super().addSuccess(t); self._s(t, 'ok')
    def addFailure(self, t, e): super().addFailure(t, e); self._s(t, 'FAIL')
    def addError(self, t, e): super().addError(t, e); self._s(t, 'ERROR')
    def addSkip(self, t, why): super().addSkip(t, why); self._s(t, 'skip: ' + why)
stream = io.StringIO()
res = unittest.TextTestRunner(stream=stream, resultclass=R, verbosity=0).run(unittest.defaultTestLoader.discover('tests', pattern=pattern, top_level_dir='tests'))
ok = sum(v == 'ok' for v in out.values())
print(f'SUITE ran={res.testsRun} ok={res.testsRun - len(res.failures) - len(res.errors) - len(res.skipped)} failures={len(res.failures)} errors={len(res.errors)} skipped={len(res.skipped)}')
groups = {'upload_hardening': 'upload_hardening', 'recognition_v3': 'recognition_v3', 'safety_v3': 'recognition_v3_safety', 'identity_v2': 'recognition_identity', 'images_details': 'images|place_details', 'recognition': 'recognition|a4_a5|gemini', 'auth_security': 'auth|security|privacy|rate_limit|me_endpoint|production', 'real_mariadb': 'realdb|mariadb', 'reviews': 'review', 'suggestions': 'suggest', 'favorites': 'favorite'}
import re
for name, p in groups.items():
    ks = [k for k in out if re.search(p, k, re.I)]; print(f'GROUP {name}: {len(ks)} {dict(collections.Counter(out[k].split(":")[0] for k in ks))}')
for k, v in sorted(out.items()):
    if v != 'ok': print('NOT-OK', k.split('.', 1)[-1], '|', v[:120])
for test, text in res.failures + res.errors:
    print('---', test.id()); print('\n'.join(text.strip().splitlines()[-12:]))
sys.exit(0 if res.wasSuccessful() else 1)
