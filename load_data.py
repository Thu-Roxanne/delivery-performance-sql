"""Load the Olist CSV files into a SQLite database, unchanged and as text.

Usage: python load_data.py <folder with the CSV files> <database file>
Cleaning happens later, in SQL, so every change to the data is visible there.
"""
import csv
import sqlite3
import sys
from pathlib import Path

FILES = [
    "olist_orders_dataset",
    "olist_order_items_dataset",
    "olist_order_reviews_dataset",
    "olist_customers_dataset",
    "olist_sellers_dataset",
]
# Free-text review comments are not used in this analysis.
SKIP_COLUMNS = {"review_comment_title", "review_comment_message"}

csv_folder, db_file = Path(sys.argv[1]), sys.argv[2]
con = sqlite3.connect(db_file)

for table in FILES:
    with open(csv_folder / f"{table}.csv", encoding="utf-8-sig", newline="") as f:
        reader = csv.reader(f)
        header = next(reader)
        keep = [i for i, name in enumerate(header) if name not in SKIP_COLUMNS]
        columns = ", ".join(f"{header[i]} TEXT" for i in keep)
        marks = ", ".join("?" for _ in keep)
        con.execute(f"DROP TABLE IF EXISTS {table}")
        con.execute(f"CREATE TABLE {table} ({columns})")
        con.executemany(
            f"INSERT INTO {table} VALUES ({marks})",
            ([row[i] for i in keep] for row in reader),
        )
    rows = con.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0]
    print(f"{table}: {rows:,} rows")

con.commit()
con.close()
