"""
Downloads the project datasets from Analyze Boston (data.boston.gov) and then
writes load_raw_data.sql, a pure SQL script that loads them into MySQL.

Every time you run it, it:
  - grabs the NEWEST property assessment year (FY2026 now, FY2027 when it comes out)
  - grabs the last 6 years of 311 (2021-2026 now, 2022-2027 next year)
  - re-downloads violations, permits, and SAM addresses, which the city updates daily
  - deletes old CSVs in data/raw/ that are no longer part of the current set
  - writes load_raw_data.sql using the real column names from the files
    and the file paths on YOUR computer, so it works for every teammate

Usage (from the project folder):
    pip install -r requirements.txt
    python download_data.py
Then load it into MySQL (see README.md for the full steps):
    mysql --local-infile=1 -u root -p < load_raw_data.sql

Note: data/raw/ is managed by this script. Do not keep your own files in there.
"""

import csv
import re
from datetime import date, datetime
from pathlib import Path

import requests

PROJECT_DIR = Path(__file__).resolve().parent
RAW_DIR = PROJECT_DIR / "data" / "raw"
SQL_FILE = PROJECT_DIR / "load_raw_data.sql"

CKAN_API = "https://data.boston.gov/api/3/action/package_show"
YEARS_OF_311 = 6
DB_NAME = "boston_rent"

# Dataset ids on Analyze Boston
PROPERTY_ASSESSMENT = "property-assessment"
VIOLATIONS = "building-and-property-violations1"
PERMITS = "approved-building-permits"
SAM = "fc9562ca-02df-40bf-b4db-a36effb52ccc"  # Live SAM Addresses
SERVICE_311 = "311-service-requests"


# ---------------------------------------------------------------------------
# Finding the right files on the portal
# ---------------------------------------------------------------------------

def get_resources(dataset_id):
    resp = requests.get(CKAN_API, params={"id": dataset_id}, timeout=30)
    resp.raise_for_status()
    return resp.json()["result"]["resources"]


def is_csv(resource):
    """Some resources say CSV in their format field, some only in the file URL."""
    fmt = (resource.get("format") or "").lower()
    url = (resource.get("url") or "").lower().split("?")[0]
    return "csv" in fmt or url.endswith(".csv")


def year_of(resource):
    """Find the year in a resource name like 'Property Assessment FY2026'
    or '311 Service Requests - 2024'. Falls back to the file name in the URL."""
    name = resource.get("name") or ""
    years = re.findall(r"(20\d{2})", name)
    if not years:
        file_name = (resource.get("url") or "").split("?")[0].split("/")[-1]
        years = re.findall(r"(20\d{2})", file_name)
    return max(int(y) for y in years) if years else None


def pick_newest_year(resources):
    dated = [r for r in resources if is_csv(r) and year_of(r)]
    if not dated:
        raise RuntimeError("no CSV with a year in its name")
    newest = max(dated, key=year_of)
    return [(newest, year_of(newest))]


def pick_recent_years(resources, n_years):
    first_year = date.today().year - n_years + 1
    picked = {}
    for r in resources:
        y = year_of(r)
        if is_csv(r) and y and y >= first_year:
            picked.setdefault(y, r)  # keep the first CSV listed for each year
    if not picked:
        raise RuntimeError(f"no CSVs found for {first_year} or later")
    return [(picked[y], y) for y in sorted(picked)]


def pick_single_csv(resources):
    csvs = [r for r in resources if is_csv(r)]
    if not csvs:
        raise RuntimeError("no CSV file found")
    return [(csvs[0], None)]


# ---------------------------------------------------------------------------
# Downloading
# ---------------------------------------------------------------------------

def download(url, path):
    """Download to a temp file first, so a failed download never leaves a broken CSV."""
    tmp = path.with_suffix(".part")
    with requests.get(url, stream=True, timeout=(30, 300)) as resp:
        resp.raise_for_status()
        with open(tmp, "wb") as f:
            for chunk in resp.iter_content(chunk_size=1024 * 1024):
                f.write(chunk)
    tmp.replace(path)


# ---------------------------------------------------------------------------
# Writing the SQL file
# ---------------------------------------------------------------------------

def clean_columns(header):
    """'MAIL_ZIP_CODE' -> 'mail_zip_code', ' GROSS_TAX ' -> 'gross_tax',
    blank -> col_5, repeats get _2, _3."""
    result = []
    for i, col in enumerate(header):
        name = re.sub(r"[^a-z0-9]+", "_", col.strip().lower()).strip("_")[:60]
        name = name or f"col_{i + 1}"
        base, n = name, 2
        while name in result:
            name = f"{base}_{n}"
            n += 1
        result.append(name)
    return result


def read_header(path):
    # utf-8-sig drops the invisible BOM character some CSVs start with
    with open(path, newline="", encoding="utf-8-sig", errors="replace") as f:
        return clean_columns(next(csv.reader(f), []))


def sql_path(path):
    # forward slashes work on Mac and Windows; double any single quotes
    return path.resolve().as_posix().replace("'", "''")


def load_statement(table, path, columns, extra_sets):
    """LOAD DATA for one file. The last column goes through @last so we can
    strip a carriage return if the file has Windows line endings."""
    col_list = ", ".join(f"`{c}`" for c in columns[:-1]) + ", @last"
    sets = [f"`{columns[-1]}` = TRIM(TRAILING CHAR(13) FROM @last)"]
    sets += [f"`{col}` = '{val}'" for col, val in extra_sets.items()]
    return (
        f"LOAD DATA LOCAL INFILE '{sql_path(path)}'\n"
        f"INTO TABLE `{table}`\n"
        "CHARACTER SET utf8mb4\n"
        "FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '\"' ESCAPED BY ''\n"
        "LINES TERMINATED BY 0x0a\n"
        "IGNORE 1 LINES\n"
        f"({col_list})\n"
        f"SET {', '.join(sets)};\n"
    )


def table_block(table, files, extra_column):
    """DROP + CREATE + one LOAD per file. files is a list of (path, extra_value)."""
    headers = [(path, read_header(path), extra) for path, extra in files]

    # Union of columns across files, in case a yearly file adds or drops one
    all_columns = []
    for _, cols, _ in headers:
        for c in cols:
            if c not in all_columns:
                all_columns.append(c)
    if extra_column and extra_column not in all_columns:
        all_columns.append(extra_column)

    lines = [f"DROP TABLE IF EXISTS `{table}`;",
             "", f"CREATE TABLE `{table}` ("]
    lines.append(",\n".join(f"  `{c}` TEXT" for c in all_columns))
    lines += [");", ""]

    for path, cols, extra in headers:
        extras = {extra_column: extra} if extra_column else {}
        lines.append(load_statement(table, path, cols, extras))
    return "\n".join(lines)


def write_sql(datasets):
    """datasets: list of (table, extra_column, [(path, extra_value), ...])"""
    out = [
        "-- =====================================================================",
        "-- BostonRentCheck: create the database and load the raw CSVs",
        f"-- Generated by download_data.py on {datetime.now():%Y-%m-%d %H:%M}",
        "-- Do not edit by hand. Rerun download_data.py to refresh the data,",
        "-- and this file gets rewritten to match.",
        "--",
        "-- Run from Terminal in the project folder:",
        "--   mysql --local-infile=1 -u root -p < load_raw_data.sql",
        "-- The --local-infile=1 flag is required, or MySQL refuses to read the CSVs.",
        "--",
        "-- Every column is TEXT on purpose. These are raw staging tables,",
        "-- exact copies of the CSVs. Types and cleaning come later in SQL.",
        "-- =====================================================================",
        "",
        "SET GLOBAL local_infile = 1;",
        "",
        f"CREATE DATABASE IF NOT EXISTS {DB_NAME}",
        "  CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;",
        "",
        f"USE {DB_NAME};",
        "",
    ]

    for table, extra_column, files in datasets:
        out += [
            "",
            "-- =====================================================================",
            f"-- {table}",
            "-- =====================================================================",
            "",
            table_block(table, files, extra_column),
        ]

    counts = "\nUNION ALL\n".join(
        f"SELECT '{t}' AS table_name, COUNT(*) AS row_count FROM `{t}`"
        for t, _, _ in datasets
    )
    out += [
        "",
        "-- =====================================================================",
        "-- Check that everything loaded",
        "-- =====================================================================",
        "",
        counts + ";",
        "",
    ]
    if any(t == "raw_311" for t, _, _ in datasets):
        out += [
            "SELECT source_file, COUNT(*) AS row_count",
            "FROM raw_311",
            "GROUP BY source_file",
            "ORDER BY source_file;",
            "",
        ]

    SQL_FILE.write_text("\n".join(out), encoding="utf-8")


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

def main():
    RAW_DIR.mkdir(parents=True, exist_ok=True)

    # (table, dataset id, how to pick files, file name pattern, extra column)
    plan = [
        ("raw_property_assessment", PROPERTY_ASSESSMENT, pick_newest_year,
         lambda y: "property_assessment.csv", "fiscal_year"),
        ("raw_violations", VIOLATIONS, pick_single_csv,
         lambda y: "violations.csv", None),
        ("raw_permits", PERMITS, pick_single_csv,
         lambda y: "permits.csv", None),
        ("raw_sam_addresses", SAM, pick_single_csv,
         lambda y: "sam_addresses.csv", None),
        ("raw_311", SERVICE_311,
         lambda res: pick_recent_years(res, YEARS_OF_311),
         lambda y: f"311_{y}.csv", "source_file"),
    ]

    datasets = []
    expected_files = set()
    failures = []

    for table, dataset_id, picker, file_name, extra_column in plan:
        print(f"\n== {table} ==")
        try:
            picked = picker(get_resources(dataset_id))
        except Exception as e:
            print(f"  Could not find files: {e}")
            failures.append(table)
            continue

        files = []
        for resource, year in picked:
            path = RAW_DIR / file_name(year)
            label = resource.get("name") or path.name
            print(f"  Downloading {label} -> {path.name}")
            try:
                download(resource["url"], path)
                print(f"    {path.stat().st_size / 1e6:.1f} MB")
                files.append((path, str(year) if year else None))
                expected_files.add(path.name)
            except Exception as e:
                print(f"    Failed: {e}")
                failures.append(f"{table} ({label})")

        if files:
            datasets.append((table, extra_column, files))

    # Remove leftovers from older runs (old years, old file names)
    if failures:
        print("\nSome downloads failed, so old files were left in place.")
    else:
        for old in RAW_DIR.glob("*"):
            if old.is_file() and old.name not in expected_files:
                print(f"  Removing old file {old.name}")
                old.unlink()

    if datasets:
        write_sql(datasets)
        print(f"\nWrote {SQL_FILE.name}. Next step:")
        print("  mysql --local-infile=1 -u root -p < load_raw_data.sql")

    if failures:
        print("\nThese failed. Run the script again before loading into MySQL,")
        print("otherwise those tables will be missing or out of date:")
        for f in failures:
            print(f"  - {f}")


if __name__ == "__main__":
    main()
