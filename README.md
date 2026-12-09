# Omnichannel Retail & E-Commerce Analytics Warehouse

![Python](https://img.shields.io/badge/Python-3.12-3776AB?logo=python&logoColor=white)
![DuckDB](https://img.shields.io/badge/DuckDB-Warehouse-FFF000?logo=duckdb&logoColor=black)
![dbt Core](https://img.shields.io/badge/dbt%20Core-Transformations-FF694B?logo=dbt&logoColor=white)
![GitHub Actions](https://img.shields.io/badge/GitHub%20Actions-CI%2FCD-2088FF?logo=githubactions&logoColor=white)

An end-to-end **ELT Data Warehouse** for omnichannel retail built with **Python**, **DuckDB**, **dbt Core**, and **GitHub Actions**. Designed to reflect production analytics engineering practices—including idempotent ingestion, Kimball dimensional modeling, incremental merges with late-arriving data handling, SCD Type-2 historical tracking, automated data quality assertions, and pull-request CI/CD.

---

## Table of Contents

- [Architecture](#architecture)
- [Data Model & Grain Reference](#data-model--grain-reference)
- [Key Engineering Decisions](#key-engineering-decisions)
- [CI/CD & Data Quality](#cicd--data-quality)
- [Quickstart & Environment Setup](#quickstart--environment-setup)
- [Visual Proof & Artifacts](#visual-proof--artifacts)

---

## Architecture

```text
  Python Ingestion (Parquet)
              │
              ▼
   DuckDB (raw.* schemas)
              │
              ▼
    dbt Staging (views)
  (dedup, UTC cast, snake_case)
              │
              ▼
  dbt Intermediate (ephemeral)
(payment pivoting, order history)
              │
      ┌───────┴───────┐
      ▼               ▼
 dbt Snapshots    dbt Marts (tables)
(snp_customers)  (fct_orders, fct_order_items,
                  dim_customers, dim_products, dim_date)
                      │
                      ▼
            GitHub Actions CI/CD
        (dbt deps, dbt build, docs generate)
```

---

## Data Model & Grain Reference

| Model / Snapshot | Schema | Materialization | Grain | Key Notes |
| :--- | :--- | :--- | :--- | :--- |
| `snp_customers` | `snapshots` | `snapshot` (SCD2) | 1 row per `customer_id` + version (`dbt_scd_id`) | Tracks `customer_city` and `loyalty_tier` via `strategy='check'` |
| `dim_customers` | `marts` | `table` | 1 row per `customer_sk` (`dbt_scd_id`) | Enriches `snp_customers` with `int_customer_order_history` |
| `dim_products` | `marts` | `table` | 1 row per `product_id` | Product catalog attributes |
| `dim_date` | `marts` | `table` | 1 row per `date_day` (`date_key`) | Calendar spine (`2024–2027`) |
| `fct_orders` | `marts` | `incremental` (`merge`) | 1 row per `order_id` | 3-day lookback window; point-in-time join to `snp_customers` |
| `fct_order_items` | `marts` | `incremental` (`merge`) | 1 row per `order_id` + `order_item_seq` | Line-item grain; prevents order-level fan-out |

### Point-in-Time SCD Type-2 Join

`fct_orders` joins to `snp_customers` using a half-open validity window anchored to `order_created_at`:

```sql
on o.customer_id = c.customer_id
and o.order_created_at >= c.dbt_valid_from
and o.order_created_at < coalesce(c.dbt_valid_to, cast('9999-12-31 23:59:59+00:00' as timestamptz))
```

Using `coalesce(c.dbt_scd_id, md5(o.customer_id))` as a fallback ensures orders preserve historical `loyalty_tier` and `customer_city` values at purchase time while avoiding dropped rows on edge cases.

---

## Key Engineering Decisions

- **Idempotent Ingestion (`load_to_warehouse.py`):** Deletes or replaces records by `batch_date` before inserting Parquet batches into DuckDB `raw.*` tables so re-runs and backfills never duplicate raw rows.
- **Incremental `merge` with 3-Day Lookback (`fct_orders`, `fct_order_items`):** Captures late-arriving order status updates (such as cancellations, refunds, or delayed settlements) without rebuilding full tables, paired with `on_schema_change='append_new_columns'`.
- **Fan-Out Prevention (`int_order_payments_pivoted`):** Pivots split payment methods (`upi`, `credit_card`, `wallet`, `debit_card`) to the `order_id` grain before joining to `fct_orders`, preventing duplicate order revenue.
- **Clean Schema Naming (`generate_schema_name.sql`):** Routes models cleanly into `staging`, `marts`, and `snapshots` schemas rather than target-prefixed names.

---

## CI/CD & Data Quality

- **GitHub Actions (`.github/workflows/dbt_ci.yml`):** Runs on `push` and `pull_request` to `main` with `pip` caching, installs packages (`dbt deps`), generates a sample 3-day batch, runs `dbt build --target ci`, ingests a 4th day to verify incremental `merge` idempotency, and runs `dbt docs generate`.
- **Automated Assertions (31+ checks):** Enforces `unique`, `not_null`, `relationships` (`fct_orders.customer_id` → `dim_customers.customer_id`), `accepted_values` (`placed`, `shipped`, `delivered`, `cancelled`, `returned`), and a custom singular reconciliation test (`assert_order_total_matches_payments.sql`) verifying delivered orders match payment totals within a ₹1 tolerance.

---

## Quickstart & Environment Setup

Local data (`data/`), virtual environments (`.venv/`), and dbt artifacts (`dbt_project/target/`, `dbt_project/dbt_packages/`, `dbt_project/logs/`) are ignored via `.gitignore`. Override the default DuckDB path (`../data/retail_warehouse.duckdb`) anytime using `DBT_DUCKDB_PATH`.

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

---

## Visual Proof & Artifacts

> *Replace the placeholders below with screenshots or links once captured from your local run and GitHub Actions.*

- **dbt Docs Lineage Graph (DAG):** `<!-- ![dbt Lineage Graph](docs/lineage_dag.png) -->` — Lineage from `raw` → `staging` → `intermediate` → `snapshots` & `marts`.
- **dbt Build Output:** `<!-- ![dbt Build Output](docs/dbt_build_pass.png) -->` — Terminal output showing passing models, snapshots, and data quality tests.
- **GitHub Actions CI:** `<!-- ![GitHub Actions CI](docs/github_ci_pass.png) -->` — Green check on a merged pull request to `main`.