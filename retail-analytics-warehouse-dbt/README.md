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

## Data Model & Grain Reference

| Model / Snapshot | Schema | Materialization | Grain | Key Notes |
| :--- | :--- | :--- | :--- | :--- |
| `snp_customers` | `snapshots` | `snapshot` (SCD2) | 1 row per `customer_id` + version (`dbt_scd_id`) | Tracks `customer_city` & `loyalty_tier` via `strategy='check'` |
| `dim_customers` | `marts` | `table` | 1 row per `customer_sk` (`dbt_scd_id`) | Enriches `snp_customers` with `int_customer_order_history` |
| `dim_products` | `marts` | `table` | 1 row per `product_id` | Product catalog attributes |
| `dim_date` | `marts` | `table` | 1 row per `date_day` (`date_key`) | Calendar spine (2024–2027) |
| `fct_orders` | `marts` | `incremental` (`merge`) | 1 row per `order_id` | 3-day lookback window; point-in-time join to `snp_customers` |
| `fct_order_items` | `marts` | `incremental` (`merge`) | 1 row per `order_id` + `order_item_seq` | Line-item grain; prevents order-level fan-out |

### Point-in-Time SCD Type-2 Join
`fct_orders` joins to `snp_customers` using `order_created_at >= dbt_valid_from AND order_created_at < COALESCE(dbt_valid_to, '9999-12-31')` (with a `COALESCE(c.dbt_scd_id, md5(o.customer_id))` fallback) so historical orders preserve the customer's `loyalty_tier` and `customer_city` at the time of purchase.

## Key Engineering Decisions

- **Idempotent Ingestion (`load_to_warehouse.py`):** Deletes by `batch_date` before inserting Parquet batches into DuckDB `raw.*` tables, ensuring re-runs never duplicate raw rows.
- **Incremental `merge` with 3-Day Lookback (`fct_orders`, `fct_order_items`):** Captures late-arriving order status updates (e.g., cancellations or refunds) without full-table rebuilds, and uses `on_schema_change='append_new_columns'`.
- **Fan-Out Prevention (`int_order_payments_pivoted`):** Pivots split payments (`upi`, `credit_card`, `wallet`, `debit_card`) to order grain before joining to `fct_orders`.
- **Clean Schema Naming (`generate_schema_name.sql`):** Routes models directly into `staging`, `marts`, and `snapshots` schemas without target-prefixed names.

## CI/CD & Data Quality

- **GitHub Actions (`.github/workflows/dbt_ci.yml`):** Triggers on `push` and `pull_request` to `main` with `pip` caching, runs `dbt deps`, ingests an initial 3-day batch, runs `dbt build --target ci`, ingests a 4th day to test incremental `merge` idempotency, and runs `dbt docs generate`.
- **Automated Tests (31+ checks):** `unique`, `not_null`, `relationships` (`fct_orders.customer_id` → `dim_customers.customer_id`), `accepted_values` (`placed`, `shipped`, `delivered`, `cancelled`, `returned`), and custom singular test `assert_order_total_matches_payments.sql` (verifies delivered orders match payments within ₹1 tolerance).

## Quickstart & Environment Setup

Local data (`data/`), virtual environments (`.venv/`), and dbt build artifacts (`dbt_project/target/`, `dbt_project/dbt_packages/`, `dbt_project/logs/`) are gitignored. Set `DBT_DUCKDB_PATH` to override the default DuckDB path (`../data/retail_warehouse.duckdb`).

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt

# 1. Generate 3 days of incremental raw data
python ingestion/generate_daily_data.py --batch-date 2026-01-01 --days 3 --orders-per-day 40

# 2. Idempotently load raw Parquet into DuckDB
python ingestion/load_to_warehouse.py

# 3. Install dbt packages, build models/snapshots/tests, and generate docs
cd dbt_project
dbt deps --profiles-dir .
dbt build --profiles-dir .
dbt docs generate --profiles-dir .
```

## Visual Proof

- **dbt Docs Lineage Graph (DAG):** *(Add screenshot of `dbt docs serve` showing `raw` → `staging` → `intermediate` → `marts`)*
- **dbt Build Output:** *(Add screenshot of `dbt build` passing all 42+ checks)*
- **GitHub Actions CI:** *(Add screenshot of green `dbt CI` workflow run on a Pull Request)*
