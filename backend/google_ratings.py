"""Opt-in Places API(New) ratings. Disabled without independent billing approval.

No result caching, persistence, bulk fetch, review text, names, photos or browser key.
Quota counters contain counts/time only. Single worker fits current gunicorn config;
provider/project quotas must be configured before enabling any multi-worker deployment.
"""
from datetime import datetime, timezone
import json
import math
import os
import re
from threading import Lock
from urllib.parse import urlsplit

import httpx
from flask import jsonify


def _transport(url, headers):
    with httpx.Client(timeout=3.0, follow_redirects=False) as client:
        with client.stream('GET', url, headers=headers) as response:
            content = bytearray()
            for chunk in response.iter_bytes():
                content.extend(chunk)
                if len(content) > 65536:
                    raise ValueError('Provider response too large')
            return response.status_code, json.loads(content)


class GoogleRatingsService:
    def __init__(self, *, enabled=False, billing_approved=False, api_key='', daily_limit=0,
                 transport=_transport, clock=lambda: datetime.now(timezone.utc)):
        self.enabled = enabled and billing_approved and bool(api_key) and 0 < daily_limit <= 1000
        self.key, self.daily_limit, self.transport, self.clock = api_key, daily_limit, transport, clock
        self.lock = Lock()
        self.day = self.minute = None
        self.used = self.minute_used = 0

    def get(self, place_id):
        result = dict(source='google_maps', label_ar='تقييم Google Maps', label_en='Google Maps rating',
                      status='disabled', rating=None, user_rating_count=None, google_maps_url=None,
                      attribution='Google Maps', attributions=[], attribution_links=[], fetched_at=None)
        if not self.enabled:
            return result
        if not isinstance(place_id, str) or not re.fullmatch('[A-Za-z0-9_-]{5,255}', place_id):
            return dict(result, status='unmapped')
        now = self.clock()
        with self.lock:
            day, minute = now.date(), int(now.timestamp()) // 60
            if self.day != day:
                self.day, self.used = day, 0
            if self.minute != minute:
                self.minute, self.minute_used = minute, 0
            if self.used >= self.daily_limit:
                return dict(result, status='quota_exhausted')
            if self.minute_used >= 20:
                return dict(result, status='rate_limited')
            self.used += 1
            self.minute_used += 1
        try:
            status, data = self.transport('https://places.googleapis.com/v1/places/' + place_id, {
                'X-Goog-Api-Key': self.key,
                'X-Goog-FieldMask': 'rating,userRatingCount,googleMapsUri,attributions'})
            if status == 429:
                return dict(result, status='rate_limited')
            if status != 200 or not isinstance(data, dict):
                return dict(result, status='unavailable')
            rating, count = data.get('rating'), data.get('userRatingCount')
            if rating is None and count in (None, 0):
                return dict(result, status='no_ratings')
            if (type(rating) not in (int, float) or not math.isfinite(rating) or not 1 <= rating <= 5
                    or type(count) is not int or count < 1):
                return dict(result, status='unavailable')
            url = urlsplit(data.get('googleMapsUri') or '')
            if (url.scheme != 'https' or url.hostname not in ('maps.google.com', 'www.google.com', 'google.com', 'maps.app.goo.gl')
                    or url.username or url.password):
                return dict(result, status='unavailable')
            attributions = []
            for row in data.get('attributions') or []:
                link = urlsplit(row.get('providerUri') or '')
                if link.scheme == 'https' and link.hostname and not link.username and not link.password:
                    attributions.append(dict(provider=str(row.get('provider') or '')[:255], url=link.geturl()))
            # `attributions` (names) is what the app shows; `attribution_links` carries the provider links.
            return dict(result, status='available', rating=float(rating), user_rating_count=count,
                        google_maps_url=url.geturl(), attributions=[a['provider'] for a in attributions if a['provider']],
                        attribution_links=attributions, fetched_at=now.isoformat())
        except Exception:
            return dict(result, status='unavailable')


def register_google_ratings(app, connect):
    try:
        cap = int(os.getenv('GOOGLE_PLACES_DAILY_LIMIT', '0'))
    except ValueError:
        cap = 0
    service = GoogleRatingsService(enabled=os.getenv('GOOGLE_PLACES_ENABLED') == 'true',
                                   billing_approved=os.getenv('GOOGLE_PLACES_BILLING_APPROVED') == 'true',
                                   api_key=os.getenv('GOOGLE_PLACES_API_KEY', ''), daily_limit=cap)
    app.extensions['google_ratings'] = service

    @app.get('/places/<int:place_id>/external-ratings/google')
    def google_place_rating(place_id):
        # Publication before_request guard also protects this endpoint.
        external_id = None
        connection = cursor = None
        if service.enabled:
            try:
                connection = connect()
                cursor = connection.cursor(dictionary=True)
                cursor.execute("SELECT external_id FROM place_external_ids WHERE place_id=%s AND provider='google_places'", (place_id,))
                row = cursor.fetchone()
                external_id = row['external_id'] if row else None
            except Exception:
                response = jsonify(success=True, google=dict(source='google_maps', status='unavailable', rating=None,
                                                             user_rating_count=None))
                response.headers['Cache-Control'] = 'private, no-store'
                return response
            finally:
                if cursor is not None:
                    cursor.close()
                if connection is not None:
                    connection.close()
        response = jsonify(success=True, google=service.get(external_id))
        response.headers['Cache-Control'] = 'private, no-store'
        return response
