import unittest
from unittest.mock import Mock

from google_ratings import GoogleRatingsService


class GoogleRatingsTests(unittest.TestCase):
    def service(self, **kwargs):
        return GoogleRatingsService(enabled=True, billing_approved=True, api_key='test-only-key', daily_limit=2, **kwargs)

    def test_disabled_or_unapproved_billing_never_calls_network(self):
        fetch = Mock()
        for enabled, approved, key, cap in ((False, True, 'key', 2), (True, False, 'key', 2),
                                            (True, True, '', 2), (True, True, 'key', 0)):
            service = GoogleRatingsService(enabled=enabled, billing_approved=approved, api_key=key,
                                           daily_limit=cap, transport=fetch)
            self.assertEqual(service.get('synthetic-place-id')['status'], 'disabled')
        fetch.assert_not_called()

    def test_only_rating_count_and_attribution_returned_separately(self):
        fetch = Mock(return_value=(200, {'rating': 4.6, 'userRatingCount': 12,
                                         'googleMapsUri': 'https://maps.google.com/?cid=synthetic',
                                         'reviews': [{'author': 'MUST_NOT_RETURN'}]}))
        result = self.service(transport=fetch).get('synthetic-place-id')
        self.assertEqual((result['rating'], result['user_rating_count']), (4.6, 12))
        self.assertEqual(result['source'], 'google_maps')
        self.assertNotIn('reviews', result)
        self.assertNotIn('MUST_NOT_RETURN', str(result))
        args, _ = fetch.call_args
        self.assertEqual(args[1]['X-Goog-FieldMask'], 'rating,userRatingCount,googleMapsUri,attributions')

    def test_no_ratings_errors_and_quota_never_fabricate_zero_stars(self):
        for status, payload, expected in ((200, {}, 'no_ratings'), (429, {}, 'rate_limited'),
                                            (500, {}, 'unavailable'), (403, {}, 'unavailable'),
                                            (200, {'rating': True, 'userRatingCount': 1}, 'unavailable'),
                                            (200, {'rating': 8, 'userRatingCount': 1}, 'unavailable')):
            with self.subTest(status=status, payload=payload):
                result = self.service(transport=lambda *args: (status, payload)).get('synthetic-place-id')
                self.assertEqual(result['status'], expected)
                self.assertIsNone(result['rating'])
        fetch = Mock(side_effect=TimeoutError('API key must not leak'))
        service = self.service(transport=fetch)
        self.assertEqual(service.get('synthetic-place-id')['status'], 'unavailable')
        self.assertEqual(service.get('synthetic-place-id')['status'], 'unavailable')
        self.assertEqual(service.get('synthetic-place-id')['status'], 'quota_exhausted')
        self.assertEqual(fetch.call_count, 2)

    def test_unmapped_or_invalid_ids_and_unsafe_links(self):
        fetch = Mock(return_value=(200, {'rating': 4, 'userRatingCount': 3, 'googleMapsUri': 'javascript:alert(1)'}))
        service = self.service(transport=fetch)
        self.assertEqual(service.get(None)['status'], 'unmapped')
        self.assertEqual(service.get('../private')['status'], 'unmapped')
        fetch.assert_not_called()
        self.assertEqual(service.get('synthetic-place-id')['status'], 'unavailable')
