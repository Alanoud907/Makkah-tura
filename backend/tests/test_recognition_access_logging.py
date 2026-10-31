"""Denied /recognize requests and provider exceptions are logged by code only: bounded, no secrets or user data."""
import io
import unittest
from unittest.mock import Mock, patch

from flask import Flask
from PIL import Image

from recognition_access import DENIAL_LOG_INTERVAL, configure_recognition_access
from test_recognition import load_app

TOKEN = 'PRIVATE-TOKEN-VALUE'


def tiny_app(read_user, audit, clock):
    app = Flask('access_logging')
    app.config['TESTING'] = False

    @app.post('/recognize')
    def recognize():
        return 'ok'

    configure_recognition_access(app, read_user, audit, clock)
    return app


class DenialLoggingTests(unittest.TestCase):
    def setUp(self):
        self.now = [100.0]
        self.audit = Mock()
        self.user = Mock(return_value=({'id': 424242}, None))

    def client(self):
        return tiny_app(self.user, self.audit, lambda: self.now[0]).test_client()

    def test_401_is_logged_once_with_code_only(self):
        self.user.return_value = (None, ('error', 401))
        response = self.client().post('/recognize', headers={'Authorization': 'Bearer ' + TOKEN})
        self.assertEqual(response.status_code, 401)
        self.audit.assert_called_once_with(result='access_denied', error_code='unauthorized', status=401, suppressed=None)
        self.assertNotIn(TOKEN, str(self.audit.call_args))

    def test_repeats_are_suppressed_then_counted(self):
        self.user.return_value = (None, ('error', 401))
        client = self.client()
        for _ in range(20):
            client.post('/recognize')
        self.assertEqual(self.audit.call_count, 1)
        self.now[0] += DENIAL_LOG_INTERVAL + 1
        client.post('/recognize')
        self.assertEqual(self.audit.call_count, 2)
        self.assertEqual(self.audit.call_args.kwargs['suppressed'], 19)

    def test_reasons_are_throttled_independently_and_stay_bounded(self):
        client = self.client()
        self.user.return_value = (None, ('error', 401))
        client.post('/recognize')
        self.user.side_effect = RuntimeError('PRIVATE DETAILS')
        self.assertEqual(client.post('/recognize').status_code, 503)
        self.assertEqual([c.kwargs['error_code'] for c in self.audit.call_args_list], ['unauthorized', 'auth_unavailable'])
        self.assertNotIn('PRIVATE', str(self.audit.call_args_list))

    def test_429_logs_retry_seconds_but_never_the_account(self):
        client = self.client()
        for _ in range(6):
            self.assertEqual(client.post('/recognize').status_code, 200)
        response = client.post('/recognize')
        self.assertEqual(response.status_code, 429)
        call = self.audit.call_args
        self.assertEqual((call.kwargs['error_code'], call.kwargs['status']), ('recognition_rate_limited', 429))
        self.assertEqual(call.kwargs['retry_after'], int(response.headers['Retry-After']))
        self.assertNotIn('424242', str(call))
        self.assertFalse({'user', 'user_id', 'ip', 'token'} & set(call.kwargs))

    def test_allowed_requests_log_nothing_and_audit_failures_do_not_change_responses(self):
        self.assertEqual(self.client().post('/recognize').status_code, 200)
        self.audit.assert_not_called()
        self.audit.side_effect = RuntimeError('logging broke')
        self.user.return_value = (None, ('error', 401))
        response = self.client().post('/recognize')
        self.assertEqual((response.status_code, response.json['error_code']), (401, 'unauthorized'))

    def test_no_audit_function_means_no_logging_and_same_contract(self):
        self.user.return_value = (None, ('error', 401))
        app = tiny_app(self.user, None, lambda: 0)
        response = app.test_client().post('/recognize')
        self.assertEqual((response.status_code, response.json['error_code']), (401, 'unauthorized'))


class RealAppLoggingTests(unittest.TestCase):
    def setUp(self):
        self.module = load_app()
        self.module.app.config['RECOGNITION_TEST_SKIP_ACCESS'] = False
        self.client = self.module.app.test_client()

    def test_real_401_line_has_code_and_no_credentials(self):
        with self.assertLogs('makkah.recognition', level='INFO') as captured:
            response = self.client.post('/recognize', headers={'Authorization': 'Bearer ' + TOKEN})
        self.assertEqual(response.status_code, 401)
        line = ' '.join(captured.output)
        for expected in ('result=access_denied', 'error_code=unauthorized', 'status=401'):
            self.assertIn(expected, line)
        for forbidden in (TOKEN, 'Bearer', 'Authorization'):
            self.assertNotIn(forbidden, line)

    def test_provider_exception_logs_type_only(self):
        self.module.app.config['RECOGNITION_TEST_SKIP_ACCESS'] = True
        image = io.BytesIO()
        Image.new('RGB', (3, 3)).save(image, 'PNG')
        image.seek(0)
        with patch.object(self.module, 'cached_visual_analysis', side_effect=RuntimeError('PRIVATE SECRET TEXT')), \
                self.assertLogs(self.module.app.logger, level='WARNING') as captured:
            response = self.client.post('/recognize', data={'image': (image, 'x.png')})
        self.assertEqual(response.status_code, 502)
        text = '\n'.join(captured.output)
        self.assertIn('Recognition provider failed: RuntimeError', text)
        self.assertNotIn('PRIVATE', text)
        self.assertNotIn('Traceback', text)


if __name__ == '__main__':
    unittest.main()
