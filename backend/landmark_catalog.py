"""Landmark categories shared by the app and the website (week 11).

One place keeps one row in `places`; its categories come from `place_category_links`
(migration 003). Until 003 is applied the legacy `places.category` text is mapped to the
new keys, so the API answers the same shape before and after the migration.
Hotels were removed for good (migration 005, supervisor's requirement of week 11): there is no hotels
category any more. A leftover link to an unknown key (e.g. a database that has not run 005 yet) keeps
`show_on_landmark_map` false, so such a row never reaches the landmark map or `?scope=landmarks`.
"""
import re
from urllib.parse import parse_qs, quote, urlsplit

from flask import jsonify, request
from mysql.connector import errorcode
from mysql.connector import Error as MySQLError

from production import SERVER_ERROR

# key, Arabic, English, shown on the landmark map, sort order
CATEGORIES = (
    ('historical', 'المعالم التاريخية', 'Historical landmarks', True, 1),
    ('mosques', 'المساجد', 'Mosques', True, 2),
    ('museums_culture', 'المتاحف', 'Museums', True, 3),
    ('markets', 'الأسواق والمحلات', 'Markets and shops', True, 4),
    ('libraries', 'المكتبات', 'Libraries', True, 5),
    ('sacred_sites', 'المشاعر المقدسة', 'Holy sites', True, 6),
)
CATEGORY_KEYS = tuple(c[0] for c in CATEGORIES)
LANDMARK_KEYS = frozenset(c[0] for c in CATEGORIES if c[3])
# What a registered user may suggest: every category.
SUGGESTIBLE_KEYS = LANDMARK_KEYS

# Legacy `places.category` values (Flask, Flutter, Base44) -> new key.
# Mountains and natural sites belong to "historical landmarks" (doctor's week 11 note).
LEGACY_TO_KEY = {
    'دينية': 'mosques', 'مسجد': 'mosques', 'مساجد': 'mosques', 'mosques': 'mosques',
    'تاريخية': 'historical', 'تاريخي': 'historical', 'طبيعية': 'historical', 'جبل': 'historical',
    'معالم تاريخية': 'historical', 'historical': 'historical',
    'أسواق': 'markets', 'سوق': 'markets', 'markets': 'markets',
    'مكتبات': 'libraries', 'مكتبة': 'libraries', 'المكتبات': 'libraries', 'libraries': 'libraries',
    'المعالم التاريخية': 'historical', 'المساجد': 'mosques', 'المتاحف': 'museums_culture',
    'الأسواق والمحلات': 'markets', 'المشاعر المقدسة': 'sacred_sites',
    'متاحف': 'museums_culture', 'متحف': 'museums_culture', 'ثقافية': 'museums_culture',
    'museums_culture': 'museums_culture',
    'مشاعر': 'sacred_sites', 'مشاعر مقدسة': 'sacred_sites', 'sacred_sites': 'sacred_sites',
}
# New key -> legacy label stored in places.category for rows created after 003
# (older clients keep working because they read the legacy text).
KEY_TO_LEGACY = {'historical': 'تاريخية', 'mosques': 'دينية', 'museums_culture': 'متاحف',
                 'markets': 'أسواق', 'libraries': 'مكتبات', 'sacred_sites': 'مشاعر'}


def is_missing_table(error):
    return isinstance(error, MySQLError) and error.errno == errorcode.ER_NO_SUCH_TABLE


def legacy_key(category):
    return LEGACY_TO_KEY.get(str(category or '').strip())


def categories_payload():
    return [dict(key=k, name_ar=ar, name_en=en, show_on_landmark_map=shown, sort_order=order)
            for k, ar, en, shown, order in CATEGORIES]


def google_maps_url(place):
    """Official Google Maps URL (no API key, no billing). Google's own reviews are shown
    by Google on that page; Makkah Tura never copies, stores or averages them."""
    name = (place.get('name_en') or '').strip()
    if name:
        return 'https://www.google.com/maps/search/?api=1&query=' + quote(name + ', Makkah', safe='')
    lat, lng = place.get('latitude'), place.get('longitude')
    if lat is None or lng is None:
        return None
    return 'https://www.google.com/maps/search/?api=1&query=' + quote(f'{float(lat)},{float(lng)}', safe='')


def _read_links(cursor):
    """{place_id: [(key, is_primary)]} from migration 003, or None before it is applied."""
    try:
        cursor.execute('SELECT place_id, category_key, is_primary FROM place_category_links '
                       'ORDER BY place_id, is_primary DESC, category_key')
        rows = cursor.fetchall()
    except Exception:
        # Before migration 003 (missing table) or on any read problem, fall back to the legacy column:
        # the public list must never fail because of the category tables.
        return None
    links = {}
    try:
        for row in rows:
            if row['category_key'] in CATEGORY_KEYS:
                links.setdefault(int(row['place_id']), []).append((row['category_key'], bool(row['is_primary'])))
    except Exception:
        return None
    return links


# place_relations.relation values and how they read from the other side.
RELATION_KINDS = ('located_on', 'part_of', 'related')
INVERSE_RELATION = {'located_on': 'contains', 'part_of': 'includes', 'related': 'related'}


def _read_relations(cursor):
    try:
        cursor.execute(
            'SELECT r.place_id, r.related_place_id, r.relation FROM place_relations r '
            'JOIN places a ON a.id = r.place_id AND a.catalog_listed = 1 '
            'JOIN places b ON b.id = r.related_place_id AND b.catalog_listed = 1 '
            'ORDER BY r.place_id, r.related_place_id'
        )
        rows = cursor.fetchall()
    except Exception:
        return {}
    relations = {}
    try:
        for row in rows:
            a, b, kind = int(row['place_id']), int(row['related_place_id']), row['relation']
            relations.setdefault(a, []).append(dict(id=b, relation=kind))
            relations.setdefault(b, []).append(dict(id=a, relation=INVERSE_RELATION.get(kind, 'related')))
    except Exception:
        return {}
    return relations


def _read_verified_maps_links(cursor):
    # Legacy rows with a generic documentation URL keep their existing name-based links.
    try:
        cursor.execute(
            "SELECT place_id, external_id, source_url FROM place_external_ids "
            "WHERE provider='google_places' AND source_url LIKE %s",
            ('https://www.google.com/maps/search/?%',),
        )
        rows = cursor.fetchall()
        links = {}
        for row in rows:
            external_id = row['external_id'] or ''
            source_url = row['source_url']
            if not re.fullmatch(r'[A-Za-z0-9_-]{10,255}', external_id):
                continue
            url = urlsplit(source_url)
            params = parse_qs(url.query)
            if ((url.scheme, url.netloc, url.path) == ('https', 'www.google.com', '/maps/search/')
                    and not url.fragment and params.get('api') == ['1']
                    and params.get('query_place_id') == [external_id] and len(params.get('query', [])) == 1):
                links[int(row['place_id'])] = source_url
        return links
    except MySQLError as error:
        if not is_missing_table(error):
            raise
        return {}


def annotate(places, cursor):
    """Adds category_key, categories, show_on_landmark_map, related_places, google_maps_url
    and rating_source to rows read from `places`. Never drops or reorders rows."""
    links = _read_links(cursor) if cursor is not None else None
    relations = _read_relations(cursor) if cursor is not None else {}
    maps_links = _read_verified_maps_links(cursor) if cursor is not None else {}
    for place in places:
        pid = int(place['id'])
        linked = (links or {}).get(pid)
        if linked:
            keys = [k for k, _ in linked]
            primary = next((k for k, is_primary in linked if is_primary), keys[0])
        else:
            primary = legacy_key(place.get('category'))
            keys = [primary] if primary else []
        place['category_key'] = primary
        place['categories'] = keys
        # A place with no known category stays on the map; a link to an unknown key (stale 'hotels') hides it.
        place['show_on_landmark_map'] = all(k in LANDMARK_KEYS for k in keys)
        place['related_places'] = relations.get(pid, [])
        place['google_maps_url'] = maps_links.get(pid) or google_maps_url(place)
        place['rating_source'] = 'makkah_tura'
    return places


# Every photo the apps show is a downscaled copy (max 1280 px) that the cards crop to fit: CC BY / BY-SA ask to say that it was modified.
IMAGE_CHANGES = 'Resized and cropped for display'


def attribution_text(row):
    """One line the apps can show as-is: «Photo: <author> · <licence> · <source>» (public domain / CC0 need no credit)."""
    author = str(row.get('author') or '').strip()
    license_name = str(row.get('license') or '').strip()
    source = str(row.get('source_name') or '').strip()
    return ' · '.join(part for part in (author, license_name, source) if part)


def attach_image_credits(places, cursor, image_url):
    """Adds `image_credits` (one entry per credited image, in gallery order) and `image_credit` (the main
    image's entry or None). Every place gets both keys. Before migration 006 the table does not exist:
    the lists are empty and nothing else changes."""
    credits = {}
    if cursor is not None:
        try:
            cursor.execute('SELECT place_id, image, title, author, license, license_url, source_name, source_url, '
                           'attribution_required FROM place_image_credits')
            for row in cursor.fetchall():
                credits[(int(row['place_id']), row['image'])] = row
        except MySQLError as error:
            if not is_missing_table(error):
                raise
    for place in places:
        entries = []
        for value in place.get('images') or []:
            row = credits.get((int(place['id']), value))
            url = image_url(value)
            if row and url:
                entries.append(dict(
                    image_url=url, title=row.get('title'), author=row['author'], license=row['license'],
                    license_url=row.get('license_url'), source_name=row['source_name'], source_url=row['source_url'],
                    attribution_required=bool(row.get('attribution_required')), attribution=attribution_text(row),
                    modified=True, changes=IMAGE_CHANGES))
        place['image_credits'] = entries
        main = image_url(place.get('image'))
        place['image_credit'] = next((e for e in entries if e['image_url'] == main), None)
    return places


def filter_places(places, args):
    """`?scope=landmarks` keeps places shown on the landmark map; `?category=<key>` keeps places tagged with that key.
    Without parameters the list is unchanged (older app and site builds keep working)."""
    scope = (args.get('scope') or '').strip()
    category = (args.get('category') or '').strip()
    if scope and scope not in ('landmarks', 'all'):
        raise ValueError('scope')
    if category and category not in CATEGORY_KEYS:
        raise ValueError('category')
    if scope == 'landmarks':
        places = [p for p in places if p.get('show_on_landmark_map')]
    if category:
        places = [p for p in places if category in p.get('categories', [])]
    return places


def recognition_pool(places):
    """Places the recognizer may name: rows with recognition_enabled = 0 (added by an admin from a
    suggestion, not yet field-checked) are excluded. Before migration 003 the column does not
    exist and every place stays in the pool, exactly as before."""
    return [p for p in places if str(p.get('recognition_enabled', 1)) not in ('0', 'False', 'false')]


def register_category_routes(app):
    @app.route('/categories', methods=['GET'])
    def get_categories():
        try:
            return jsonify(success=True, categories=categories_payload())
        except Exception:
            return jsonify(success=False, error=SERVER_ERROR), 500
