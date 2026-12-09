"""Idempotent loader that ingests raw Parquet batches into DuckDB raw schema.

Re-running this script for the same batch_date deletes existing rows for that
batch_date before inserting, guaranteeing zero duplicate raw rows.
"""

from __future__ import annotations

import argparse
from pathlib import Path

import duckdb

RAW_TABLES = ["customers", "products", "orders", "order_items", "payments"]


def load_batch(con: duckdb.DuckDBPyConnection, batch_dir: Path, batch_date: str) -> None:
    """Load all raw Parquet files for a single batch_date idempotently."""
    con.execute("CREATE SCHEMA IF NOT EXISTS raw;")

    for table in RAW_TABLES:
        parquet_path = batch_dir / f"{table}.parquet"
        if not parquet_path.exists():
            raise FileNotFoundError(f"Missing raw file: {parquet_path}")

        full_table = f"raw.{table}"
        con.execute(
            f"CREATE TABLE IF NOT EXISTS {full_table} AS "
            f"SELECT * FROM read_parquet('{parquet_path.as_posix()}') WHERE 1=0;"
        )
        con.execute(
            f"DELETE FROM {full_table} WHERE batch_date = ?;",
            [batch_date],
        )
        con.execute(
            f"INSERT INTO {full_table} SELECT * FROM read_parquet('{parquet_path.as_posix()}');"
        )
        count = con.execute(
            f"SELECT COUNT(*) FROM {full_table} WHERE batch_date = ?;", [batch_date]
        ).fetchone()[0]
        print(f"[load_to_warehouse] {full_table} ({batch_date}): {count} rows loaded")


def main() -> None:
    parser = argparse.ArgumentParser(description="Idempotently load raw Parquet into DuckDB.")
    parser.add_argument(
        "--raw-dir",
        default="data/raw",
        help="Root directory containing YYYY-MM-DD batch folders.",
    )
    parser.add_argument(
        "--db-path",
        default="data/retail_warehouse.duckdb",
        help="Path to DuckDB database file.",
    )
    parser.add_argument(
        "--batch-date",
        default=None,
        help="Optional specific batch_date (YYYY-MM-DD). Loads all batches if omitted.",
    )
    args = parser.parse_args()

    raw_root = Path(args.raw_dir)
    db_path = Path(args.db_path)
    db_path.parent.mkdir(parents=True, exist_ok=True)

    if args.batch_date:
        batch_dirs = [raw_root / args.batch_date]
    else:
        batch_dirs = sorted(p for p in raw_root.iterdir() if p.is_dir())

    if not batch_dirs:
        raise RuntimeError(f"No batch directories found in {raw_root}")

    with duckdb.connect(str(db_path)) as con:
        for b_dir in batch_dirs:
            load_batch(con, b_dir, b_dir.name)


if __name__ == "__main__":
    main()
