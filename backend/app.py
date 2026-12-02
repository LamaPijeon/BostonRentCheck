# BostonRentCheck backend
#
# Runs the SQL files in database/queries/ and sends the results to the
# website as JSON. It also serves the website itself.
#
# To start it, from the backend folder:  python app.py
# Then open http://localhost:5001

from pathlib import Path

import pymysql
from flask import Flask, jsonify, request

import config

QUERY_FOLDER = Path(__file__).parent.parent / "database" / "queries"
FRONTEND_FOLDER = Path(__file__).parent.parent / "frontend"

app = Flask(__name__, static_folder=FRONTEND_FOLDER, static_url_path="")


def run_query(name, *params):
    # Read the .sql file and run it. Rows come back as a list of dicts.
    sql = (QUERY_FOLDER / (name + ".sql")).read_text()

    db = pymysql.connect(
        host=config.DB_HOST,
        user=config.DB_USER,
        password=config.DB_PASSWORD,
        database=config.DB_NAME,
        cursorclass=pymysql.cursors.DictCursor,
    )
    try:
        cursor = db.cursor()
        cursor.execute(sql, params)
        return cursor.fetchall()
    finally:
        db.close()


@app.route("/")
def home():
    return app.send_static_file("index.html")


@app.route("/api/address")
def search_address():
    q = request.args.get("q", "").strip()

    rows = run_query("find_address", q, q)
    if len(rows) == 0:
        return jsonify({"address": q, "parcel": None})

    building = rows[0]
    pid = building["pid"]
    lat = building["lat"]
    lon = building["lon"]

    return jsonify({
        "address": building["address"],
        "lat": lat,
        "lon": lon,
        "parcel": {
            "pid": pid,
            "owner_name": building["owner_name"],
            "land_use": building["land_use"],
            "year_built": building["year_built"],
        },
        "flags": run_query("flags", pid),
        "violations": run_query("violations", pid),
        "permits": run_query("permits", pid),
        "recent_311": run_query("recent_311", pid, lat, lat, lon, lon),
        "requests": run_query("nearby_requests", lat, lat, lon, lon),
    })


@app.route("/api/landlord")
def search_landlord():
    q = request.args.get("q", "").strip()

    groups = run_query("landlord_groups", q)
    for group in groups:
        group["buildings"] = run_query("landlord_buildings", group["owner_group_id"])

    return jsonify({"groups": groups})


@app.route("/api/map")
def map_buildings():
    south = request.args["south"]
    north = request.args["north"]
    west = request.args["west"]
    east = request.args["east"]

    buildings = run_query("map_buildings", south, north, west, east)
    return jsonify({"buildings": buildings})


if __name__ == "__main__":
    # not 5000, because macOS AirPlay already uses that port
    app.run(debug=True, port=5001)
