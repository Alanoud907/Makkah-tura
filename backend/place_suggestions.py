"""«اقترح معلمًا» — user suggestions reviewed by an admin (week 11, migration 003).

A registered user submits a suggestion; it is stored in `place_suggestions` with status
'pending' and is NEVER returned by the public endpoints (/places, search, map, recognition all
read only `places`). An admin approves (a new `places` row is created with
recognition_enabled = 0 until it is field-checked) or rejects it with a reason. Every
permission is enforced here, not in the clients.
Before migration 003 the tables do not exist: the routes answer 503 "feature_unavailable".
"""
import math
import os
import re
import unicodedata
from datetime import date

from flask import Response, jsonify, request

from admin_content import serial, valid_url
from landmark_catalog import KEY_TO_LEGACY, SUGGESTIBLE_KEYS, is_missing_table
from production import SERVER_ERROR
from recognition_access import AccountLimiter

CENTER = (21.422487, 39.826206)  # same scope centre as recognition
MAX_IMAGE_BYTES = 5 * 1024 * 1024
MAX_PENDING_PER_USER = 10
DUPLICATE_RADIUS_M = 25
STATUSES = ('pending', 'approved', 'rejected')
_DIACRITICS = re.compile('[ؐ-ًؚ-ٰٟۖ-ۭـ]')


def normalize_name(value):
    """Same spirit as the shared search: no diacritics/tatweel, unified alef/ya/ta marbuta, folded case."""
    text = unicodedata.normalize('NFKC', str(value or '')).strip().lower()
    text = _DIACRITICS.sub('', text)
    text = re.sub('[إأآٱ]', 'ا', text).replace('ى', 'ي').replace('ة', 'ه').replace('ؤ', 'و').replace('ئ', 'ي')
    text = re.sub(r'^(ال)', '', text)
    return re.sub(r'\s+', ' ', re.sub(r'[^\w\s]', ' ', text)).strip()


def distance_m(a, b):
    lat1, lon1, lat2, lon2 = map(math.radians, (a[0], a[1], b[0], b[1]))
    h = math.sin((lat2 - lat1) / 2) ** 2 + math.cos(lat1) * math.cos(lat2) * math.sin((lon2 - lon1) / 2) ** 2
    return 2 * 6371000 * math.asin(math.sqrt(h))


def image_kind(head):
    """MIME type from the file's magic bytes (the client-sent type and file name are ignored)."""
    if head.startswith(b'\xff\xd8\xff'):
        return 'image/jpeg'
    if head.startswith(b'\x89PNG\r\n\x1a\n'):
        return 'image/png'
    if head[:4] == b'RIFF' and head[8:12] == b'WEBP':
        return 'image/webp'
    return None


class SuggestionError(ValueError):
    def __init__(self, code, message, status=400):
        super().__init__(message)
        self.code, self.message, self.status = code, message, status


def clean_submission(form, radius_km):
    def text(key, low, high, required=True):
        value = re.sub(r'\s+', ' ', str(form.get(key) or '')).strip()
        if not value and not required:
            return None
        if not low <= len(value) <= high:
            raise SuggestionError('invalid_' + key, f'الحقل {key} يجب أن يكون بين {low} و{high} حرفًا / {key} length {low}-{high}')
        return value
    name = text('name', 2, 150)
    description = text('description', 10, 1000)
    category = str(form.get('category_key') or '').strip()
    if category not in SUGGESTIBLE_KEYS:
        raise SuggestionError('invalid_category', 'التصنيف غير متاح للاقتراح / Category not allowed')
    try:
        lat, lng = float(form.get('latitude')), float(form.get('longitude'))
    except (TypeError, ValueError):
        raise SuggestionError('invalid_location', 'حددي موقع المكان على الخريطة / Location required')
    if not (math.isfinite(lat) and math.isfinite(lng) and -90 <= lat <= 90 and -180 <= lng <= 180):
        raise SuggestionError('invalid_location', 'إحداثيات غير صالحة / Invalid coordinates')
    if distance_m((lat, lng), CENTER) > radius_km * 1000:
        raise SuggestionError('outside_scope', 'الموقع خارج نطاق مكة المكرمة والمشاعر / Outside Makkah scope')
    source = text('source_url', 8, 500, required=False)
    if source is not None:
        try:
            valid_url(source)
        except ValueError:
            raise SuggestionError('invalid_source_url', 'رابط المصدر يجب أن يبدأ بـ http أو https / Invalid source URL')
    return dict(name=name, name_normalized=normalize_name(name), description=description,
                category_key=category, latitude=round(lat, 7), longitude=round(lng, 7), source_url=source)


def register_suggestion_routes(app, get_db_connection, read_auth_user, read_admin_user, limiter=None):
    # Photos are stored in MySQL (place_suggestion_images), not on disk: they survive a Blitz restart.
    limiter = limiter or AccountLimiter(limit=int(os.getenv('SUGGESTION_LIMIT_PER_HOUR', '5')), window=3600)
    app.config['SUGGESTION_LIMITER'] = limiter
    radius_km = float(os.getenv('MAKKAH_SCOPE_RADIUS_KM', '30'))

    def fail(error):
        return jsonify(success=False, error=error.message, error_code=error.code), error.status

    def run(work):
        connection = cursor = None
        try:
            connection = get_db_connection()
            cursor = connection.cursor(dictionary=True)
            return work(connection, cursor)
        except SuggestionError as error:
            if connection is not None:
                connection.rollback()
            return fail(error)
        except Exception as error:
            if connection is not None:
                try:
                    connection.rollback()
                except Exception:
                    pass
            if is_missing_table(error):
                return jsonify(success=False, error='الميزة غير مفعّلة على الخادم بعد / Feature not enabled yet',
                               error_code='feature_unavailable'), 503
            app.logger.warning('Suggestion request failed: %s', type(error).__name__)
            return jsonify(success=False, error=SERVER_ERROR), 500
        finally:
            if cursor is not None:
                cursor.close()
            if connection is not None:
                connection.close()

    def read_image():
        upload = request.files.get('image')
        if upload is None or not upload.filename:
            return None
        data = upload.read(MAX_IMAGE_BYTES + 1)
        if len(data) > MAX_IMAGE_BYTES:
            raise SuggestionError('image_too_large', 'حجم الصورة يتجاوز 5 MB / Image larger than 5 MB', 413)
        kind = image_kind(data[:16])
        if kind is None:
            raise SuggestionError('invalid_image', 'الصورة يجب أن تكون JPG أو PNG أو WebP / JPG, PNG or WebP only')
        return data, kind

    @app.route('/suggestions', methods=['POST'])
    def create_suggestion():
        user, error = read_auth_user(optional=False)
        if error is not None:
            return error
        form = request.form if request.files or request.form else (request.get_json(silent=True) or {})
        try:
            fields = clean_submission(form, radius_km)
            image = read_image()
        except SuggestionError as error:
            return fail(error)
        retry = limiter.admit(int(user['id']))
        if retry:
            response = jsonify(success=False, error='وصلتِ لحد الاقتراحات، حاولي لاحقًا / Too many suggestions',
                               error_code='rate_limited')
            response.headers['Retry-After'] = str(retry)
            return response, 429

        def work(connection, cursor):
            cursor.execute('SELECT COUNT(*) AS n FROM place_suggestions WHERE user_id = %s AND status = %s',
                           (user['id'], 'pending'))
            if int((cursor.fetchone() or {}).get('n') or 0) >= MAX_PENDING_PER_USER:
                raise SuggestionError('too_many_pending', 'لديك اقتراحات كثيرة قيد المراجعة / Too many pending suggestions', 429)
            cursor.execute('SELECT id, name, name_en, latitude, longitude FROM places')
            here = (fields['latitude'], fields['longitude'])
            for place in cursor.fetchall():
                same_name = fields['name_normalized'] in (normalize_name(place['name']), normalize_name(place.get('name_en')))
                near = place['latitude'] is not None and distance_m(here, (float(place['latitude']), float(place['longitude']))) <= DUPLICATE_RADIUS_M
                if same_name or near:
                    raise SuggestionError('already_exists', 'هذا المعلم موجود في التطبيق / Already in the catalogue', 409)
            cursor.execute("SELECT id, name_normalized, latitude, longitude FROM place_suggestions WHERE status = 'pending' AND "
                           "(name_normalized = %s OR (ABS(latitude - %s) < 0.001 AND ABS(longitude - %s) < 0.001))",
                           (fields['name_normalized'], fields['latitude'], fields['longitude']))
            for row in cursor.fetchall():
                if row['name_normalized'] == fields['name_normalized'] or \
                        distance_m(here, (float(row['latitude']), float(row['longitude']))) <= DUPLICATE_RADIUS_M:
                    raise SuggestionError('duplicate_pending', 'يوجد اقتراح مماثل قيد المراجعة / A similar suggestion is pending', 409)
            cursor.execute('INSERT INTO place_suggestions (user_id, name, name_normalized, category_key, description, '
                           'latitude, longitude, source_url) VALUES (%s,%s,%s,%s,%s,%s,%s,%s)',
                           (user['id'], fields['name'], fields['name_normalized'], fields['category_key'],
                            fields['description'], fields['latitude'], fields['longitude'], fields['source_url']))
            suggestion_id = cursor.lastrowid
            if image is not None:
                # MariaDB refuses statements larger than max_allowed_packet (16 MB by default, 1 MB on some local
                # installs). Check it so a large photo gets a clear 413, never a 500; the transaction rolls back.
                try:
                    cursor.execute('SELECT @@max_allowed_packet AS p')
                    packet = int((cursor.fetchone() or {}).get('p') or 0)
                except Exception:
                    packet = 0
                # The driver escapes binary data in the statement (worst case 2x), so budget twice the photo size.
                if packet and len(image[0]) * 2 > packet - 64 * 1024:
                    raise SuggestionError('image_too_large',
                                          f'حجم الصورة أكبر مما يقبله الخادم ({packet // (1024 * 1024)} MB) / Image too large for the server', 413)
                cursor.execute('INSERT INTO place_suggestion_images (suggestion_id, mime, data) VALUES (%s,%s,%s)',
                               (suggestion_id, image[1], image[0]))
            connection.commit()  # suggestion and photo together, or neither
            return jsonify(success=True, suggestion=dict(id=suggestion_id, status='pending'),
                           message='تم استلام اقتراحك وهو قيد المراجعة من الإدارة / Your suggestion is under review'), 201
        return run(work)

    @app.route('/suggestions/mine', methods=['GET'])
    def my_suggestions():
        user, error = read_auth_user(optional=False)
        if error is not None:
            return error

        def work(connection, cursor):
            cursor.execute('SELECT id, name, category_key, description, latitude, longitude, source_url, status, '
                           'decision_reason, created_at, reviewed_at, approved_place_id FROM place_suggestions '
                           'WHERE user_id = %s ORDER BY id DESC', (user['id'],))
            return jsonify(success=True, suggestions=serial(cursor.fetchall()))
        return run(work)

    @app.route('/admin/suggestions', methods=['GET'])
    def admin_suggestions():
        admin, error = read_admin_user()
        if error is not None:
            return error
        status = (request.args.get('status') or 'pending').strip()
        if status not in STATUSES + ('all',):
            return jsonify(success=False, error='حالة غير صالحة / Invalid status', error_code='invalid_status'), 400

        def work(connection, cursor):
            sql = ('SELECT s.id, s.name, s.category_key, s.description, s.latitude, s.longitude, s.source_url, '
                   'EXISTS (SELECT 1 FROM place_suggestion_images i WHERE i.suggestion_id = s.id) AS has_image, s.status, s.decision_reason, s.created_at, s.reviewed_at, '
                   's.approved_place_id, u.name AS suggested_by, r.name AS reviewed_by_name '
                   'FROM place_suggestions s INNER JOIN users u ON u.id = s.user_id '
                   'LEFT JOIN users r ON r.id = s.reviewed_by')
            params = ()
            if status != 'all':
                sql += ' WHERE s.status = %s'
                params = (status,)
            cursor.execute(sql + ' ORDER BY s.id DESC', params)
            rows = serial(cursor.fetchall())
            for row in rows:
                row['has_image'] = bool(row['has_image'])
            return jsonify(success=True, suggestions=rows)
        return run(work)

    @app.route('/admin/suggestions/<int:suggestion_id>/image', methods=['GET'])
    def admin_suggestion_image(suggestion_id):
        admin, error = read_admin_user()
        if error is not None:
            return error

        def work(connection, cursor):
            cursor.execute('SELECT mime, data FROM place_suggestion_images WHERE suggestion_id = %s', (suggestion_id,))
            row = cursor.fetchone()
            if row is None or row['mime'] not in ('image/jpeg', 'image/png', 'image/webp'):
                raise SuggestionError('not_found', 'لا توجد صورة / No image', 404)
            response = Response(bytes(row['data']), mimetype=row['mime'])
            response.headers['Cache-Control'] = 'no-store'
            response.headers['X-Content-Type-Options'] = 'nosniff'
            response.headers['Content-Disposition'] = 'inline'
            return response
        return run(work)

    def pending_for_update(cursor, suggestion_id):
        cursor.execute('SELECT * FROM place_suggestions WHERE id = %s FOR UPDATE', (suggestion_id,))
        row = cursor.fetchone()
        if row is None:
            raise SuggestionError('not_found', 'الاقتراح غير موجود / Suggestion not found', 404)
        if row['status'] != 'pending':
            raise SuggestionError('already_decided', 'تم البت في هذا الاقتراح سابقًا / Already decided', 409)
        return row

    @app.route('/admin/suggestions/<int:suggestion_id>/approve', methods=['POST'])
    def approve_suggestion(suggestion_id):
        admin, error = read_admin_user()
        if error is not None:
            return error
        body = request.get_json(silent=True) or {}

        def work(connection, cursor):
            row = pending_for_update(cursor, suggestion_id)
            # The admin may correct the fields before publishing; the same validation applies.
            merged = {k: body.get(k, row[k]) for k in ('name', 'description', 'category_key', 'latitude', 'longitude', 'source_url')}
            fields = clean_submission(merged, radius_km)
            name_en = (str(body.get('name_en') or '').strip() or None)
            description_en = (str(body.get('description_en') or '').strip() or None)
            note = (str(body.get('note') or '').strip()[:500] or None)
            cursor.execute('INSERT INTO places (name, description, image, category, latitude, longitude, name_en, '
                           'description_en, recognition_enabled) VALUES (%s,%s,%s,%s,%s,%s,%s,%s,0)',
                           (fields['name'], fields['description'], '', KEY_TO_LEGACY[fields['category_key']],
                            fields['latitude'], fields['longitude'], name_en, description_en))
            place_id = cursor.lastrowid
            cursor.execute('INSERT INTO place_category_links (place_id, category_key, is_primary) VALUES (%s,%s,1)',
                           (place_id, fields['category_key']))
            cursor.execute('INSERT INTO place_geo (place_id, source_name, source_url, latitude, longitude, confirmed, '
                           'is_display, checked_on, notes) VALUES (%s,%s,%s,%s,%s,0,1,%s,%s)',
                           (place_id, 'اقتراح مستخدم', fields['source_url'], fields['latitude'], fields['longitude'],
                            date.today().isoformat(), f'اقتراح رقم {suggestion_id}؛ اعتمده المدير {admin["id"]}؛ الإحداثيات غير مؤكدة ميدانيًا'))
            cursor.execute("UPDATE place_suggestions SET status = 'approved', reviewed_by = %s, reviewed_at = NOW(), "
                           "decision_reason = %s, approved_place_id = %s WHERE id = %s AND status = 'pending'",
                           (admin['id'], note, place_id, suggestion_id))
            connection.commit()
            return jsonify(success=True, suggestion=dict(id=suggestion_id, status='approved', place_id=place_id),
                           recognition_enabled=False)
        return run(work)

    @app.route('/admin/suggestions/<int:suggestion_id>/reject', methods=['POST'])
    def reject_suggestion(suggestion_id):
        admin, error = read_admin_user()
        if error is not None:
            return error
        reason = re.sub(r'\s+', ' ', str((request.get_json(silent=True) or {}).get('reason') or '')).strip()
        if not 3 <= len(reason) <= 500:
            return jsonify(success=False, error='سبب الرفض مطلوب (3–500 حرف) / Reason required',
                           error_code='reason_required'), 400

        def work(connection, cursor):
            pending_for_update(cursor, suggestion_id)
            cursor.execute("UPDATE place_suggestions SET status = 'rejected', reviewed_by = %s, reviewed_at = NOW(), "
                           "decision_reason = %s WHERE id = %s AND status = 'pending'", (admin['id'], reason, suggestion_id))
            connection.commit()
            return jsonify(success=True, suggestion=dict(id=suggestion_id, status='rejected'))
        return run(work)
