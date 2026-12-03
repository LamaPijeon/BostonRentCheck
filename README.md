# BostonRentCheck

A lookup tool for Boston renters. It combines the city's public records on property owners, buildings, code violations, 311 complaints, and building permits, so you can check out an apartment and its landlord before signing a lease.

All data comes from [Analyze Boston](https://data.boston.gov).

## What you need

- MySQL Server 8.0 running on your computer
- Python 3
- A few GB of free disk space

## Setup

Run everything from Terminal, in the project folder. Run the steps one at a time and wait for each to finish.

**0. Make sure Terminal can find MySQL**

```
mysql --version
```

If it says `command not found`, run this once (Mac), then try again:

```
echo 'export PATH="/usr/local/mysql/bin:$PATH"' >> ~/.zshrc
source ~/.zshrc
```

**1. Download the data**

```
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
python database/download_data.py
```

The first two lines make a private Python setup for this project (Mac Python often refuses a plain `pip install`). Run `source .venv/bin/activate` again in every new Terminal window before using `python`.

This puts five CSVs in `data/raw/`: property assessment (newest year), building violations, building permits, SAM addresses (the city's official address list), and 311 requests (last 6 years, combined into one file). It deletes any old data first. If it crashes partway, just run it again.

**2. Load the CSVs into MySQL**

```
mysql --local-infile=1 -u root -p < database/load_raw_data.sql
```

This creates the `boston_rent` database with one `raw_` table per CSV.

**3. Build the database**

```
mysql --unbuffered -u root -p boston_rent < database/build_clean_tables.sql
```

This makes the clean tables (already in third normal form, with their indexes), the landlord view, and the stored procedures the website uses. The steps live in `database/build/`, one file each, and `build_clean_tables.sql` runs them in order.

It takes about 40 minutes, almost all of it in step 8 (the 1.6 million 311 requests). It prints a progress line with the time as each of its 10 steps starts, so you can see it's still working. `--unbuffered` makes those lines show up right away. Step 8 prints nothing for a long time, which is normal.

At the end it runs `database/check_build.sql`, which prints row counts and how much of the data got matched. Expect roughly 95% of violations, 98% of permits, and 75% of 311 requests (most of the rest are street intersections, which have no building), and close to 100 on the three date lines.

To refresh the data later, run steps 1 through 3 again.

Set up an older version of this project before (the one with `normalize_3nf.sql`)? Pull, then just run step 3 again. Your downloaded data and raw tables are still good, and step 3 replaces all the old tables.

## Running the website

Each of us runs the backend against our own MySQL. Do this once.

The website should not log in as root. Make a read only MySQL user for it. Open `mysql -u root -p`, then type this, with your own password in place of the example (type it here instead of saving it in a file):

```sql
CREATE USER 'rentcheck'@'localhost' IDENTIFIED BY 'pick-a-long-password';
GRANT SELECT, EXECUTE ON boston_rent.* TO 'rentcheck'@'localhost';
```

`SELECT` lets it read the tables and `EXECUTE` lets it run our functions and procedures. It can't change or delete anything, and it only works from your own computer.

Then make a file called `backend/config.py` with this in it, using that same password:

```python
DB_HOST = "localhost"
DB_USER = "rentcheck"
DB_PASSWORD = "pick-a-long-password"
DB_NAME = "boston_rent"
```

And lock the file so only you can read it (from the project folder):

```
chmod 600 backend/config.py
```

`config.py` is gitignored, so nobody's password gets committed. Never put a password in any other file, in a commit, or in the group chat.

To start it (from the project folder):

```
source .venv/bin/activate
cd backend
python app.py
```

Open http://localhost:5001. Stop it with Ctrl+C. It reloads by itself when you save a file.

The SQL behind each endpoint lives in `database/`. The address search calls the `building_report` procedure in `database/build/10_procedures.sql`, and the landlord and map searches run the files in `database/queries/`. `app.py` just runs them and returns JSON.

- `GET /api/address?q=124 Commonwealth Ave` returns one building
- `GET /api/landlord?q=example properties` returns matching owner groups
- `GET /api/map?south=&west=&north=&east=` returns the buildings in the map view

If you open `frontend/index.html` straight from the folder instead, it shows the made-up sample data in `frontend/fake_data.js`. Those samples are the exact JSON shape each endpoint has to return.

## Why Terminal and not Workbench?

Workbench stops any query after 30 seconds by default, and the 311 steps take longer. It also handles the file paths in `load_raw_data.sql` differently. Workbench is still great for looking at the tables once they're built.

## The tables

| Table | What it holds |
|---|---|
| `owner_group` | Owners that share a mailing address, to catch one landlord using several LLCs |
| `owner` | Each owner name, linked to its owner group (which holds the mailing address) |
| `parcel` | Each property and who owns it |
| `address` | Every official city address. The other tables connect through this one |
| `complaint_category` | Sorts 311 complaint types into heat, pests, water, trash, and so on |
| `violation_case` | One row per violation case, with its address, status, and status date |
| `violation` | Each individual code violation (its description), linked to its case |
| `service_request` | 311 complaints, linked to addresses |
| `permit` | Building permits, linked to parcels |
| `building_flag` | Warnings like 3+ heat complaints in 2 years, or open violations |

`v_owner_portfolio` is a view showing each owner group's number of properties, violations, and flagged properties.

## Troubleshooting

- **`mysql: command not found`**: see step 0. On Windows, use the full path: `"C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe"`.
- **Error 2068 or 3948 (LOAD DATA LOCAL INFILE)**: you left out `--local-infile=1` in step 2.
- **"File not found" or "Errcode: 2" on a CSV**: you're not in the project folder, or step 1 didn't finish.
- **`Access denied for user rentcheck`** in the backend Terminal: the password in `backend/config.py` does not match the one you gave `CREATE USER`. To reset it, run `ALTER USER 'rentcheck'@'localhost' IDENTIFIED BY 'new-password';` at the `mysql -u root -p` prompt and put the same one in `config.py`.
- **`No module named config`**: `backend/config.py` is missing. See Running the website.
- **`No module named flask` or `pymysql`**: you forgot `source .venv/bin/activate` in this Terminal window.
- **Page says error -102 or connection refused**: the backend is not running, or it crashed. Look at the Terminal where you ran `python app.py`.
- **Access to localhost was denied**: you went to port 5000, which macOS AirPlay uses. Use http://localhost:5001.
- **Error 1146 (table doesn't exist)**: a step was skipped. Run steps 2 and 3 in order.
- **`PROCEDURE boston_rent.building_report does not exist`**: step 3 didn't finish. Run it again.
