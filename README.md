# BostonRentCheck

A lookup tool for Boston renters. It combines the city's public records on property owners, buildings, code violations, 311 complaints, and building permits, so a tenant can check out an apartment and its landlord before signing a lease.

All data comes from [Analyze Boston](https://data.boston.gov), the city's open data portal.

## Setup

You need:

- **MySQL Server 8.0** running on your computer, and your root password
- **Python 3**
- **MySQL Workbench** (optional, for browsing the tables and diagrams)
- A few **GB** of free disk space (the downloads plus the MySQL copy)

Data files are not in the repo. Everyone downloads their own copy with the steps below, which also guarantees it's current.

### 0. Make sure Terminal can find MySQL

Run:

```
mysql --version
```

If it prints a version number, skip ahead. If it says `command not found`, Terminal doesn't know where MySQL is installed. On a Mac, fix it once with:

```
echo 'export PATH="/usr/local/mysql/bin:$PATH"' >> ~/.zshrc
source ~/.zshrc
```

Then try `mysql --version` again. On Windows, see Troubleshooting below.

### 1. Install the Python dependency

From the project folder:

```
pip install -r requirements.txt
```

### 2. Download the data

```
python download_data.py
```

This takes a few minutes. It downloads five datasets into `data/raw/`:

| Dataset | What it is |
|---|---|
| Property Assessment | Owner, mailing address, and parcel ID for every property (newest fiscal year only) |
| Building and Property Violations | Code violations from Inspectional Services, open and closed |
| 311 Service Requests | Resident complaints like no heat, pests, and trash (last 6 years) |
| Approved Building Permits | Construction and renovation permits |
| Live SAM Addresses | The city's official address list, used to connect everything |

It also writes `load_raw_data.sql`, made for your computer (it contains your file paths). It's gitignored, so never commit it.

If any download fails, the script says so at the end. Run it again before moving on.

**Check the download worked** before loading it:

- `ls -lh data/raw` should list exactly 10 files: `311_2021.csv` through `311_2026.csv` (the 6 most recent years), plus `permits.csv`, `property_assessment.csv`, `sam_addresses.csv`, and `violations.csv`. If any file ends in `.part`, that download was interrupted, so run the script again.
- `grep "fiscal_year" load_raw_data.sql` should show a line ending in `` `fiscal_year` = '2026'; `` (or whatever the newest year is).
- `wc -l data/raw/*.csv` gives rough row counts. None of the files should be tiny.

### 3. Load the raw data into MySQL

Run steps 3 through 5 one at a time, and wait for your prompt to come back before starting the next one. Run them from Terminal in the project folder, **not** Workbench. Workbench cuts off any statement after 30 seconds, and some steps take longer.

```
mysql --local-infile=1 -u root -p < load_raw_data.sql
```

The `--local-infile=1` part is required. Without it, MySQL refuses to read the CSV files. This creates the `boston_rent` database and five `raw_` tables, which are exact copies of the CSVs with every column stored as text.

### 4. Build the clean tables

```
mysql -u root -p boston_rent < build_clean_tables.sql
```

This takes a while (the 311 data is about 1.6 million rows). Terminal will look frozen. That's normal, so wait until you get your prompt back. When it finishes, it prints row counts and match rates.

### 5. Check it worked

```
mysql -u root -p boston_rent < check_build.sql
```

Or open `check_build.sql` in Workbench and run it there. Every table should have rows, and the `tmp_match` check should return nothing. Rough numbers to expect:

- Violations: about 98% matched to a building
- 311: about 76% matched to an address, about 20% are intersections (street complaints, no building), under 5% unmatched
- Permits: about 99% matched

## Refreshing the data

The city updates most of these datasets daily. To get the latest, run steps 2 through 4 again. The download script swaps in the newest property assessment year and the most recent 6 years of 311 automatically, and deletes outdated files.

## What's in the database

**Raw tables** (straight from the CSVs, all text): `raw_property_assessment`, `raw_violations`, `raw_permits`, `raw_sam_addresses`, `raw_311`

**Clean tables:**

| Table | What it holds |
|---|---|
| `owner_group` | Owners that share a tax mailing address, to catch one landlord using several LLCs |
| `owner` | Each owner name, cleaned up, linked to its group |
| `parcel` | Each property, with owner, land use, units, and value |
| `address` | Every official city address (from SAM). The hub the other tables connect to |
| `complaint_category` | Groups the 311 complaint types into categories like heat, pests, water, trash |
| `violation` | Code violations, matched to addresses and parcels |
| `service_request` | 311 complaints, matched to addresses |
| `permit` | Building permits, matched to parcels |
| `building_flag` | Warnings for chronic problems, like 3+ heat complaints in 2 years or long-open violations |

**View:** `v_owner_portfolio` shows each owner group's number of properties, violations, and flagged buildings.

The `match_method` column on violations, 311, and permits records how each row was connected (city ID, address match, or unmatched).

The build also creates SQL functions like `norm_street()` and `norm_owner()`, which clean addresses and names the same way across every dataset. The backend can use them to clean what users type into search.

## Files

| File | What it does |
|---|---|
| `download_data.py` | Downloads the data and generates `load_raw_data.sql` |
| `build_clean_tables.sql` | Builds all the clean tables from the raw ones |
| `check_build.sql` | Checks that everything loaded and matched |
| `requirements.txt` | Python dependency |

## Troubleshooting

**`mysql: command not found`**
Terminal can't find the MySQL client. On a Mac, the permanent fix is in step 0. Or use the full path instead of `mysql`:

- Mac: `/usr/local/mysql/bin/mysql`
- Mac (bundled with Workbench): `/Applications/MySQLWorkbench.app/Contents/MacOS/mysql`
- Windows: `"C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe"`

**Error 2068 or 3948 about LOAD DATA LOCAL INFILE**
You left out `--local-infile=1` in step 3.

**Error 2013, lost connection to MySQL server**
You ran a script in Workbench and it hit the 30 second timeout. Run it from Terminal as shown above.

**Error 1146, table doesn't exist**
A step was skipped. Run steps 3 and 4 in order.

**Download fails or a dataset is missing**
Run `python download_data.py` again. If it keeps failing, the city may have renamed the dataset. Check the dataset page on data.boston.gov.
