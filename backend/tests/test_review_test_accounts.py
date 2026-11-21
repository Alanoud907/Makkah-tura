"""Reviews written by reserved test accounts (*.invalid, RFC 2606/6761) never reach public ratings;
they are kept (not deleted) and remain visible to their own author."""
import socket
import unittest
from unittest.mock import patch

from test_place_reviews import APP, Store


class TestAccountReviewTests(unittest.TestCase):
    def setUp(self):
        self.store = Store()
        self.addCleanup(self.store.db.close)
        self.store.db.execute("INSERT INTO users VALUES (9,'QA','qa.x@example.invalid','visitor','user','2026-01-01')")
        self.store.db.commit()
        for guard in (
            patch.object(APP, 'get_db_connection', self.store.connect),
            patch('mysql.connector.connect', side_effect=AssertionError('Real DB forbidden')),
            patch.object(socket.socket, 'connect', side_effect=AssertionError('Network forbidden')),
        ):
            guard.start()
            self.addCleanup(guard.stop)
        self.client = APP.app.test_client()

    def test_only_test_review_shows_no_rating(self):
        self.store.seed(9, 4)
        place = self.client.get('/places/1').json['place']
        self.assertEqual((place['rating'], place['review_count']), (0.0, 0))
        listing = self.client.get('/places').json['places'][0]
        self.assertEqual((listing['rating'], listing['review_count']), (0.0, 0))
        reviews = self.client.get('/places/1/reviews').json
        self.assertEqual((reviews['rating'], reviews['review_count'], reviews['reviews']), (0.0, 0, []))
        self.assertEqual(self.store.count(), 1)  # kept, not deleted

    def test_real_reviews_count_and_test_review_is_ignored(self):
        self.store.seed(1, 5)
        self.store.seed(2, 3)
        self.store.seed(9, 1)
        payload = self.client.get('/places/1/reviews').json
        self.assertEqual((payload['rating'], payload['review_count']), (4.0, 2))
        # الهوية لم تعد تُكشف؛ التقييمات المزروعة 5 و3 و1 (المحجوب) فنُثبت الإقصاء بالقيم.
        self.assertEqual(sorted(r['rating'] for r in payload['reviews']), [3.0, 5.0])
        place = self.client.get('/places/1').json['place']
        self.assertEqual((place['rating'], place['review_count']), (4.0, 2))
        self.assertIsInstance(place['rating'], float)

    def test_author_still_sees_own_test_review(self):
        self.store.seed(9, 4)
        token = APP._create_auth_token(9)
        payload = self.client.get('/places/1/reviews', headers={'Authorization': 'Bearer ' + token}).json
        self.assertEqual(payload['user_review']['rating'], 4.0)
        # صف المؤلف وحده يظهر له (بالقيمة 4.0 لا بالهوية التي لم تعد تُكشف).
        self.assertEqual([r['rating'] for r in payload['reviews']], [4.0])
        self.assertEqual(payload['review_count'], 0)


if __name__ == '__main__':
    unittest.main()
