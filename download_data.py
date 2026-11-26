"""
Downloads the raw datasets for the project from Analyze Boston (data.boston.gov)
into data/raw/. Everyone on the team runs this once to get the same data.

Usage:
    pip install requests
    python download_data.py
"""

import re
from datetime import date
from pathlib import Path

import requests

CKAN_API = "https://data.boston.gov/api/3/action/package_show"
OUT_DIR = Path("data/raw")

# How many recent years of 311 data to grab (the full history is huge)
YEARS_OF_311 = 6

# CKAN dataset ids on Analyze Boston
DATASETS = {
    "property_assessment": "property-assessment",
    "violations": "building-and-property-violations1",
    "311": "311-service-requests",
    "permits": "approved-building-permits",
    "sam_addresses": "live-street-address-management-sam-addresses",
}


def get_csv_resources(dataset_id):
    """Ask the CKAN API for a dataset and return its CSV resources."""
    resp = requests.get(CKAN_API, params={"id": dataset_id}, timeout=30)
    resp.raise_for_status()
    resources = resp.json()["result"]["resources"]
    return [r for r in resources if (r.get("format") or "").upper() == "CSV"]


def year_in_name(resource):
    """Pull a 4-digit year out of a resource name like 'Property Assessment FY2024'."""
    match = re.search(r"(20\d{2})", resource.get("name") or "")
    return int(match.group(1)) if match else None


def pick_resources(key, resources):
    """Decide which CSVs to download for each dataset."""
    if key == "property_assessment":
        # Only the most recent fiscal year
        dated = [r for r in resources if year_in_name(r)]
        return [max(dated, key=year_in_name)] if dated else resources[:1]

    if key == "311":
        # Only the last few years
        cutoff = date.today().year - YEARS_OF_311 + 1
        return [r for r in resources if (year_in_name(r) or 0) >= cutoff]

    # Everything else is a single CSV (or a few small ones)
    return resources


def safe_filename(key, resource):
    name = resource.get("name") or resource["id"]
    name = re.sub(r"[^A-Za-z0-9]+", "_", name).strip("_").lower()
    return f"{key}__{name}.csv"


def download(url, path):
    """Stream a file to disk so big CSVs don't eat all your RAM."""
    with requests.get(url, stream=True, timeout=120) as resp:
        resp.raise_for_status()
        with open(path, "wb") as f:
            for chunk in resp.iter_content(chunk_size=1024 * 1024):
                f.write(chunk)


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    for key, dataset_id in DATASETS.items():
        print(f"\n== {key} ({dataset_id}) ==")
        try:
            resources = pick_resources(key, get_csv_resources(dataset_id))
        except Exception as e:
            print(f"  Could not look up dataset: {e}")
            continue

        if not resources:
            print("  No CSV files found, check the dataset page by hand.")
            continue

        for r in resources:
            path = OUT_DIR / safe_filename(key, r)
            if path.exists():
                print(f"  Already have {path.name}, skipping")
                continue
            print(f"  Downloading {r.get('name')} ...")
            try:
                download(r["url"], path)
                size_mb = path.stat().st_size / 1e6
                print(f"  Saved {path.name} ({size_mb:.1f} MB)")
            except Exception as e:
                print(f"  Failed: {e}")
                path.unlink(missing_ok=True)

    print("\nDone. Files are in data/raw/")


if __name__ == "__main__":
    main()
