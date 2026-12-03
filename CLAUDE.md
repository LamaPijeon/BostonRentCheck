# BostonRentCheck

A lookup tool for Boston renters, built on the city's open data (Analyze Boston) in MySQL. Users search an address or a landlord and see violations, permits, 311 complaints, and warnings.

## How the data pipeline runs

Always run SQL from Terminal in the project folder with the mysql client, never MySQL Workbench (Workbench times out after 30 seconds and handles relative file paths differently).

1. `python database/download_data.py` downloads 5 CSVs into `data/raw/`
2. `mysql --local-infile=1 -u root -p < database/load_raw_data.sql` loads them into raw\_ tables (all TEXT)
3. `mysql -u root -p boston_rent < database/build_clean_tables.sql` builds everything (slow, about 1.6M 311 rows): the clean tables already in 3NF with their indexes, the landlord view, and the stored procedures. It runs the 10 step files in `database/build/` in order with SOURCE, so it only works from the project folder. At the end it runs `database/check_build.sql`, which checks counts and match rates

To change only the procedures, rerun `database/build/10_procedures.sql` by itself.

On this Mac, mysql lives at `/usr/local/mysql/bin/mysql`.

## Database (boston_rent)

- owner_group (owner_group_id, mailing_key)
- owner (owner_id, owner_group_id, owner_name)
- parcel (pid, owner_id, address_text, zip, land_use, year_built, total_value)
- address (sam_address_id, pid, full_address, street, num_from, num_to, unit, zip, lat, lon)
- complaint_category (type, category)
- violation_case (case_no, sam_address_id, status, status_date)
- violation (violation_id, case_no, description)
- service_request (case_id, type, status, opened, closed, address_text, lat, lon, sam_address_id)
- permit (permit_id, permit_number, pid, work_type, description, valuation, issued_date, status)
- building_flag (flag_id, pid, flag_type, occurrences, last_seen)
- view v_owner_portfolio

Joins: a violation reaches its address through violation_case, and its parcel through address.pid. An owner's mailing address is in owner_group. Keep everything in 3NF: do not add columns that can be reached with a join.

SQL helper functions from the build: clean_street(), clean_zip(), to_number(), to_datetime(). Functions are declared DETERMINISTIC (MySQL needs it with binary logging on) and use DELIMITER //, like in class. Use to_datetime() for dates, never CAST(NULLIF(...) AS DATETIME), which silently gives NULL in MySQL 8.0.

## Frontend

Plain HTML, CSS, and JavaScript in `frontend/`, no framework and no build step. The home screen is a map. `fake_data.js` holds sample data in the exact JSON shape the backend must return. Opening index.html as a file uses the fake data, opening it through the backend uses real data.

The JavaScript is split by feature in `frontend/js/`: setup.js (settings and page elements), helpers.js, panel.js, building.js, landlord.js, search.js, map.js. They are plain scripts that share globals, loaded in that order from index.html. map.js must stay last because it loads buildings right away.

## Backend

A small Flask app in `backend/app.py` that also serves the frontend at http://localhost:5001. Each teammate runs it against their own local MySQL, with their login in `backend/config.py` (gitignored, never committed; the README shows what goes in it).

- `GET /api/address?q=...` returns one building (like FAKE_ADDRESS). It calls the stored procedure building_report in `database/build/10_procedures.sql`, which returns 6 result sets and SIGNALs an error when no building matches
- `GET /api/landlord?q=...` returns matching owner groups (like FAKE_LANDLORD)
- `GET /api/map?south=&west=&north=&east=` returns buildings in view (like FAKE_MAP)

The landlord and map queries each live in their own file in `database/queries/`. Keep the logic in SQL and the Python thin. Query files use pymysql parameters, so a literal percent sign is written %%. Procedure files are run by the mysql client, so they use a single %.

## Style

- Keep code simple and short. No frameworks, no extra layers, no clever abstractions.
- Comments in plain English. In SQL comments, avoid apostrophes and quote marks.
- Explain changes in a casual, direct style with no em dashes.
- When changing a file, give the full updated file.

Audit the codebase for any large, hard-to-read files (especially those over ~100 lines) and refactor them into smaller, well-organized modules grouped by feature or responsibility. Extract complex SQL queries into dedicated query files or CTEs, keep functions small and single-purpose, ensure all imports and exports are cleanly updated, and run the existing test suite to verify nothing broke.
