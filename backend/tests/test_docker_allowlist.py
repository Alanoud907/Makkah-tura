"""The production image copies an explicit allowlist of files (backend/Dockerfile). A module that app.py
imports but the Dockerfile does not copy crashes the server at boot (ModuleNotFoundError) — this happened
on 2026-11-02 with landmark_catalog.py / place_suggestions.py and was rolled back. These tests rebuild the
image's /app from the Dockerfile COPY lines only and import the app from there, like gunicorn does.
"""
import ast
import os
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

BACKEND = Path(__file__).resolve().parents[1]


def copied_paths():
    files = []
    for line in (BACKEND / 'Dockerfile').read_text(encoding='utf8').splitlines():
        m = re.match(r'\s*COPY\s+(?!--)(.+)\s+\./?\s*$', line)
        if m and 'requirements' not in m.group(1):
            files += m.group(1).split()
    return files


def local_imports(path, seen=None):
    """Backend modules imported (transitively) by a file, ignoring the standard library and packages."""
    seen = set() if seen is None else seen
    for node in ast.walk(ast.parse(path.read_text(encoding='utf8'))):
        names = [a.name for a in node.names] if isinstance(node, ast.Import) else \
                [node.module] if isinstance(node, ast.ImportFrom) and node.module and node.level == 0 else []
        for name in names:
            module = BACKEND / (name.split('.')[0] + '.py')
            if module.exists() and module.name not in seen:
                seen.add(module.name)
                local_imports(module, seen)
    return seen


class DockerAllowlistTests(unittest.TestCase):
    def test_every_backend_module_imported_by_the_app_is_copied_into_the_image(self):
        missing = local_imports(BACKEND / 'app.py') - set(copied_paths())
        self.assertFalse(missing, f'add to the Dockerfile COPY allowlist: {sorted(missing)}')

    def test_every_copied_file_is_in_the_build_context(self):
        # .dockerignore starts with '**' and re-includes files with '!name'; a COPY of a file that is not
        # re-included fails the Blitz build ("not found"), so both lists must agree.
        patterns = (BACKEND / '.dockerignore').read_text(encoding='utf8').splitlines()
        self.assertEqual(patterns[0], '**')
        for item in copied_paths():
            self.assertIn('!' + item.rstrip('/') + ('/' if item.endswith('/') else ''), patterns + [p + '/' for p in patterns], item)

    def test_app_imports_from_an_image_like_directory(self):
        with tempfile.TemporaryDirectory() as image:
            for item in copied_paths():
                source = BACKEND / item.rstrip('/')
                target = Path(image) / item.rstrip('/')
                if source.is_dir():
                    shutil.copytree(source, target)
                else:
                    shutil.copy2(source, target)
            env = {**os.environ, 'PYTHONPATH': '', 'APP_SECRET_KEY': 'image-test-secret-key-0123456789',
                   'GEMINI_API_KEY': '', 'DB_HOST': '127.0.0.1', 'DB_USER': 'x', 'DB_PASSWORD': 'x', 'DB_NAME': 'x'}
            env.pop('DATABASE_URL', None)
            code = 'import sys; sys.path.insert(0, "."); import app; print("ok")'
            result = subprocess.run([sys.executable, '-I', '-c', code.replace('-I', '')], cwd=image, env=env,
                                    capture_output=True, text=True, timeout=120)
            self.assertNotIn('ModuleNotFoundError', result.stderr, result.stderr[-800:])
            self.assertEqual(result.returncode, 0, result.stderr[-800:])


if __name__ == '__main__':
    unittest.main()
