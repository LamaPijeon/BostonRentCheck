# BostonRentCheck backend.
# The real work happens in the SQL files in database/queries/. This file just runs
# them and sends the results back as JSON. It also serves the frontend,
# so the page and the API come from the same place.
#
# Run it from the backend folder:  python app.py
# Then open http://localhost:5001

from pathlib import Path

import pymysql
from flask import Flask, jsonify, request

import config

HERE = Path(__file__).parent
app = Flask(__name__, static_folder=str(HERE.parent / "frontend"), static_url_path="")


def run(query_name, *params):
    """Runs database/queries/<query_name>.sql with the given parameters and returns the rows as dicts."""
    sql = (HERE.parent / "database" / "queries" / f"{query_name}.sql").read_text()
    connection = pymysql.connect(
        host=config.DB_HOST,
        user=config.DB_USER,
        password=config.DB_PASSWORD,
        database=config.DB_NAME,
        cursorclass=pymysql.cursors.DictCursor,
    )
    try:
        with connection.cursor() as cursor:
            cursor.execute(sql, params)
            return cursor.fetchall()
    finally:
        connection.close()


@app.route("/")
def home():
    return app.send_static_file("index.html")


@app.route("/api/address")
def address():
    q = request.args.get("q", "").strip()
    found = run("find_address", q, q)
    if not found:
        return jsonify({"address": q, "parcel": None})

    b = found[0]
    pid, lat, lon = b["pid"], b["lat"], b["lon"]
    return jsonify({
        "address": b["address"],
        "lat": lat,
        "lon": lon,
        "parcel": {
            "pid": pid,
            "owner_name": b["owner_name"],
            "land_use": b["land_use"],
            "year_built": b["year_built"],
        },
        "flags": run("flags", pid),
        "violations": run("violations", pid),
        "permits": run("permits", pid),
        "nearby_311": run("nearby_311", lat, lat, lon, lon),
        "requests": run("nearby_requests", lat, lat, lon, lon),
    })


@app.route("/api/landlord")
def landlord():
    q = request.args.get("q", "").strip()
    groups = run("landlord_groups", q)
    for g in groups:
        g["buildings"] = run("landlord_buildings", g["owner_group_id"])
        for b in g["buildings"]:
            b["flagged"] = bool(b["flagged"])
    return jsonify({"groups": groups})


@app.route("/api/map")
def map_buildings():
    a = request.args
    rows = run("map_buildings", a["south"], a["north"], a["west"], a["east"])
    return jsonify({"buildings": rows})


if __name__ == "__main__":
    # Port 5001 because macOS AirPlay already uses 5000
    app.run(debug=True, port=5001)
