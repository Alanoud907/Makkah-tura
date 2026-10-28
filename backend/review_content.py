"""ملخصات المعالم ومنافذ شراء التراث؛ تتطلب migration_discussion.sql."""
from flask import jsonify


def register_content_routes(app, get_db_connection):
    def fetch(parent_table, parent_id, sql, result_key, single=False):
        connection = cursor = None
        try:
            connection = get_db_connection()
            cursor = connection.cursor(dictionary=True)
            cursor.execute(f"SELECT id FROM {parent_table} WHERE id = %s", (parent_id,))
            if not cursor.fetchone():
                return jsonify({"success": False, "error": "Not found"}), 404
            cursor.execute(sql, (parent_id,))
            data = cursor.fetchone() if single else cursor.fetchall()
            return jsonify({"success": True, result_key: data}), 200
        except Exception:
            app.logger.exception("Unable to load reviewed content")
            return jsonify({"success": False, "error": "Content unavailable"}), 500
        finally:
            if cursor is not None:
                cursor.close()
            if connection is not None:
                connection.close()

    @app.get("/places/<int:place_id>/research")
    def place_research(place_id):
        return fetch("places", place_id, """
            SELECT p.historical_info AS summary_ar, p.historical_info_en AS summary_en, r.source_name, r.source_url,
                   DATE_FORMAT(r.checked_on, '%Y-%m-%d') AS checked_on
            FROM place_research r JOIN places p ON p.id = r.place_id WHERE r.place_id = %s
        """, "research", single=True)

    @app.get("/heritage/<int:heritage_id>/shops")
    def heritage_shops(heritage_id):
        return fetch("heritage_items", heritage_id, """
            SELECT s.id, s.name_ar, s.name_en, s.address_ar, s.address_en,
                   s.website_url, s.maps_url, s.source_name, s.source_url,
                   DATE_FORMAT(s.checked_on, '%Y-%m-%d') AS checked_on,
                   link.notes_ar, link.notes_en
            FROM heritage_item_shops link
            JOIN heritage_shops s ON s.id = link.shop_id
            WHERE link.heritage_item_id = %s AND s.is_active = 1
            ORDER BY s.id
        """, "shops")
