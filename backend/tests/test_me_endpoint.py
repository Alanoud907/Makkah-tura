"""Offline tests for GET /me. No real DB, network or secrets."""
import unittest
from unittest.mock import Mock

from itsdangerous import URLSafeTimedSerializer

from test_auth_rate_limit import PASSWORD, load_app
from werkzeug.security import generate_password_hash

ROW = {'id': 7, 'name': 'Sara', 'email': 'sara@example.test', 'role': 'user', 'user_type': 'local',
       'created_at': None, 'password_hash': generate_password_hash(PASSWORD)}


class MeEndpointTests(unittest.TestCase):
    def setUp(self):
        self.module = load_app()
        self.client = self.module.app.test_client()
        self.cursor = Mock()
        self.cursor.fetchone.return_value = dict(ROW)
        db = Mock()
        db.cursor.return_value = self.cursor
        self.module._test_connect.side_effect = None
        self.module._test_connect.return_value = db
        self.token = self.module._create_auth_token(7)

    def get(self, header=None):
        return self.client.get('/me', headers={'Authorization': header} if header is not None else {})

    def test_valid_token_returns_login_shaped_user(self):
        response = self.get('Bearer ' + self.token)
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.headers['Cache-Control'], 'no-store')
        self.assertEqual(set(response.json), {'success', 'user'})
        self.assertTrue(response.json['success'])
        login = self.client.post('/login', json={'email': 'sara@example.test', 'password': PASSWORD})
        self.assertEqual(response.json['user'], login.json['user'])
        self.assertEqual(set(response.json['user']), {'id', 'name', 'email', 'role'})
        text = response.get_data(as_text=True)
        for secret in ('password', 'hash', 'token', 'reset', self.token):
            self.assertNotIn(secret, text.lower() if secret != self.token else text)

    def test_no_db_writes(self):
        self.get('Bearer ' + self.token)
        executed = ' '.join(str(c.args[0]).upper() for c in self.cursor.execute.call_args_list)
        for word in ('INSERT', 'UPDATE', 'DELETE'):
            self.assertNotIn(word, executed)
        self.module._test_connect.return_value.commit.assert_not_called()

    def test_bad_headers_are_401(self):
        for header in (None, '', 'Basic abc', 'Bearer ', 'Bearer', 'Bearer ' + self.token + 'x', 'Bearer garbage'):
            response = self.get(header)
            self.assertEqual(response.status_code, 401, header)
            self.assertFalse(response.json['success'])
            self.assertEqual(response.headers['Cache-Control'], 'no-store')

    def test_expired_token_is_401(self):
        stale = self.module._auth_serializer.dumps({'user_id': 7})
        original = self.module.AUTH_TOKEN_MAX_AGE_SECONDS
        self.module.AUTH_TOKEN_MAX_AGE_SECONDS = -1
        try:
            self.assertEqual(self.get('Bearer ' + stale).status_code, 401)
        finally:
            self.module.AUTH_TOKEN_MAX_AGE_SECONDS = original

    def test_wrong_secret_token_is_401(self):
        forged = URLSafeTimedSerializer('other-secret', salt='makkah-tura-auth').dumps({'user_id': 7})
        self.assertEqual(self.get('Bearer ' + forged).status_code, 401)

    def test_deleted_user_is_401(self):
        self.cursor.fetchone.return_value = None
        self.assertEqual(self.get('Bearer ' + self.token).status_code, 401)


if __name__ == '__main__':
    unittest.main()
