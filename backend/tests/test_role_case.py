"""Owner-or-admin checks accept an admin role stored with any letter case; users stay blocked."""
import unittest
from unittest.mock import Mock

from test_auth_rate_limit import load_app


class RoleCaseTests(unittest.TestCase):
    def client_for(self, role):
        module = load_app()
        cursor = Mock()
        cursor.fetchone.return_value = {'id': 1, 'name': 'A', 'email': 'a@example.test', 'role': role}
        cursor.fetchall.return_value = []
        db = Mock()
        db.cursor.return_value = cursor
        module._test_connect.side_effect = None
        module._test_connect.return_value = db
        token = module._create_auth_token(1)
        return module.app.test_client(), {'Authorization': 'Bearer ' + token}

    def test_capitalized_admin_can_read_another_users_favorites(self):
        for role in ('admin', 'Admin', ' ADMIN '):
            client, headers = self.client_for(role)
            self.assertNotEqual(client.get('/users/2/favorites', headers=headers).status_code, 403, role)

    def test_regular_user_still_cannot_read_another_users_favorites(self):
        for role in ('user', 'User', None, ''):
            client, headers = self.client_for(role)
            self.assertEqual(client.get('/users/2/favorites', headers=headers).status_code, 403, role)


if __name__ == '__main__':
    unittest.main()
