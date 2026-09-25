# ============================================================================
# الملف: app.py
# الوظيفة: خادم Flask الرئيسي وواجهات REST للمشروع.
# الأقسام/المسؤوليات الرئيسية:
# - تهيئة Flask/Gemini/SMTP
# - المصادقة
# - استعادة كلمة المرور
# - المعالم والصور والتقييم والعنوان الوطني
# - الشخصيات المرتبطة بالمعالم
# - التراث
# - التعرف على الصور وإرجاع بيانات المعلم الكاملة
# ============================================================================
import os
import datetime
import hashlib
import secrets
import smtplib
from pathlib import Path

from email.message import EmailMessage

from database import get_db_connection
from flask import Flask, jsonify, request
from flask_cors import CORS
from dotenv import load_dotenv
from google import genai
from PIL import Image
from itsdangerous import BadSignature, SignatureExpired, URLSafeTimedSerializer
from werkzeug.security import (
    check_password_hash,
    generate_password_hash,
)


# =========================================================
# Environment
# =========================================================

BACKEND_DIR = Path(__file__).resolve().parent
load_dotenv(BACKEND_DIR / ".env")


# =========================================================
# Flask
# =========================================================

app = Flask(__name__)

CORS(app)


# =========================================================
# Gemini AI
# =========================================================

api_key = os.getenv("GEMINI_API_KEY")

if not api_key:
    raise ValueError(
        "GEMINI_API_KEY is missing from .env"
    )

client = genai.Client(
    api_key=api_key
)


# =========================================================
# Authentication / Authorization Configuration
# =========================================================

APP_SECRET_KEY = os.getenv("APP_SECRET_KEY", "").strip()
if not APP_SECRET_KEY:
    raise ValueError(
        "APP_SECRET_KEY is missing from backend/.env. "
        "A stable key is required so login tokens remain valid after server restarts."
    )

AUTH_TOKEN_MAX_AGE_SECONDS = int(
    os.getenv("AUTH_TOKEN_MAX_AGE_SECONDS", "604800")
)

_auth_serializer = URLSafeTimedSerializer(
    APP_SECRET_KEY,
    salt="makkah-tura-auth",
)


def _create_auth_token(user_id):
    return _auth_serializer.dumps({"user_id": int(user_id)})


def _read_auth_user(optional=False):
    """
    يقرأ المستخدم الحالي من Authorization: Bearer <token>.

    - في المسارات المحمية: أي Token مفقود/منتهي/غير صالح يعيد 401.
    - في المسارات العامة عند optional=True: إذا كانت الجلسة قديمة أو غير
      صالحة لا نفشل الطلب العام؛ نكمل كزائر بدون user_review.

    هذا مهم لصفحة تقييمات المكان: التقييمات العامة يجب أن تظهر حتى لو كانت
    جلسة المستخدم في المتصفح قديمة بعد إعادة تشغيل الـBackend.
    """
    header = request.headers.get("Authorization", "").strip()
    if not header:
        if optional:
            return None, None
        return None, (
            jsonify({"success": False, "error": "تسجيل الدخول مطلوب"}),
            401,
        )

    if not header.lower().startswith("bearer "):
        if optional:
            return None, None
        return None, (
            jsonify({"success": False, "error": "رمز الدخول غير صالح"}),
            401,
        )

    token = header.split(" ", 1)[1].strip()
    if not token:
        if optional:
            return None, None
        return None, (
            jsonify({"success": False, "error": "رمز الدخول غير صالح"}),
            401,
        )

    try:
        payload = _auth_serializer.loads(
            token,
            max_age=AUTH_TOKEN_MAX_AGE_SECONDS,
        )
        user_id = int(payload.get("user_id"))
    except (BadSignature, SignatureExpired, TypeError, ValueError):
        if optional:
            return None, None
        return None, (
            jsonify({"success": False, "error": "انتهت الجلسة أو رمز الدخول غير صالح"}),
            401,
        )

    connection = None
    cursor = None
    try:
        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)
        cursor.execute(
            """
            SELECT id, name, email, user_type, role, created_at
            FROM users
            WHERE id = %s
            LIMIT 1
            """,
            (user_id,),
        )
        user = cursor.fetchone()
        if not user:
            if optional:
                return None, None
            return None, (
                jsonify({"success": False, "error": "المستخدم غير موجود"}),
                401,
            )
        return user, None
    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


def _read_admin_user():
    user, error = _read_auth_user(optional=False)
    if error is not None:
        return None, error
    if str(user.get("role") or "user").lower() != "admin":
        return None, (
            jsonify({"success": False, "error": "غير مصرح لك بالدخول إلى لوحة الإدارة"}),
            403,
        )
    return user, None


# =========================================================
# Password Recovery Configuration
# =========================================================

RESET_CODE_EXPIRY_MINUTES = int(
    os.getenv(
        "RESET_CODE_EXPIRY_MINUTES",
        "10",
    )
)

RESET_CODE_MAX_ATTEMPTS = int(
    os.getenv(
        "RESET_CODE_MAX_ATTEMPTS",
        "5",
    )
)



# =========================================================
# SMTP Configuration
# =========================================================

SMTP_HOST = os.getenv(
    "SMTP_HOST",
    "",
)

SMTP_PORT = int(
    os.getenv(
        "SMTP_PORT",
        "587",
    )
)

SMTP_USERNAME = os.getenv(
    "SMTP_USERNAME",
    "",
)

SMTP_PASSWORD = os.getenv(
    "SMTP_PASSWORD",
    "",
)

SMTP_FROM = os.getenv(
    "SMTP_FROM",
    SMTP_USERNAME,
)

SMTP_USE_SSL = (
    os.getenv(
        "SMTP_USE_SSL",
        "false",
    ).lower()
    == "true"
)


# =========================================================
# Password Recovery Helpers
# =========================================================

def _hash_reset_value(value):
    return hashlib.sha256(
        value.encode("utf-8")
    ).hexdigest()


def _send_password_reset_email(
    to_email,
    code,
):
    message = EmailMessage()

    message["Subject"] = (
        "مكة تُرى - رمز استعادة كلمة المرور"
    )

    message["From"] = SMTP_FROM

    message["To"] = to_email

    message.set_content(
        f"""مرحبًا بك في مكة تُرى

طلب استعادة كلمة المرور لحسابك.

رمز التحقق الخاص بك:

{code}

الرمز مكوّن من 6 أرقام فقط.

صلاحية الرمز:
{RESET_CODE_EXPIRY_MINUTES} دقائق.

إذا لم تطلب استعادة كلمة المرور،
فتجاهل هذه الرسالة.

Makkah Tura
"""
    )

    # =====================================================
    # SMTP SSL
    # =====================================================

    if (
        SMTP_USE_SSL
        or SMTP_PORT == 465
    ):
        with smtplib.SMTP_SSL(
            SMTP_HOST,
            SMTP_PORT,
            timeout=20,
        ) as server:

            server.login(
                SMTP_USERNAME,
                SMTP_PASSWORD,
            )

            server.send_message(
                message
            )

    # =====================================================
    # SMTP STARTTLS
    # =====================================================

    else:
        with smtplib.SMTP(
            SMTP_HOST,
            SMTP_PORT,
            timeout=20,
        ) as server:

            server.ehlo()

            server.starttls()

            server.ehlo()

            server.login(
                SMTP_USERNAME,
                SMTP_PASSWORD,
            )

            server.send_message(
                message
            )


# =========================================================
# الصفحة الرئيسية
# =========================================================

@app.route("/")
def home():
    return "Makkah Tura Backend is running!"


# =========================================================
# التعرف على المعالم بالذكاء الاصطناعي
# =========================================================

@app.route(
    "/recognize",
    methods=["POST"],
)
def recognize_landmark():
    try:
        # -------------------------------------------------
        # التأكد من وجود الصورة
        # -------------------------------------------------

        if "image" not in request.files:
            return jsonify({
                "success": False,
                "error": "No image was provided",
            }), 400

        image_file = request.files["image"]

        image = Image.open(
            image_file.stream
        )

        # -------------------------------------------------
        # تعليمات Gemini
        # -------------------------------------------------

        prompt = """
أنت نظام ذكاء اصطناعي للتعرف على معالم مكة المكرمة.

حلل الصورة وحدد هل تظهر أحد المعالم التالية:

1. المسجد الحرام
2. غار حراء
3. جبل النور
4. جبل ثور
5. مسجد التنعيم
6. مسجد الجن
7. جبل أبي قبيس
8. مقبرة المعلاة
9. مسجد البيعة

أعد اسم المعلم فقط من القائمة السابقة.

إذا لم تكن الصورة لأحد المعالم السابقة، أعد:

غير معروف

لا تضف أي شرح أو كلمات إضافية.
"""

        # -------------------------------------------------
        # إرسال الصورة إلى Gemini
        # -------------------------------------------------

        response = client.models.generate_content(
            model="gemini-3.6-flash",
            contents=[
                prompt,
                image,
            ],
        )

        landmark = (
            response.text
            .strip()
        )

        # -------------------------------------------------
        # ربط النتيجة بقاعدة البيانات
        # -------------------------------------------------

        place_id = None

        place_data = None

        try:
            connection = get_db_connection()

            cursor = connection.cursor(
                dictionary=True
            )

            cursor.execute(
                """
                SELECT
                    id,
                    name,
                    name_en,
                    description,
                    description_en,
                    image,
                    category,
                    latitude,
                    longitude,
                    address,
                    address_en,
                    national_address,
                    national_address_en,
                    building_number,
                    district,
                    district_en,
                    city,
                    city_en,
                    postal_code,
                    additional_number,
                    historical_info,
                    historical_info_en,
                    rating,
                    review_count
                FROM places
                WHERE name = %s
                   OR name_en = %s
                LIMIT 1
                """,
                (
                    landmark,
                    landmark,
                ),
            )

            place_data = (
                cursor.fetchone()
            )

            if place_data:
                place_id = (
                    place_data["id"]
                )

                # الصور الإضافية للمعلم حتى تظهر أيضًا في نتيجة الخوارزمية.
                # إذا لم يُنشأ جدول الصور بعد، تبقى بقية بيانات المعلم متاحة.
                try:
                    cursor.execute(
                        """
                        SELECT
                            image
                        FROM place_images
                        WHERE place_id = %s
                        ORDER BY sort_order, id
                        """,
                        (place_id,),
                    )

                    gallery = cursor.fetchall()

                    place_data["images"] = [
                        item["image"]
                        for item in gallery
                        if item.get("image")
                    ]
                except Exception:
                    place_data["images"] = []

            cursor.close()

            connection.close()

        except Exception:
            place_id = None

            place_data = None

        # -------------------------------------------------
        # النتيجة
        # -------------------------------------------------

        return jsonify({
            "success": True,
            "landmark": landmark,
            "place_id": place_id,
            "place": place_data,
        })

    except Exception as e:
        return jsonify({
            "success": False,
            "error": str(e),
        }), 500


# =========================================================
# الشخصيات المرتبطة بالمعلم
# =========================================================

@app.route(
    "/places/<int:place_id>/people",
    methods=["GET"],
)
def get_place_people(place_id):
    connection = None
    cursor = None

    try:
        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)

        cursor.execute(
            """
            SELECT
                id,
                name_ar,
                name_en,
                role_ar,
                role_en,
                description_ar,
                description_en,
                source_name,
                source_url
            FROM place_people
            WHERE place_id = %s
            ORDER BY sort_order, id
            """,
            (place_id,),
        )

        people = cursor.fetchall()

        return jsonify({
            "success": True,
            "people": people,
        })

    except Exception as e:
        return jsonify({
            "success": False,
            "error": str(e),
        }), 500

    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


# =========================================================
# تسجيل مستخدم جديد
# =========================================================

@app.route(
    "/register",
    methods=["POST"],
)
def register():
    try:
        data = request.get_json()

        if not data:
            return jsonify({
                "success": False,
                "error": (
                    "No data was provided"
                ),
            }), 400

        name = (
            data
            .get("name", "")
            .strip()
        )

        email = (
            data
            .get("email", "")
            .strip()
            .lower()
        )

        password = (
            data
            .get("password", "")
            .strip()
        )

        # -------------------------------------------------
        # التحقق
        # -------------------------------------------------

        if not name:
            return jsonify({
                "success": False,
                "error": "الاسم مطلوب",
            }), 400

        if not email:
            return jsonify({
                "success": False,
                "error":
                    "البريد الإلكتروني مطلوب",
            }), 400

        if not password:
            return jsonify({
                "success": False,
                "error":
                    "كلمة المرور مطلوبة",
            }), 400

        if len(password) < 6:
            return jsonify({
                "success": False,
                "error":
                    "كلمة المرور يجب أن تكون 6 أحرف على الأقل",
            }), 400

        # -------------------------------------------------
        # الاتصال بقاعدة البيانات
        # -------------------------------------------------

        connection = get_db_connection()

        cursor = connection.cursor(
            dictionary=True
        )

        cursor.execute(
            """
            SELECT id
            FROM users
            WHERE email = %s
            """,
            (
                email,
            ),
        )

        existing_user = (
            cursor.fetchone()
        )

        if existing_user:
            cursor.close()

            connection.close()

            return jsonify({
                "success": False,
                "error":
                    "البريد الإلكتروني مستخدم بالفعل",
            }), 409

        # -------------------------------------------------
        # تشفير كلمة المرور
        # -------------------------------------------------

        password_hash = (
            generate_password_hash(
                password
            )
        )

        # -------------------------------------------------
        # حفظ المستخدم
        # -------------------------------------------------

        cursor.execute(
            """
            INSERT INTO users
            (
                name,
                email,
                password_hash,
                user_type
            )
            VALUES
            (
                %s,
                %s,
                %s,
                %s
            )
            """,
            (
                name,
                email,
                password_hash,
                "غير محدد",
            ),
        )

        connection.commit()

        user_id = (
            cursor.lastrowid
        )

        cursor.close()

        connection.close()

        return jsonify({
            "success": True,
            "message":
                "تم إنشاء الحساب بنجاح",
            "user": {
                "id": user_id,
                "name": name,
                "email": email,
                "role": "user",
            },
        }), 201

    except Exception as e:
        return jsonify({
            "success": False,
            "error": str(e),
        }), 500


# =========================================================
# تسجيل الدخول
# =========================================================

@app.route(
    "/login",
    methods=["POST"],
)
def login():
    try:
        data = request.get_json()

        if not data:
            return jsonify({
                "success": False,
                "error":
                    "No data was provided",
            }), 400

        email = (
            data
            .get("email", "")
            .strip()
            .lower()
        )

        password = (
            data
            .get("password", "")
            .strip()
        )

        if not email:
            return jsonify({
                "success": False,
                "error":
                    "البريد الإلكتروني مطلوب",
            }), 400

        if not password:
            return jsonify({
                "success": False,
                "error":
                    "كلمة المرور مطلوبة",
            }), 400

        connection = get_db_connection()

        cursor = connection.cursor(
            dictionary=True
        )

        cursor.execute(
            """
            SELECT
                id,
                name,
                email,
                password_hash,
                role,
                created_at
            FROM users
            WHERE email = %s
            """,
            (
                email,
            ),
        )

        user = cursor.fetchone()

        if not user:
            cursor.close()

            connection.close()

            return jsonify({
                "success": False,
                "error":
                    "البريد الإلكتروني أو كلمة المرور غير صحيحة",
            }), 401

        if not check_password_hash(
            user["password_hash"],
            password,
        ):
            cursor.close()

            connection.close()

            return jsonify({
                "success": False,
                "error":
                    "البريد الإلكتروني أو كلمة المرور غير صحيحة",
            }), 401

        cursor.close()

        connection.close()

        return jsonify({
            "success": True,
            "message":
                "تم تسجيل الدخول بنجاح",
            "token": _create_auth_token(user["id"]),
            "user": {
                "id": user["id"],
                "name": user["name"],
                "email": user["email"],
                "role": user.get("role") or "user",
            },
        }), 200

    except Exception as e:
        return jsonify({
            "success": False,
            "error": str(e),
        }), 500


# =========================================================
# طلب استعادة كلمة المرور
# =========================================================

@app.route(
    "/forgot-password",
    methods=["POST"],
)
def forgot_password():
    try:
        data = request.get_json() or {}

        email = (
            data
            .get("email", "")
            .strip()
            .lower()
        )

        if not email:
            return jsonify({
                "success": False,
                "error":
                    "البريد الإلكتروني مطلوب",
            }), 400

        connection = get_db_connection()

        cursor = connection.cursor(
            dictionary=True
        )

        cursor.execute(
            """
            SELECT id
            FROM users
            WHERE email = %s
            """,
            (
                email,
            ),
        )

        user = cursor.fetchone()

        # -------------------------------------------------
        # عدم كشف وجود الحساب
        # -------------------------------------------------

        if not user:
            cursor.close()

            connection.close()

            return jsonify({
                "success": True,
                "message":
                    "إذا كان البريد الإلكتروني مسجلًا، "
                    "فسيتم إرسال رمز التحقق إليه",
            }), 200

        # -------------------------------------------------
        # إنشاء رمز من 6 أرقام
        # -------------------------------------------------

        code = str(
            secrets.randbelow(900000)
            + 100000
        )

        code_hash = (
            _hash_reset_value(
                code
            )
        )

        expires_at = (
            datetime.datetime.utcnow()
            + datetime.timedelta(
                minutes=
                    RESET_CODE_EXPIRY_MINUTES
            )
        )

        # -------------------------------------------------
        # حذف الطلب السابق
        # -------------------------------------------------

        cursor.execute(
            """
            DELETE FROM password_resets
            WHERE user_id = %s
            """,
            (
                user["id"],
            ),
        )

        # -------------------------------------------------
        # إنشاء طلب جديد
        # -------------------------------------------------

        cursor.execute(
            """
            INSERT INTO password_resets
            (
                user_id,
                code_hash,
                expires_at,
                attempts,
                verified
            )
            VALUES
            (
                %s,
                %s,
                %s,
                0,
                0
            )
            """,
            (
                user["id"],
                code_hash,
                expires_at,
            ),
        )

        connection.commit()

        cursor.close()

        connection.close()

        # -------------------------------------------------
        # إرسال رمز التحقق بالبريد
        # -------------------------------------------------

        if (
            not SMTP_HOST
            or not SMTP_USERNAME
            or not SMTP_PASSWORD
            or not SMTP_FROM
        ):
            return jsonify({
                "success": False,
                "error":
                    "إعدادات SMTP غير موجودة في .env",
            }), 500

        _send_password_reset_email(
            email,
            code,
        )

        return jsonify({
            "success": True,
            "message":
                "تم إرسال رمز التحقق",
        }), 200

    except Exception as e:
        return jsonify({
            "success": False,
            "error": str(e),
        }), 500


# =========================================================
# التحقق من رمز الاستعادة
# =========================================================

@app.route(
    "/verify-reset-code",
    methods=["POST"],
)
def verify_reset_code():
    try:
        data = request.get_json() or {}

        email = (
            data
            .get("email", "")
            .strip()
            .lower()
        )

        code = (
            data
            .get("code", "")
            .strip()
        )

        if not email or not code:
            return jsonify({
                "success": False,
                "error":
                    "البريد الإلكتروني ورمز التحقق مطلوبان",
            }), 400

        connection = get_db_connection()

        cursor = connection.cursor(
            dictionary=True
        )

        cursor.execute(
            """
            SELECT
                pr.id,
                pr.code_hash,
                pr.expires_at,
                pr.attempts,
                pr.verified,
                u.id AS user_id
            FROM password_resets pr
            INNER JOIN users u
                ON u.id = pr.user_id
            WHERE u.email = %s
            ORDER BY pr.id DESC
            LIMIT 1
            """,
            (
                email,
            ),
        )

        reset = cursor.fetchone()

        if not reset:
            cursor.close()

            connection.close()

            return jsonify({
                "success": False,
                "error":
                    "لا يوجد طلب استعادة نشط",
            }), 400

        # -------------------------------------------------
        # انتهاء الصلاحية
        # -------------------------------------------------

        if (
            reset["expires_at"]
            < datetime.datetime.utcnow()
        ):
            cursor.close()

            connection.close()

            return jsonify({
                "success": False,
                "error":
                    "رمز التحقق منتهي الصلاحية",
            }), 410

        # -------------------------------------------------
        # المحاولات
        # -------------------------------------------------

        if (
            reset["attempts"]
            >= RESET_CODE_MAX_ATTEMPTS
        ):
            cursor.close()

            connection.close()

            return jsonify({
                "success": False,
                "error":
                    "تم تجاوز عدد المحاولات المسموح بها",
            }), 429

        # -------------------------------------------------
        # تم التحقق سابقًا
        # -------------------------------------------------

        if reset["verified"]:
            cursor.close()

            connection.close()

            return jsonify({
                "success": False,
                "error":
                    "تم التحقق من هذا الرمز مسبقًا",
            }), 400

        # -------------------------------------------------
        # مقارنة الرمز
        # -------------------------------------------------

        code_hash = (
            _hash_reset_value(
                code
            )
        )

        if not secrets.compare_digest(
            code_hash,
            reset["code_hash"],
        ):
            cursor.execute(
                """
                UPDATE password_resets
                SET attempts =
                    attempts + 1
                WHERE id = %s
                """,
                (
                    reset["id"],
                ),
            )

            connection.commit()

            cursor.close()

            connection.close()

            return jsonify({
                "success": False,
                "error":
                    "رمز التحقق غير صحيح",
            }), 400

        # -------------------------------------------------
        # إنشاء Reset Token
        # -------------------------------------------------

        reset_token = (
            secrets.token_urlsafe(32)
        )

        reset_token_hash = (
            _hash_reset_value(
                reset_token
            )
        )

        # -------------------------------------------------
        # حفظ حالة التحقق
        # -------------------------------------------------

        cursor.execute(
            """
            UPDATE password_resets
            SET
                verified = 1,
                verified_at = %s,
                reset_token_hash = %s
            WHERE id = %s
            """,
            (
                datetime.datetime.utcnow(),
                reset_token_hash,
                reset["id"],
            ),
        )

        connection.commit()

        cursor.close()

        connection.close()

        return jsonify({
            "success": True,
            "message":
                "تم التحقق من الرمز",
            "reset_token":
                reset_token,
        }), 200

    except Exception as e:
        return jsonify({
            "success": False,
            "error": str(e),
        }), 500


# =========================================================
# تعيين كلمة المرور الجديدة
# =========================================================

@app.route(
    "/reset-password",
    methods=["POST"],
)
def reset_password():
    try:
        data = request.get_json() or {}

        email = (
            data
            .get("email", "")
            .strip()
            .lower()
        )

        reset_token = (
            data
            .get("reset_token", "")
            .strip()
        )

        new_password = (
            data.get(
                "new_password",
                "",
            )
        )

        if (
            not email
            or not reset_token
            or not new_password
        ):
            return jsonify({
                "success": False,
                "error":
                    "جميع بيانات استعادة كلمة المرور مطلوبة",
            }), 400

        if len(new_password) < 6:
            return jsonify({
                "success": False,
                "error":
                    "كلمة المرور يجب أن تكون 6 أحرف على الأقل",
            }), 400

        connection = get_db_connection()

        cursor = connection.cursor(
            dictionary=True
        )

        cursor.execute(
            """
            SELECT
                pr.id,
                pr.expires_at,
                pr.reset_token_hash,
                pr.used_at,
                u.id AS user_id
            FROM password_resets pr
            INNER JOIN users u
                ON u.id = pr.user_id
            WHERE
                u.email = %s
                AND pr.verified = 1
            ORDER BY pr.id DESC
            LIMIT 1
            """,
            (
                email,
            ),
        )

        reset = cursor.fetchone()

        if not reset:
            cursor.close()

            connection.close()

            return jsonify({
                "success": False,
                "error":
                    "جلسة استعادة كلمة المرور غير صالحة",
            }), 400

        if reset["used_at"] is not None:
            cursor.close()

            connection.close()

            return jsonify({
                "success": False,
                "error":
                    "رمز الاستعادة مستخدم مسبقًا",
            }), 400

        if (
            reset["expires_at"]
            < datetime.datetime.utcnow()
        ):
            cursor.close()

            connection.close()

            return jsonify({
                "success": False,
                "error":
                    "انتهت صلاحية طلب استعادة كلمة المرور",
            }), 410

        if not reset["reset_token_hash"]:
            cursor.close()

            connection.close()

            return jsonify({
                "success": False,
                "error":
                    "جلسة الاستعادة غير مكتملة",
            }), 400

        if not secrets.compare_digest(
            _hash_reset_value(
                reset_token
            ),
            reset["reset_token_hash"],
        ):
            cursor.close()

            connection.close()

            return jsonify({
                "success": False,
                "error":
                    "رمز الاستعادة غير صالح",
            }), 400

        # -------------------------------------------------
        # تشفير كلمة المرور الجديدة
        # -------------------------------------------------

        password_hash = (
            generate_password_hash(
                new_password
            )
        )

        # -------------------------------------------------
        # تحديث كلمة المرور
        # -------------------------------------------------

        cursor.execute(
            """
            UPDATE users
            SET password_hash = %s
            WHERE id = %s
            """,
            (
                password_hash,
                reset["user_id"],
            ),
        )

        # -------------------------------------------------
        # إنهاء طلب الاستعادة
        # -------------------------------------------------

        cursor.execute(
            """
            UPDATE password_resets
            SET used_at = %s
            WHERE id = %s
            """,
            (
                datetime.datetime.utcnow(),
                reset["id"],
            ),
        )

        connection.commit()

        cursor.close()

        connection.close()

        return jsonify({
            "success": True,
            "message":
                "تم تغيير كلمة المرور بنجاح",
        }), 200

    except Exception as e:
        return jsonify({
            "success": False,
            "error": str(e),
        }), 500


# =========================================================
# تحديث بيانات المستخدم
# =========================================================

@app.route(
    "/users/<int:user_id>",
    methods=["PUT"],
)
def update_user(user_id):
    """تحديث الاسم/البريد، وتغيير كلمة المرور اختياريًا للحساب الحالي."""
    connection = None
    cursor = None

    try:
        auth_user, auth_error = _read_auth_user(optional=False)
        if auth_error is not None:
            return auth_error

        if int(auth_user["id"]) != int(user_id) and str(auth_user.get("role")) != "admin":
            return jsonify({
                "success": False,
                "error": "غير مصرح لك بتعديل هذا الحساب",
            }), 403

        data = request.get_json(silent=True) or {}
        if not data:
            return jsonify({
                "success": False,
                "error": "No data was provided",
            }), 400

        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)
        cursor.execute(
            """
            SELECT id, name, email, password_hash
            FROM users
            WHERE id = %s
            LIMIT 1
            """,
            (user_id,),
        )
        user = cursor.fetchone()
        if not user:
            return jsonify({"success": False, "error": "المستخدم غير موجود"}), 404

        name = data.get("name")
        email = data.get("email")
        current_password = str(data.get("current_password") or "")
        new_password = str(data.get("new_password") or "")

        updated_name = (
            name.strip()
            if isinstance(name, str) and name.strip()
            else user["name"]
        )
        updated_email = (
            email.strip().lower()
            if isinstance(email, str) and email.strip()
            else user["email"]
        )

        if not updated_name:
            return jsonify({"success": False, "error": "الاسم مطلوب"}), 400
        if not updated_email:
            return jsonify({"success": False, "error": "البريد الإلكتروني مطلوب"}), 400

        cursor.execute(
            """
            SELECT id
            FROM users
            WHERE email = %s AND id != %s
            LIMIT 1
            """,
            (updated_email, user_id),
        )
        if cursor.fetchone():
            return jsonify({
                "success": False,
                "error": "البريد الإلكتروني مستخدم بالفعل",
            }), 409

        password_changed = False
        updated_password_hash = user.get("password_hash")

        if new_password:
            if len(new_password) < 6:
                return jsonify({
                    "success": False,
                    "error": "كلمة المرور الجديدة يجب أن تكون 6 أحرف على الأقل",
                }), 400

            if not current_password:
                return jsonify({
                    "success": False,
                    "error": "أدخل كلمة المرور الحالية لتغيير كلمة المرور",
                }), 400

            if not updated_password_hash or not check_password_hash(
                updated_password_hash,
                current_password,
            ):
                return jsonify({
                    "success": False,
                    "error": "كلمة المرور الحالية غير صحيحة",
                }), 401

            if check_password_hash(updated_password_hash, new_password):
                return jsonify({
                    "success": False,
                    "error": "كلمة المرور الجديدة يجب أن تختلف عن الحالية",
                }), 400

            updated_password_hash = generate_password_hash(new_password)
            password_changed = True

        cursor.execute(
            """
            UPDATE users
            SET name = %s,
                email = %s,
                password_hash = %s
            WHERE id = %s
            """,
            (
                updated_name,
                updated_email,
                updated_password_hash,
                user_id,
            ),
        )
        connection.commit()

        return jsonify({
            "success": True,
            "message": (
                "تم تحديث بيانات الحساب وكلمة المرور بنجاح"
                if password_changed
                else "تم تحديث بيانات المستخدم بنجاح"
            ),
            "password_changed": password_changed,
            "user": {
                "id": user_id,
                "name": updated_name,
                "email": updated_email,
                "role": auth_user.get("role") or "user",
            },
        }), 200

    except Exception as e:
        if connection is not None:
            connection.rollback()
        return jsonify({"success": False, "error": str(e)}), 500

    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


# =========================================================
# جلب المعالم من MySQL
# =========================================================

@app.route(
    "/places",
    methods=["GET"],
)
def get_places():
    try:
        connection = get_db_connection()

        cursor = connection.cursor(
            dictionary=True
        )

        cursor.execute(
            """
            SELECT
                p.id,
                p.name,
                p.name_en,
                p.description,
                p.description_en,
                p.image,
                p.category,
                p.latitude,
                p.longitude,
                p.address,
                p.address_en,
                p.national_address,
                p.national_address_en,
                p.building_number,
                p.district,
                p.district_en,
                p.city,
                p.city_en,
                p.postal_code,
                p.additional_number,
                p.historical_info,
                p.historical_info_en,
                COALESCE(r.average_rating, 0) AS rating,
                COALESCE(r.total_reviews, 0) AS review_count
            FROM places p
            LEFT JOIN (
                SELECT
                    place_id,
                    ROUND(AVG(rating), 2) AS average_rating,
                    COUNT(*) AS total_reviews
                FROM place_reviews
                GROUP BY place_id
            ) r ON r.place_id = p.id
            ORDER BY p.id
            """
        )

        places = cursor.fetchall()

        # -------------------------------------------------
        # الصور المتعددة
        # -------------------------------------------------

        for place in places:
            try:
                cursor.execute(
                    """
                    SELECT
                        image
                    FROM place_images
                    WHERE place_id = %s
                    ORDER BY sort_order, id
                    """,
                    (place["id"],),
                )

                gallery = cursor.fetchall()

                place["images"] = [
                    item["image"]
                    for item in gallery
                    if item.get("image")
                ]
            except Exception:
                # عدم وجود جدول الصور لا يمنع تحميل قائمة المعالم.
                place["images"] = []

            if not place["images"] and place.get("image"):
                place["images"] = [place["image"]]

        cursor.close()

        connection.close()

        return jsonify({
            "success": True,
            "places": places,
        })

    except Exception as e:
        return jsonify({
            "success": False,
            "error": str(e),
        }), 500


# =========================================================
# تقييمات المعالم
# =========================================================

def _refresh_place_rating(cursor, place_id):
    cursor.execute(
        """
        SELECT
            COALESCE(ROUND(AVG(rating), 2), 0) AS average_rating,
            COUNT(*) AS total_reviews
        FROM place_reviews
        WHERE place_id = %s
        """,
        (place_id,),
    )
    summary = cursor.fetchone() or {}
    average_rating = float(summary.get("average_rating") or 0)
    total_reviews = int(summary.get("total_reviews") or 0)

    cursor.execute(
        """
        UPDATE places
        SET rating = %s, review_count = %s
        WHERE id = %s
        """,
        (average_rating, total_reviews, place_id),
    )
    return average_rating, total_reviews


def _serialize_review_row(row):
    """تهيئة سجل التقييم ليكون آمنًا للإرسال بصيغة JSON."""
    if not row:
        return None

    item = dict(row)
    item["rating"] = float(item.get("rating") or 0)

    created_at = item.get("created_at")
    if isinstance(created_at, datetime.datetime):
        item["created_at"] = created_at.isoformat(sep=" ", timespec="seconds")
    elif isinstance(created_at, datetime.date):
        item["created_at"] = created_at.isoformat()
    elif created_at is None:
        item["created_at"] = ""
    else:
        item["created_at"] = str(created_at)

    return item


def _fetch_place_reviews_payload(cursor, place_id, current_user_id=None):
    # وجود المعلم أولًا.
    cursor.execute(
        "SELECT id FROM places WHERE id = %s LIMIT 1",
        (place_id,),
    )
    if not cursor.fetchone():
        return None

    # جدول place_reviews هو مصدر الحقيقة. لا نعتمد على القيم المخزنة سابقًا
    # في places حتى لا يظهر عدد/متوسط قديم بينما قائمة التقييمات مختلفة.
    cursor.execute(
        """
        SELECT
            COALESCE(ROUND(AVG(rating), 2), 0) AS average_rating,
            COUNT(*) AS total_reviews
        FROM place_reviews
        WHERE place_id = %s
        """,
        (place_id,),
    )
    summary = cursor.fetchone() or {}
    average_rating = float(summary.get("average_rating") or 0)
    total_reviews = int(summary.get("total_reviews") or 0)

    # نحافظ على الحقول المجمعة داخل places متزامنة لأنها مفيدة لقوائم الإدارة
    # وأي أجزاء قديمة من المشروع، لكنها ليست المصدر الأساسي للتقييمات.
    cursor.execute(
        """
        UPDATE places
        SET rating = %s, review_count = %s
        WHERE id = %s
        """,
        (average_rating, total_reviews, place_id),
    )

    cursor.execute(
        """
        SELECT
            pr.id,
            pr.user_id,
            COALESCE(u.name, 'مستخدم') AS user_name,
            pr.rating,
            pr.comment,
            pr.created_at
        FROM place_reviews pr
        LEFT JOIN users u ON u.id = pr.user_id
        WHERE pr.place_id = %s
        ORDER BY pr.created_at DESC, pr.id DESC
        LIMIT 50
        """,
        (place_id,),
    )
    reviews = [_serialize_review_row(row) for row in cursor.fetchall()]

    user_review = None
    if current_user_id is not None:
        cursor.execute(
            """
            SELECT
                pr.id,
                pr.user_id,
                COALESCE(u.name, 'مستخدم') AS user_name,
                pr.rating,
                pr.comment,
                pr.created_at
            FROM place_reviews pr
            LEFT JOIN users u ON u.id = pr.user_id
            WHERE pr.place_id = %s AND pr.user_id = %s
            LIMIT 1
            """,
            (place_id, current_user_id),
        )
        user_review = _serialize_review_row(cursor.fetchone())

    return {
        "success": True,
        "rating": average_rating,
        "review_count": total_reviews,
        "user_review": user_review,
        "reviews": reviews,
    }


def _fetch_user_reviews(cursor, user_id):
    cursor.execute(
        """
        SELECT
            pr.id,
            pr.place_id,
            p.name AS place_name,
            p.name_en AS place_name_en,
            p.image AS place_image,
            p.category AS place_category,
            pr.rating,
            pr.comment,
            pr.created_at
        FROM place_reviews pr
        INNER JOIN places p ON p.id = pr.place_id
        WHERE pr.user_id = %s
        ORDER BY pr.created_at DESC, pr.id DESC
        """,
        (user_id,),
    )
    return [_serialize_review_row(row) for row in cursor.fetchall()]


@app.route(
    "/places/<int:place_id>/reviews",
    methods=["GET"],
)
def get_place_reviews(place_id):
    connection = None
    cursor = None

    try:
        # عرض تقييمات المكان عام. وإذا كانت الجلسة صالحة نعيد تقييم المستخدم أيضًا.
        auth_user, _ = _read_auth_user(optional=True)

        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)
        payload = _fetch_place_reviews_payload(
            cursor,
            place_id,
            auth_user["id"] if auth_user else None,
        )

        if payload is None:
            return jsonify({"success": False, "error": "المعلم غير موجود"}), 404

        return jsonify(payload), 200

    except Exception as e:
        return jsonify({"success": False, "error": str(e)}), 500

    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


@app.route(
    "/places/<int:place_id>/reviews",
    methods=["POST"],
)
def save_place_review(place_id):
    connection = None
    cursor = None

    try:
        auth_user, auth_error = _read_auth_user(optional=False)
        if auth_error is not None:
            return auth_error

        data = request.get_json(silent=True) or {}
        try:
            rating_value = float(data.get("rating"))
        except (TypeError, ValueError):
            return jsonify({"success": False, "error": "بيانات التقييم غير صحيحة"}), 400

        comment = str(data.get("comment") or "").strip()

        if rating_value < 1 or rating_value > 5:
            return jsonify({"success": False, "error": "التقييم يجب أن يكون من 1 إلى 5"}), 400

        if len(comment) > 1000:
            return jsonify({"success": False, "error": "التعليق طويل جدًا"}), 400

        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)

        cursor.execute("SELECT id FROM places WHERE id = %s LIMIT 1", (place_id,))
        if not cursor.fetchone():
            return jsonify({"success": False, "error": "المعلم غير موجود"}), 404

        user_id = int(auth_user["id"])

        # لكل مستخدم تقييم واحد فقط لكل معلم. إعادة التقييم تعدّل نفس السجل.
        cursor.execute(
            """
            INSERT INTO place_reviews (user_id, place_id, rating, comment)
            VALUES (%s, %s, %s, %s)
            ON DUPLICATE KEY UPDATE
                rating = VALUES(rating),
                comment = VALUES(comment),
                created_at = CURRENT_TIMESTAMP
            """,
            (user_id, place_id, rating_value, comment or None),
        )

        _refresh_place_rating(cursor, place_id)

        # نعيد نفس بيانات القسم مباشرة في استجابة الحفظ.
        # بهذا لا يعتمد نجاح الحفظ على طلب GET ثانٍ من Flutter.
        payload = _fetch_place_reviews_payload(cursor, place_id, user_id)
        connection.commit()

        payload["message"] = "تم حفظ تقييمك بنجاح"
        return jsonify(payload), 200

    except Exception as e:
        if connection is not None:
            connection.rollback()
        return jsonify({"success": False, "error": str(e)}), 500

    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


@app.route(
    "/me/reviews",
    methods=["GET"],
)
def get_my_reviews():
    connection = None
    cursor = None

    try:
        auth_user, auth_error = _read_auth_user(optional=False)
        if auth_error is not None:
            return auth_error

        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)
        reviews = _fetch_user_reviews(cursor, int(auth_user["id"]))

        return jsonify({
            "success": True,
            "user_id": int(auth_user["id"]),
            "reviews": reviews,
        }), 200

    except Exception as e:
        return jsonify({"success": False, "error": str(e)}), 500

    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


@app.route(
    "/users/<int:user_id>/reviews",
    methods=["GET"],
)
def get_user_reviews(user_id):
    """مسار صريح لتقييمات الحساب، مع منع قراءة تقييمات حساب آخر."""
    connection = None
    cursor = None

    try:
        auth_user, auth_error = _read_auth_user(optional=False)
        if auth_error is not None:
            return auth_error

        if int(auth_user["id"]) != int(user_id) and str(auth_user.get("role")) != "admin":
            return jsonify({"success": False, "error": "غير مصرح لك بعرض تقييمات هذا الحساب"}), 403

        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)
        reviews = _fetch_user_reviews(cursor, user_id)

        return jsonify({
            "success": True,
            "user_id": int(user_id),
            "reviews": reviews,
        }), 200

    except Exception as e:
        return jsonify({"success": False, "error": str(e)}), 500

    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


# =========================================================
# المفضلة - مرتبطة بالمستخدم وقاعدة البيانات
# =========================================================

@app.route(
    "/users/<int:user_id>/favorites",
    methods=["GET"],
)
def get_user_favorites(user_id):
    connection = None
    cursor = None

    try:
        auth_user, auth_error = _read_auth_user(optional=False)
        if auth_error is not None:
            return auth_error
        if int(auth_user["id"]) != int(user_id) and str(auth_user.get("role")) != "admin":
            return jsonify({"success": False, "error": "غير مصرح لك بعرض هذه المفضلة"}), 403

        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)
        cursor.execute(
            """
            SELECT place_id
            FROM favorites
            WHERE user_id = %s
            ORDER BY created_at DESC, id DESC
            """,
            (user_id,),
        )
        favorites = cursor.fetchall()
        return jsonify({
            "success": True,
            "favorite_ids": [item["place_id"] for item in favorites],
        }), 200

    except Exception as e:
        return jsonify({"success": False, "error": str(e)}), 500

    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


@app.route(
    "/users/<int:user_id>/favorites/<int:place_id>",
    methods=["POST"],
)
def add_user_favorite(user_id, place_id):
    connection = None
    cursor = None

    try:
        auth_user, auth_error = _read_auth_user(optional=False)
        if auth_error is not None:
            return auth_error
        if int(auth_user["id"]) != int(user_id) and str(auth_user.get("role")) != "admin":
            return jsonify({"success": False, "error": "غير مصرح لك بتعديل هذه المفضلة"}), 403

        connection = get_db_connection()
        cursor = connection.cursor()
        cursor.execute(
            """
            INSERT IGNORE INTO favorites (user_id, place_id)
            VALUES (%s, %s)
            """,
            (user_id, place_id),
        )
        connection.commit()
        return jsonify({"success": True, "message": "تمت إضافة المعلم إلى المفضلة"}), 200

    except Exception as e:
        if connection is not None:
            connection.rollback()
        return jsonify({"success": False, "error": str(e)}), 500

    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


@app.route(
    "/users/<int:user_id>/favorites/<int:place_id>",
    methods=["DELETE"],
)
def remove_user_favorite(user_id, place_id):
    connection = None
    cursor = None

    try:
        auth_user, auth_error = _read_auth_user(optional=False)
        if auth_error is not None:
            return auth_error
        if int(auth_user["id"]) != int(user_id) and str(auth_user.get("role")) != "admin":
            return jsonify({"success": False, "error": "غير مصرح لك بتعديل هذه المفضلة"}), 403

        connection = get_db_connection()
        cursor = connection.cursor()
        cursor.execute(
            """
            DELETE FROM favorites
            WHERE user_id = %s AND place_id = %s
            """,
            (user_id, place_id),
        )
        connection.commit()
        return jsonify({"success": True, "message": "تمت إزالة المعلم من المفضلة"}), 200

    except Exception as e:
        if connection is not None:
            connection.rollback()
        return jsonify({"success": False, "error": str(e)}), 500

    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


# =========================================================
# لوحة الإدارة - جميع المسارات محمية بصلاحية admin
# =========================================================

def _admin_place_payload(data, existing=None):
    existing = existing or {}

    def text_value(key, required=False):
        raw = data.get(key, existing.get(key, ""))
        value = "" if raw is None else str(raw).strip()
        if required and not value:
            raise ValueError(f"{key} is required")
        return value

    def decimal_value(key):
        raw = data.get(key, existing.get(key))
        if raw in (None, ""):
            return None
        return float(raw)

    return {
        "name": text_value("name", required=True),
        "name_en": text_value("name_en"),
        "description": text_value("description", required=True),
        "description_en": text_value("description_en"),
        "image": text_value("image"),
        "category": text_value("category", required=True),
        "latitude": decimal_value("latitude"),
        "longitude": decimal_value("longitude"),
        "address": text_value("address"),
        "address_en": text_value("address_en"),
        "national_address": text_value("national_address"),
        "national_address_en": text_value("national_address_en"),
        "building_number": text_value("building_number"),
        "district": text_value("district"),
        "district_en": text_value("district_en"),
        "city": text_value("city"),
        "city_en": text_value("city_en"),
        "postal_code": text_value("postal_code"),
        "additional_number": text_value("additional_number"),
        "historical_info": text_value("historical_info"),
        "historical_info_en": text_value("historical_info_en"),
    }


@app.route("/admin/dashboard", methods=["GET"])
def admin_dashboard():
    admin_user, auth_error = _read_admin_user()
    if auth_error is not None:
        return auth_error

    connection = None
    cursor = None
    try:
        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)

        counts = {}
        for key, table in (
            ("users", "users"),
            ("places", "places"),
            ("reviews", "place_reviews"),
            ("favorites", "favorites"),
            ("heritage_items", "heritage_items"),
        ):
            cursor.execute(f"SELECT COUNT(*) AS total FROM {table}")
            counts[key] = int((cursor.fetchone() or {}).get("total") or 0)

        cursor.execute(
            """
            SELECT COALESCE(ROUND(AVG(rating), 2), 0) AS average_rating
            FROM place_reviews
            """
        )
        average_rating = float((cursor.fetchone() or {}).get("average_rating") or 0)

        cursor.execute(
            """
            SELECT
                pr.id,
                pr.rating,
                pr.comment,
                u.name AS user_name,
                p.name AS place_name,
                p.name_en AS place_name_en,
                DATE_FORMAT(pr.created_at, '%%Y-%%m-%%d %%H:%%i:%%s') AS created_at
            FROM place_reviews pr
            INNER JOIN users u ON u.id = pr.user_id
            INNER JOIN places p ON p.id = pr.place_id
            ORDER BY pr.created_at DESC, pr.id DESC
            LIMIT 5
            """
        )
        recent_reviews = cursor.fetchall()
        for item in recent_reviews:
            item["rating"] = float(item.get("rating") or 0)

        return jsonify({
            "success": True,
            "admin": {
                "id": admin_user["id"],
                "name": admin_user["name"],
                "email": admin_user["email"],
            },
            "stats": {
                **counts,
                "average_rating": average_rating,
            },
            "recent_reviews": recent_reviews,
        }), 200
    except Exception as e:
        return jsonify({"success": False, "error": str(e)}), 500
    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


@app.route("/admin/users", methods=["GET"])
def admin_users():
    admin_user, auth_error = _read_admin_user()
    if auth_error is not None:
        return auth_error

    connection = None
    cursor = None
    try:
        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)
        cursor.execute(
            """
            SELECT
                u.id,
                u.name,
                u.email,
                u.user_type,
                u.role,
                DATE_FORMAT(u.created_at, '%%Y-%%m-%%d %%H:%%i:%%s') AS created_at,
                COUNT(DISTINCT pr.id) AS review_count,
                COUNT(DISTINCT f.id) AS favorite_count
            FROM users u
            LEFT JOIN place_reviews pr ON pr.user_id = u.id
            LEFT JOIN favorites f ON f.user_id = u.id
            GROUP BY u.id, u.name, u.email, u.user_type, u.role, u.created_at
            ORDER BY u.id
            """
        )
        return jsonify({"success": True, "users": cursor.fetchall()}), 200
    except Exception as e:
        return jsonify({"success": False, "error": str(e)}), 500
    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


@app.route("/admin/users/<int:user_id>/role", methods=["PATCH"])
def admin_update_user_role(user_id):
    admin_user, auth_error = _read_admin_user()
    if auth_error is not None:
        return auth_error

    data = request.get_json(silent=True) or {}
    new_role = str(data.get("role") or "").strip().lower()
    if new_role not in ("user", "admin"):
        return jsonify({"success": False, "error": "صلاحية المستخدم غير صحيحة"}), 400

    if int(admin_user["id"]) == int(user_id) and new_role != "admin":
        return jsonify({
            "success": False,
            "error": "لا يمكن للمدير إزالة صلاحية الإدارة عن حسابه الحالي",
        }), 400

    connection = None
    cursor = None
    try:
        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)
        cursor.execute("SELECT id FROM users WHERE id = %s LIMIT 1", (user_id,))
        if not cursor.fetchone():
            return jsonify({"success": False, "error": "المستخدم غير موجود"}), 404

        cursor.execute(
            "UPDATE users SET role = %s WHERE id = %s",
            (new_role, user_id),
        )
        connection.commit()
        return jsonify({"success": True, "role": new_role}), 200
    except Exception as e:
        if connection is not None:
            connection.rollback()
        return jsonify({"success": False, "error": str(e)}), 500
    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


@app.route("/admin/places", methods=["GET"])
def admin_places():
    admin_user, auth_error = _read_admin_user()
    if auth_error is not None:
        return auth_error
    # نفس بيانات القائمة العامة، لكن المسار محمي ويُستخدم في لوحة الإدارة.
    return get_places()


@app.route("/admin/places", methods=["POST"])
def admin_create_place():
    admin_user, auth_error = _read_admin_user()
    if auth_error is not None:
        return auth_error

    data = request.get_json(silent=True) or {}
    try:
        payload = _admin_place_payload(data)
    except (TypeError, ValueError) as e:
        return jsonify({"success": False, "error": str(e)}), 400

    connection = None
    cursor = None
    try:
        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)
        cursor.execute(
            """
            INSERT INTO places (
                name, name_en, description, description_en, image, category,
                latitude, longitude, address, address_en,
                national_address, national_address_en, building_number,
                district, district_en, city, city_en, postal_code,
                additional_number, historical_info, historical_info_en
            )
            VALUES (
                %(name)s, %(name_en)s, %(description)s, %(description_en)s,
                %(image)s, %(category)s, %(latitude)s, %(longitude)s,
                %(address)s, %(address_en)s, %(national_address)s,
                %(national_address_en)s, %(building_number)s, %(district)s,
                %(district_en)s, %(city)s, %(city_en)s, %(postal_code)s,
                %(additional_number)s, %(historical_info)s, %(historical_info_en)s
            )
            """,
            payload,
        )
        connection.commit()
        return jsonify({
            "success": True,
            "place_id": int(cursor.lastrowid),
        }), 201
    except Exception as e:
        if connection is not None:
            connection.rollback()
        return jsonify({"success": False, "error": str(e)}), 500
    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


@app.route("/admin/places/<int:place_id>", methods=["PUT"])
def admin_update_place(place_id):
    admin_user, auth_error = _read_admin_user()
    if auth_error is not None:
        return auth_error

    connection = None
    cursor = None
    try:
        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)
        cursor.execute("SELECT * FROM places WHERE id = %s LIMIT 1", (place_id,))
        existing = cursor.fetchone()
        if not existing:
            return jsonify({"success": False, "error": "المعلم غير موجود"}), 404

        data = request.get_json(silent=True) or {}
        payload = _admin_place_payload(data, existing)
        payload["id"] = place_id
        cursor.execute(
            """
            UPDATE places SET
                name = %(name)s,
                name_en = %(name_en)s,
                description = %(description)s,
                description_en = %(description_en)s,
                image = %(image)s,
                category = %(category)s,
                latitude = %(latitude)s,
                longitude = %(longitude)s,
                address = %(address)s,
                address_en = %(address_en)s,
                national_address = %(national_address)s,
                national_address_en = %(national_address_en)s,
                building_number = %(building_number)s,
                district = %(district)s,
                district_en = %(district_en)s,
                city = %(city)s,
                city_en = %(city_en)s,
                postal_code = %(postal_code)s,
                additional_number = %(additional_number)s,
                historical_info = %(historical_info)s,
                historical_info_en = %(historical_info_en)s
            WHERE id = %(id)s
            """,
            payload,
        )
        connection.commit()
        return jsonify({"success": True}), 200
    except (TypeError, ValueError) as e:
        if connection is not None:
            connection.rollback()
        return jsonify({"success": False, "error": str(e)}), 400
    except Exception as e:
        if connection is not None:
            connection.rollback()
        return jsonify({"success": False, "error": str(e)}), 500
    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


@app.route("/admin/places/<int:place_id>", methods=["DELETE"])
def admin_delete_place(place_id):
    admin_user, auth_error = _read_admin_user()
    if auth_error is not None:
        return auth_error

    connection = None
    cursor = None
    try:
        connection = get_db_connection()
        cursor = connection.cursor()
        cursor.execute("DELETE FROM places WHERE id = %s", (place_id,))
        if cursor.rowcount == 0:
            return jsonify({"success": False, "error": "المعلم غير موجود"}), 404
        connection.commit()
        return jsonify({"success": True}), 200
    except Exception as e:
        if connection is not None:
            connection.rollback()
        return jsonify({"success": False, "error": str(e)}), 500
    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


@app.route("/admin/reviews", methods=["GET"])
def admin_reviews():
    admin_user, auth_error = _read_admin_user()
    if auth_error is not None:
        return auth_error

    connection = None
    cursor = None
    try:
        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)
        cursor.execute(
            """
            SELECT
                pr.id,
                pr.user_id,
                pr.place_id,
                u.name AS user_name,
                u.email AS user_email,
                p.name AS place_name,
                p.name_en AS place_name_en,
                pr.rating,
                pr.comment,
                DATE_FORMAT(pr.created_at, '%%Y-%%m-%%d %%H:%%i:%%s') AS created_at
            FROM place_reviews pr
            INNER JOIN users u ON u.id = pr.user_id
            INNER JOIN places p ON p.id = pr.place_id
            ORDER BY pr.created_at DESC, pr.id DESC
            """
        )
        reviews = cursor.fetchall()
        for item in reviews:
            item["rating"] = float(item.get("rating") or 0)
        return jsonify({"success": True, "reviews": reviews}), 200
    except Exception as e:
        return jsonify({"success": False, "error": str(e)}), 500
    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


@app.route("/admin/reviews/<int:review_id>", methods=["DELETE"])
def admin_delete_review(review_id):
    admin_user, auth_error = _read_admin_user()
    if auth_error is not None:
        return auth_error

    connection = None
    cursor = None
    try:
        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)
        cursor.execute(
            "SELECT id, place_id FROM place_reviews WHERE id = %s LIMIT 1",
            (review_id,),
        )
        review = cursor.fetchone()
        if not review:
            return jsonify({"success": False, "error": "التقييم غير موجود"}), 404

        cursor.execute("DELETE FROM place_reviews WHERE id = %s", (review_id,))
        average_rating, total_reviews = _refresh_place_rating(
            cursor,
            review["place_id"],
        )
        connection.commit()
        return jsonify({
            "success": True,
            "rating": average_rating,
            "review_count": total_reviews,
        }), 200
    except Exception as e:
        if connection is not None:
            connection.rollback()
        return jsonify({"success": False, "error": str(e)}), 500
    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


# =========================================================
# التراث والحرف
# =========================================================

@app.route(
    "/heritage",
    methods=["GET"],
)
def get_heritage():
    try:
        connection = get_db_connection()

        cursor = connection.cursor(
            dictionary=True
        )

        # -------------------------------------------------
        # التصنيفات
        # -------------------------------------------------

        cursor.execute(
            """
            SELECT
                id,
                name_ar,
                name_en,
                description_ar,
                description_en,
                icon
            FROM heritage_categories
            ORDER BY sort_order, id
            """
        )

        categories = (
            cursor.fetchall()
        )

        # -------------------------------------------------
        # العناصر التراثية
        # -------------------------------------------------

        cursor.execute(
            """
            SELECT
                id,
                category_id,
                title_ar,
                title_en,
                subtitle_ar,
                subtitle_en,
                description_ar,
                description_en,
                materials_ar,
                materials_en,
                tools_ar,
                tools_en,
                steps_ar,
                steps_en,
                image,
                source_name,
                source_url
            FROM heritage_items
            ORDER BY sort_order, id
            """
        )

        items = cursor.fetchall()

        cursor.close()

        connection.close()

        return jsonify({
            "success": True,
            "categories": categories,
            "items": items,
        })

    except Exception as e:
        return jsonify({
            "success": False,
            "error": str(e),
        }), 500


# =========================================================
# تفاصيل عنصر تراثي
# =========================================================

@app.route(
    "/heritage/<int:heritage_id>",
    methods=["GET"],
)
def get_heritage_item(
    heritage_id,
):
    try:
        connection = get_db_connection()

        cursor = connection.cursor(
            dictionary=True
        )

        cursor.execute(
            """
            SELECT
                id,
                category_id,
                title_ar,
                title_en,
                subtitle_ar,
                subtitle_en,
                description_ar,
                description_en,
                materials_ar,
                materials_en,
                tools_ar,
                tools_en,
                steps_ar,
                steps_en,
                image,
                source_name,
                source_url
            FROM heritage_items
            WHERE id = %s
            LIMIT 1
            """,
            (
                heritage_id,
            ),
        )

        item = cursor.fetchone()

        cursor.close()

        connection.close()

        if not item:
            return jsonify({
                "success": False,
                "error":
                    "العنصر التراثي غير موجود",
            }), 404

        return jsonify({
            "success": True,
            "item": item,
        }), 200

    except Exception as e:
        return jsonify({
            "success": False,
            "error": str(e),
        }), 500


# =========================================================
# تشغيل السيرفر
# =========================================================

if __name__ == "__main__":
    app.run(
        host="0.0.0.0",
        port=5000,
        debug=False,
    )