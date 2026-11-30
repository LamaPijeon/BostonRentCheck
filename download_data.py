"""
Downloads the Boston open data we use into data/raw/.

Run from the project folder:
    python download_data.py
"""

import re
import shutil
from datetime import date
from pathlib import Path

import requests

RAW = Path("data/raw")
API = "https://data.boston.gov/api/3/action/package_show?id="


def csv_files(dataset_id):
    """Ask the city's data portal for a dataset and return its CSV files."""
    resources = requests.get(
        API + dataset_id, timeout=30).json()["result"]["resources"]
    return [r for r in resources
            if "csv" in (r["format"] or "").lower() or (r["url"] or "").lower().endswith(".csv")]


def year(resource):
    """Find the year in a file's name, like 'Property Assessment FY2026'.
    Some files have no name, so we also look at the file name in the URL,
    like fy2026-property-assessment-data_rev.csv. Returns 0 if no year."""
    file_name = (resource["url"] or "").split("/")[-1]
    years = re.findall(r"20\d\d", (resource["name"] or "") + " " + file_name)
    return max(int(y) for y in years) if years else 0


def download(url, path, label=None):
    print("Downloading", label or path.name)
    with requests.get(url, stream=True, timeout=300) as response:
        response.raise_for_status()
        with open(path, "wb") as f:
            for chunk in response.iter_content(1024 * 1024):
                f.write(chunk)


# Start fresh so no old files get loaded by accident
shutil.rmtree(RAW, ignore_errors=True)
RAW.mkdir(parents=True)

# Datasets that are a single CSV
download(csv_files("building-and-property-violations1")
         [0]["url"], RAW / "violations.csv")
download(csv_files("approved-building-permits")[0]["url"], RAW / "permits.csv")
download(csv_files("fc9562ca-02df-40bf-b4db-a36effb52ccc")
         [0]["url"], RAW / "sam_addresses.csv")

# Property assessment has one CSV per year, we only want the newest
newest = max(csv_files("property-assessment"), key=year)
download(newest["url"], RAW / "property_assessment.csv",
         f"property assessment {year(newest)}")
if year(newest) < date.today().year - 1:
    print("  WARNING: that looks old. Check the property assessment page on data.boston.gov")

# 311 has one CSV per year. Combine the last 6 years into one file.
first_year = date.today().year - 5
recent = sorted((r for r in csv_files("311-service-requests")
                if year(r) >= first_year), key=year)
one_year = RAW / "311_one_year.csv"

with open(RAW / "311.csv", "wb") as combined:
    for i, resource in enumerate(recent):
        download(resource["url"], one_year, f"311 for {year(resource)}")
        with open(one_year, "rb") as f:
            header = f.readline()
            if i == 0:
                combined.write(header)  # keep the header only once
            data = f.read()
            combined.write(data)
            if not data.endswith(b"\n"):
                combined.write(b"\n")
one_year.unlink()

print("\nDone. Next: mysql --local-infile=1 -u root -p < load_raw_data.sql")
