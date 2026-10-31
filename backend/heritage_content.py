"""Public, read-only heritage and adhkar from migration 002 (db/migrations/002_heritage_adhkar.sql).

Only rows with review_status = 'approved' are ever returned, so unreviewed religious or
historical text is never published. Until the migration is applied the tables do not exist:
the routes then answer 200 with "available": false instead of failing.
"""
from flask import jsonify
from mysql.connector import errorcode
from mysql.connector import Error as MySQLError

from production import SERVER_ERROR


def _is_missing_table(error):
    return isinstance(error, MySQLError) and error.errno == errorcode.ER_NO_SUCH_TABLE


def register_heritage_routes(app, get_db_connection):
    def run(handler, result_key, empty):
        connection = cursor = None
        try:
            connection = get_db_connection()
            cursor = connection.cursor(dictionary=True)
            return handler(cursor)
        except MySQLError as error:
            if _is_missing_table(error):
                app.logger.info("Migration 002 not applied; %s unavailable", result_key)
                return jsonify({"success": True, "available": False, result_key: empty}), 200
            app.logger.exception("Unable to load %s", result_key)
            return jsonify({"success": False, "error": SERVER_ERROR}), 500
        except Exception:
            app.logger.exception("Unable to load %s", result_key)
            return jsonify({"success": False, "error": SERVER_ERROR}), 500
        finally:
            if cursor is not None:
                cursor.close()
            if connection is not None:
                connection.close()

    @app.get("/places/<int:place_id>/heritage")
    def get_place_heritage(place_id):
        def handler(cursor):
            cursor.execute("SELECT id FROM places WHERE id = %s", (place_id,))
            if not cursor.fetchone():
                return jsonify({"success": False, "error": "Not found"}), 404
            cursor.execute(
                """
                SELECT place_id, origin_ar, origin_en, history_ar, history_en,
                       significance_ar, significance_en, source_ar, source_en,
                       DATE_FORMAT(reviewed_on, '%Y-%m-%d') AS reviewed_on
                FROM place_heritage
                WHERE place_id = %s AND review_status = 'approved'
                LIMIT 1
                """,
                (place_id,),
            )
            return jsonify({"success": True, "available": True,
                            "heritage": cursor.fetchone()}), 200
        return run(handler, "heritage", None)

    @app.get("/adhkar")
    def get_adhkar():
        def handler(cursor):
            cursor.execute(
                """
                SELECT id, slug, title_ar, title_en, text_ar, text_en,
                       meaning_ar, meaning_en, target, sort_order, source,
                       DATE_FORMAT(reviewed_on, '%Y-%m-%d') AS reviewed_on
                FROM adhkar
                WHERE review_status = 'approved'
                ORDER BY sort_order, id
                """
            )
            return jsonify({"success": True, "available": True,
                            "adhkar": cursor.fetchall()}), 200
        return run(handler, "adhkar", [])
