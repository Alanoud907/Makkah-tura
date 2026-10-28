# ============================================================================
# الملف: database.py
# الوظيفة: إنشاء اتصال MySQL باستخدام متغيرات البيئة.
# الأقسام/المسؤوليات الرئيسية:
# - تحميل .env
# - قراءة بيانات الاتصال
# - إرجاع mysql.connector connection
# ============================================================================

import os
from pathlib import Path
import mysql.connector
from dotenv import load_dotenv

load_dotenv(Path(__file__).resolve().parent / ".env")


def get_db_connection():
    return mysql.connector.connect(
        host=os.getenv("DB_HOST"),
        user=os.getenv("DB_USER"),
        password=os.getenv("DB_PASSWORD"),
        database=os.getenv("DB_NAME"),
        port=int(os.getenv("DB_PORT", 3306)),
        connection_timeout=5
    )