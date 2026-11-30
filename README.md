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
pip install -r requirements.txt
python download_data.py
```

This puts five CSVs in `data/raw/`: property assessment (newest year), building violations, building permits, SAM addresses (the city's official address list), and 311 requests (last 6 years, combined into one file). It deletes any old data first. If it crashes partway, just run it again.

**2. Load the CSVs into MySQL**

```
mysql --local-infile=1 -u root -p < load_raw_data.sql
```

This creates the `boston_rent` database with one `raw_` table per CSV.

**3. Build the clean tables**

```
mysql -u root -p boston_rent < build_clean_tables.sql
```

This takes several minutes because of the 311 data. Terminal will look frozen until it's done. At the end it prints how much of the data got matched. Expect roughly 95% of violations, 98% of permits, and 75% of 311 requests (most of the rest are street intersections, which have no building).

**4. Check it worked**

```
mysql -u root -p boston_rent < check_build.sql
```

To refresh the data later, run steps 1 through 3 again.

## Why Terminal and not Workbench?

Workbench stops any query after 30 seconds by default, and the 311 steps take longer. It also handles the file paths in `load_raw_data.sql` differently. Workbench is still great for looking at the tables once they're built.

## The tables

| Table | What it holds |
|---|---|
| `owner_group` | Owners that share a mailing address, to catch one landlord using several LLCs |
| `owner` | Each owner name and their mailing address |
| `parcel` | Each property and who owns it |
| `address` | Every official city address. The other tables connect through this one |
| `complaint_category` | Sorts 311 complaint types into heat, pests, water, trash, and so on |
| `violation` | Code violations, linked to addresses and parcels |
| `service_request` | 311 complaints, linked to addresses |
| `permit` | Building permits, linked to parcels |
| `building_flag` | Warnings like 3+ heat complaints in 2 years, or open violations |

`v_owner_portfolio` is a view showing each owner group's number of properties, violations, and flagged properties.

## Troubleshooting

- **`mysql: command not found`**: see step 0. On Windows, use the full path: `"C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe"`.
- **Error 2068 or 3948 (LOAD DATA LOCAL INFILE)**: you left out `--local-infile=1` in step 2.
- **"File not found" or "Errcode: 2" on a CSV**: you're not in the project folder, or step 1 didn't finish.
- **Error 1146 (table doesn't exist)**: a step was skipped. Run steps 2 and 3 in order.
