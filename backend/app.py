# BostonRentCheck backend
#
# Runs the SQL in database/ and sends the results to the website as
# JSON. It also serves the website itself.
#
# To start it, from the backend folder:  python app.py
# Then open http://localhost:5001

from pathlib import Path

import pymysql
from flask import Flask, jsonify, request

import config

QUERY_FOLDER = Path(__file__).parent.parent / "database" / "queries"
FRONTEND_FOLDER = Path(__file__).parent.parent / "frontend"

# MySQL error number for a SIGNAL in a stored procedure
# (building_report uses one when no building matches)
SIGNAL_ERROR = 1644

app = Flask(__name__, static_folder=FRONTEND_FOLDER, static_url_path="")


def connect():
    return pymysql.connect(
        host=config.DB_HOST,
        user=config.DB_USER,
        password=config.DB_PASSWORD,
        database=config.DB_NAME,
        cursorclass=pymysql.cursors.DictCursor,
    )


def run_query(name, *params):
    # Read a .sql file from database/queries/ and run it.
    # Rows come back as a list of dicts.
    sql = (QUERY_FOLDER / (name + ".sql")).read_text()

    db = connect()
    try:
        cursor = db.cursor()
        cursor.execute(sql, params)
        return cursor.fetchall()
    finally:
        db.close()


def call_procedure(name, *params):
    # Run a stored procedure from database/build/10_procedures.sql.
    # A procedure can send back several result sets, so this returns
    # a list with the rows of each one.
    db = connect()
    try:
        cursor = db.cursor()
        cursor.callproc(name, params)
        results = [cursor.fetchall()]
        while cursor.nextset():
            results.append(cursor.fetchall())
        return results
    finally:
        db.close()


@app.route("/")
def home():
    return app.send_static_file("index.html")


@app.route("/api/address")
def search_address():
    q = request.args.get("q", "").strip()

    try:
        results = call_procedure("building_report", q)
    except pymysql.err.MySQLError as error:
        if error.args[0] == SIGNAL_ERROR:
            return jsonify({"address": q, "parcel": None})
        raise

    building, flags, violations, permits, recent_311, requests = results[:6]
    building = building[0]

    return jsonify({
        "address": building["address"],
        "lat": building["lat"],
        "lon": building["lon"],
        "parcel": {
            "pid": building["pid"],
            "owner_name": building["owner_name"],
            "land_use": building["land_use"],
            "year_built": building["year_built"],
        },
        "flags": flags,
        "violations": violations,
        "permits": permits,
        "recent_311": recent_311,
        "requests": requests,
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
