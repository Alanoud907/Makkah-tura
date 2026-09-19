import os

from database import get_db_connection
from flask import Flask, jsonify, request
from flask_cors import CORS
from dotenv import load_dotenv
from google import genai
from PIL import Image
from werkzeug.security import check_password_hash, generate_password_hash

load_dotenv()

app = Flask(__name__)
CORS(app)


# =========================================
# Gemini AI
# =========================================

api_key = os.getenv("GEMINI_API_KEY")

if not api_key:
    raise ValueError("GEMINI_API_KEY is missing from .env")

client = genai.Client(api_key=api_key)


# =========================================
# الصفحة الرئيسية
# =========================================

@app.route("/")
def home():
    return "Makkah Tura Backend is running!"


# =========================================
# اختبار Gemini
# =========================================

@app.route("/test-gemini")
def test_gemini():
    try:
        response = client.models.generate_content(
            model="gemini-3.6-flash",
            contents="Reply with exactly: Gemini connection successful"
        )

        return jsonify({
            "success": True,
            "response": response.text
        })

    except Exception as e:
        return jsonify({
            "success": False,
            "error": str(e)
        }), 500


# =========================================
# التعرف على المعالم بالذكاء الاصطناعي
# =========================================

@app.route("/recognize", methods=["POST"])
def recognize_landmark():
    try:
        if "image" not in request.files:
            return jsonify({
                "success": False,
                "error": "No image was provided"
            }), 400

        image_file = request.files["image"]

        image = Image.open(image_file.stream)

        prompt = """
أنت نظام ذكاء اصطناعي للتعرف على معالم مكة المكرمة.

حلل الصورة وحدد هل تظهر أحد المعالم التالية:

1. المسجد الحرام
2. غار حراء
3. جبل النور
4. جبل ثور

أعد اسم المعلم فقط من القائمة السابقة.

إذا لم تكن الصورة لأحد هذه المعالم، أعد:
غير معروف

لا تضف أي شرح أو كلمات إضافية.
"""

        response = client.models.generate_content(
            model="gemini-3.6-flash",
            contents=[prompt, image]
        )

        landmark = response.text.strip()

        return jsonify({
            "success": True,
            "landmark": landmark
        })

    except Exception as e:
        return jsonify({
            "success": False,
            "error": str(e)
        }), 500


# =========================================
# تسجيل مستخدم جديد
# =========================================

@app.route("/register", methods=["POST"])
def register():
    try:
        data = request.get_json()

        if not data:
            return jsonify({
                "success": False,
                "error": "No data was provided"
            }), 400

        name = data.get("name", "").strip()
        email = data.get("email", "").strip().lower()
        password = data.get("password", "").strip()
        user_type = data.get("user_type", "").strip()

        # -------------------------------------
        # التحقق من البيانات
        # -------------------------------------

        if not name:
            return jsonify({
                "success": False,
                "error": "الاسم مطلوب"
            }), 400

        if not email:
            return jsonify({
                "success": False,
                "error": "البريد الإلكتروني مطلوب"
            }), 400

        if not password:
            return jsonify({
                "success": False,
                "error": "كلمة المرور مطلوبة"
            }), 400

        if len(password) < 6:
            return jsonify({
                "success": False,
                "error": "كلمة المرور يجب أن تكون 6 أحرف على الأقل"
            }), 400

        if not user_type:
            return jsonify({
                "success": False,
                "error": "نوع المستخدم مطلوب"
            }), 400

        # -------------------------------------
        # الاتصال بقاعدة البيانات
        # -------------------------------------

        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)

        # -------------------------------------
        # التأكد من عدم تكرار البريد
        # -------------------------------------

        cursor.execute(
            """
            SELECT id
            FROM users
            WHERE email = %s
            """,
            (email,)
        )

        existing_user = cursor.fetchone()

        if existing_user:
            cursor.close()
            connection.close()

            return jsonify({
                "success": False,
                "error": "البريد الإلكتروني مستخدم بالفعل"
            }), 409

        # -------------------------------------
        # تشفير كلمة المرور
        # -------------------------------------

        password_hash = generate_password_hash(password)

        # -------------------------------------
        # حفظ المستخدم
        # -------------------------------------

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
                user_type
            )
        )

        connection.commit()

        user_id = cursor.lastrowid

        cursor.close()
        connection.close()

        # -------------------------------------
        # نتيجة التسجيل
        # -------------------------------------

        return jsonify({
            "success": True,
            "message": "تم إنشاء الحساب بنجاح",
            "user": {
                "id": user_id,
                "name": name,
                "email": email,
                "user_type": user_type
            }
        }), 201

    except Exception as e:
        return jsonify({
            "success": False,
            "error": str(e)
        }), 500

# =========================================
# تسجيل الدخول
# =========================================

@app.route("/login", methods=["POST"])
def login():
    try:
        data = request.get_json()

        if not data:
            return jsonify({
                "success": False,
                "error": "No data was provided"
            }), 400

        email = data.get("email", "").strip().lower()
        password = data.get("password", "").strip()

        # -------------------------------------
        # التحقق من البيانات
        # -------------------------------------

        if not email:
            return jsonify({
                "success": False,
                "error": "البريد الإلكتروني مطلوب"
            }), 400

        if not password:
            return jsonify({
                "success": False,
                "error": "كلمة المرور مطلوبة"
            }), 400

        # -------------------------------------
        # الاتصال بقاعدة البيانات
        # -------------------------------------

        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)

        cursor.execute(
            """
            SELECT
                id,
                name,
                email,
                password_hash,
                user_type,
                created_at
            FROM users
            WHERE email = %s
            """,
            (email,)
        )

        user = cursor.fetchone()

        # -------------------------------------
        # المستخدم غير موجود
        # -------------------------------------

        if not user:
            cursor.close()
            connection.close()

            return jsonify({
                "success": False,
                "error": "البريد الإلكتروني أو كلمة المرور غير صحيحة"
            }), 401

        # -------------------------------------
        # التحقق من كلمة المرور
        # -------------------------------------

        if not check_password_hash(
            user["password_hash"],
            password
        ):
            cursor.close()
            connection.close()

            return jsonify({
                "success": False,
                "error": "البريد الإلكتروني أو كلمة المرور غير صحيحة"
            }), 401

        cursor.close()
        connection.close()

        # -------------------------------------
        # تسجيل الدخول بنجاح
        # -------------------------------------

        return jsonify({
            "success": True,
            "message": "تم تسجيل الدخول بنجاح",
            "user": {
                "id": user["id"],
                "name": user["name"],
                "email": user["email"],
                "user_type": user["user_type"]
            }
        }), 200

    except Exception as e:
        return jsonify({
            "success": False,
            "error": str(e)
        }), 500

    # =========================================
# تحديث بيانات المستخدم
# =========================================

@app.route("/users/<int:user_id>", methods=["PUT"])
def update_user(user_id):
    try:
        data = request.get_json()

        if not data:
            return jsonify({
                "success": False,
                "error": "No data was provided"
            }), 400

        name = data.get("name")
        email = data.get("email")
        user_type = data.get("user_type")

        # -------------------------------------
        # الاتصال بقاعدة البيانات
        # -------------------------------------

        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)

        # -------------------------------------
        # التأكد من وجود المستخدم
        # -------------------------------------

        cursor.execute(
            """
            SELECT id, name, email, user_type
            FROM users
            WHERE id = %s
            """,
            (user_id,)
        )

        user = cursor.fetchone()

        if not user:
            cursor.close()
            connection.close()

            return jsonify({
                "success": False,
                "error": "المستخدم غير موجود"
            }), 404

        # -------------------------------------
        # استخدام البيانات الحالية إذا لم يتم إرسالها
        # -------------------------------------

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

        updated_user_type = (
            user_type.strip()
            if isinstance(user_type, str) and user_type.strip()
            else user["user_type"]
        )

        # -------------------------------------
        # التحقق من الاسم
        # -------------------------------------

        if not updated_name:
            cursor.close()
            connection.close()

            return jsonify({
                "success": False,
                "error": "الاسم مطلوب"
            }), 400

        # -------------------------------------
        # التحقق من البريد
        # -------------------------------------

        if not updated_email:
            cursor.close()
            connection.close()

            return jsonify({
                "success": False,
                "error": "البريد الإلكتروني مطلوب"
            }), 400

        # -------------------------------------
        # التأكد من عدم استخدام البريد من مستخدم آخر
        # -------------------------------------

        cursor.execute(
            """
            SELECT id
            FROM users
            WHERE email = %s AND id != %s
            """,
            (updated_email, user_id)
        )

        existing_email = cursor.fetchone()

        if existing_email:
            cursor.close()
            connection.close()

            return jsonify({
                "success": False,
                "error": "البريد الإلكتروني مستخدم بالفعل"
            }), 409

        # -------------------------------------
        # تحديث المستخدم
        # -------------------------------------

        cursor.execute(
            """
            UPDATE users
            SET
                name = %s,
                email = %s,
                user_type = %s
            WHERE id = %s
            """,
            (
                updated_name,
                updated_email,
                updated_user_type,
                user_id
            )
        )

        connection.commit()

        cursor.close()
        connection.close()

        # -------------------------------------
        # النتيجة
        # -------------------------------------

        return jsonify({
            "success": True,
            "message": "تم تحديث بيانات المستخدم بنجاح",
            "user": {
                "id": user_id,
                "name": updated_name,
                "email": updated_email,
                "user_type": updated_user_type
            }
        }), 200

    except Exception as e:
        return jsonify({
            "success": False,
            "error": str(e)
        }), 500

# =========================================
# جلب المعالم من MySQL
# =========================================

@app.route("/places", methods=["GET"])
def get_places():
    try:
        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)

        cursor.execute("""
            SELECT
                id,
                name,
                description,
                image,
                category,
                latitude,
                longitude
            FROM places
            ORDER BY id
        """)

        places = cursor.fetchall()

        cursor.close()
        connection.close()

        return jsonify({
            "success": True,
            "places": places
        })

    except Exception as e:
        return jsonify({
            "success": False,
            "error": str(e)
        }), 500


# =========================================
# تشغيل السيرفر
# =========================================

if __name__ == "__main__":
    app.run(
        host="0.0.0.0",
        port=5000,
        debug=True
    )