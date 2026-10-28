# ============================================================================
# الملف: database.py
# الوظيفة: إنشاء اتصال MySQL باستخدام متغيرات البيئة.
# الأقسام/المسؤوليات الرئيسية:
# - تحميل .env
# - قراءة بيانات الاتصال
# - إرجاع mysql.connector connection
# ============================================================================

import os
import re
from urllib.parse import unquote, urlsplit
from pathlib import Path
import mysql.connector
from dotenv import load_dotenv

load_dotenv(Path(__file__).resolve().parent / ".env")


def _database_url_options(value):
    """Parse the supported URL form; never expose invalid input in errors."""
    try:
        if (not value or any(character.isspace() or ord(character) < 32 for character in value)
                or re.search(r"%(?![0-9a-fA-F]{2})", value)):
            raise ValueError
        parsed = urlsplit(value)
        if (parsed.scheme != "mysql" or not parsed.hostname
                or parsed.username is None or parsed.password is None
                or parsed.netloc.count("@") != 1 or parsed.netloc.endswith(":")
                or "?" in value or "#" in value
                or any(character in parsed.hostname for character in "%\\")):
            raise ValueError
        user = unquote(parsed.username, encoding="utf-8", errors="strict")
        password = unquote(parsed.password, encoding="utf-8", errors="strict")
        database = unquote(parsed.path.removeprefix("/"), encoding="utf-8", errors="strict")
        port = parsed.port if parsed.port is not None else 3306
        if (not user or not database or "/" in database or not 1 <= port <= 65535
                or any(ord(character) < 32 for character in user + password + database)):
            raise ValueError
        return dict(host=parsed.hostname, user=user, password=password,
                    database=database, port=port, connection_timeout=5)
    except (ValueError, UnicodeError):
        raise ValueError("Invalid DATABASE_URL configuration.") from None


def get_db_connection():
    if "DATABASE_URL" in os.environ:
        return mysql.connector.connect(**_database_url_options(os.environ["DATABASE_URL"]))
    return mysql.connector.connect(
        host=os.getenv("DB_HOST"),
        user=os.getenv("DB_USER"),
        password=os.getenv("DB_PASSWORD"),
        database=os.getenv("DB_NAME"),
        port=int(os.getenv("DB_PORT", 3306)),
        connection_timeout=5
    )