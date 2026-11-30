"""
Prints the column names and the first row of every CSV in data/raw/,
and saves the same thing to headers.txt so you can copy-paste it.

Run from your project folder:
    python show_headers.py
"""

import csv
from pathlib import Path

RAW_DIR = Path("data/raw")
OUT_FILE = Path("headers.txt")

lines = []
for path in sorted(RAW_DIR.glob("*.csv")):
    with open(path, newline="", encoding="utf-8", errors="replace") as f:
        reader = csv.reader(f)
        header = next(reader, [])
        first_row = next(reader, [])

    lines.append(f"=== {path.name} ({len(header)} columns) ===")
    for i, col in enumerate(header):
        value = first_row[i] if i < len(first_row) else ""
        if len(value) > 40:
            value = value[:40] + "..."
        lines.append(f"{i + 1:>3}. {col} = {value}")
    lines.append("")

if not lines:
    lines.append(f"No CSV files found in {RAW_DIR.resolve()}")

output = "\n".join(lines)
print(output)
OUT_FILE.write_text(output, encoding="utf-8")
print(f"\nSaved to {OUT_FILE.resolve()}")
