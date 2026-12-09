# Omnichannel Retail & E-Commerce Analytics Warehouse (`retail-analytics-warehouse-dbt`)

An end-to-end **ELT Data Warehouse** built with **Python**, **DuckDB**, **dbt Core**, and **GitHub Actions CI/CD**.

## Architecture

```text
Python Ingestion (Parquet) ──▶ DuckDB (raw schema)
                                   │
                                   ▼
                         dbt Staging (views)
                    (dedup, UTC cast, snake_case)
                                   │
                                   ▼
                      dbt Intermediate (ephemeral)
                    (payment pivoting, order history)
                                   │
                    ┌──────────────┴──────────────┐
                    ▼                             ▼
           dbt Snapshots                    dbt Marts (tables)
        (snp_customers SCD2)          (fct_orders, fct_order_items,
                                       dim_customers, dim_products, dim_date)
                                                  │
                                                  ▼
                                      GitHub Actions CI/CD
                                   (dbt build on every PR)
```

## Key Engineering Decisions

- **Idempotent Ingestion (`load_to_warehouse.py`):** Deletes by `batch_date` before inserting Parquet batches into DuckDB `raw.*` tables, ensuring re-runs never duplicate raw rows.
- **Incremental `merge` with 3-Day Lookback (`fct_orders`, `fct_order_items`):** Captures late-arriving order status updates (e.g., cancellations or refunds) without full-table rebuilds.
- **Fan-Out Prevention (`int_order_payments_pivoted`):** Pivots split payments (`upi`, `credit_card`, `wallet`, `debit_card`) to order grain before joining to `fct_orders`.
- **SCD Type-2 Point-in-Time Accuracy (`snp_customers` + `dim_customers`):** Tracks `customer_city` and `loyalty_tier` changes over time and joins `fct_orders` to the customer record active at `order_created_at`.
- **Automated Data Quality:** Schema tests (`unique`, `not_null`, `relationships`, `accepted_values`) plus a custom singular reconciliation test (`assert_order_total_matches_payments.sql`).

## Quickstart

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt

# 1. Generate 3 days of incremental raw data
python ingestion/generate_daily_data.py --batch-date 2026-01-01 --days 3 --orders-per-day 40

# 2. Idempotently load raw Parquet into DuckDB
python ingestion/load_to_warehouse.py

# 3. Run dbt models, snapshots, and tests
cd dbt_project
dbt build --profiles-dir .
```
