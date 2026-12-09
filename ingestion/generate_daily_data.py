"""Generate realistic daily incremental e-commerce data (orders, items, payments, customers, products).

Simulates production edge cases:
- Duplicate order_id records with newer updated_at timestamps
- Multi-method split payments (UPI, credit_card, wallet, debit_card)
- Customer loyalty_tier upgrades and city changes for SCD Type-2 tracking
- Late-arriving order status updates across days
"""

from __future__ import annotations

import argparse
from datetime import datetime, timedelta, timezone
from pathlib import Path
import random
import uuid

from faker import Faker
import pandas as pd

fake = Faker("en_IN")
Faker.seed(42)
random.seed(42)

LOYALTY_TIERS = ["bronze", "silver", "gold", "platinum"]
ORDER_STATUSES = ["placed", "shipped", "delivered", "cancelled", "returned"]
PAYMENT_METHODS = ["upi", "credit_card", "wallet", "debit_card"]
PRODUCT_CATEGORIES = [
    "electronics",
    "fashion",
    "home_kitchen",
    "beauty",
    "books",
    "sports",
]


def _generate_products(n_products: int = 30) -> pd.DataFrame:
    """Create a deterministic catalog of products."""
    rows = []
    for i in range(1, n_products + 1):
        rows.append(
            {
                "product_id": f"PROD-{i:04d}",
                "product_name": f"{fake.word().title()} {fake.word().title()}",
                "category": PRODUCT_CATEGORIES[i % len(PRODUCT_CATEGORIES)],
                "unit_price": round(random.uniform(199.0, 4999.0), 2),
                "weight_grams": random.randint(100, 5000),
            }
        )
    return pd.DataFrame(rows)


def _generate_customers(
    n_customers: int, batch_dt: datetime, existing_customers: pd.DataFrame | None
) -> pd.DataFrame:
    """Generate new customers and mutate a subset of existing customers for SCD Type-2."""
    rows = []
    if existing_customers is not None and not existing_customers.empty:
        # Upgrade loyalty tier or change city for ~15% of existing customers
        sample = existing_customers.sample(frac=0.15, random_state=int(batch_dt.timestamp()))
        for _, cust in sample.iterrows():
            current_idx = LOYALTY_TIERS.index(cust["loyalty_tier"])
            new_tier = LOYALTY_TIERS[min(current_idx + 1, len(LOYALTY_TIERS) - 1)]
            rows.append(
                {
                    "customer_id": cust["customer_id"],
                    "customer_name": cust["customer_name"],
                    "customer_email": cust["customer_email"],
                    "customer_city": fake.city() if random.random() < 0.5 else cust["customer_city"],
                    "customer_state": cust["customer_state"],
                    "loyalty_tier": new_tier,
                    "updated_at": batch_dt.isoformat(),
                }
            )

    start_idx = 1 if existing_customers is None else len(existing_customers) + 1
    for i in range(start_idx, start_idx + n_customers):
        rows.append(
            {
                "customer_id": f"CUST-{i:05d}",
                "customer_name": fake.name(),
                "customer_email": fake.email(),
                "customer_city": fake.city(),
                "customer_state": fake.state(),
                "loyalty_tier": random.choices(LOYALTY_TIERS, weights=[0.5, 0.3, 0.15, 0.05])[0],
                "updated_at": batch_dt.isoformat(),
            }
        )
    return pd.DataFrame(rows)


def generate_batch(
    batch_date: str,
    output_dir: Path,
    n_orders: int = 50,
    n_new_customers: int = 15,
    existing_customers: pd.DataFrame | None = None,
) -> pd.DataFrame:
    """Generate one daily batch of raw Parquet files and return updated customer pool."""
    batch_dt = datetime.strptime(batch_date, "%Y-%m-%d").replace(tzinfo=timezone.utc)
    batch_dir = output_dir / batch_date
    batch_dir.mkdir(parents=True, exist_ok=True)

    products_df = _generate_products(30)
    customers_df = _generate_customers(n_new_customers, batch_dt, existing_customers)

    if existing_customers is not None and not existing_customers.empty:
        customer_pool = pd.concat([existing_customers, customers_df]).drop_duplicates(
            subset=["customer_id"], keep="last"
        )
    else:
        customer_pool = customers_df.copy()

    customer_ids = customer_pool["customer_id"].tolist()
    product_records = products_df.to_dict("records")

    orders_rows = []
    items_rows = []
    payments_rows = []

    for i in range(n_orders):
        order_id = f"ORD-{batch_date.replace('-', '')}-{i + 1:04d}"
        customer_id = random.choice(customer_ids)
        created_at = batch_dt + timedelta(
            hours=random.randint(0, 22), minutes=random.randint(0, 59)
        )
        status = random.choices(
            ORDER_STATUSES, weights=[0.15, 0.20, 0.55, 0.05, 0.05]
        )[0]
        updated_at = created_at + timedelta(minutes=random.randint(5, 90))

        orders_rows.append(
            {
                "order_id": order_id,
                "customer_id": customer_id,
                "order_status": status,
                "order_created_at": created_at.isoformat(),
                "updated_at": updated_at.isoformat(),
                "batch_date": batch_date,
            }
        )

        # Inject ~5% duplicate order_id with an older updated_at to test staging deduplication
        if i % 20 == 0:
            orders_rows.append(
                {
                    "order_id": order_id,
                    "customer_id": customer_id,
                    "order_status": "placed",
                    "order_created_at": created_at.isoformat(),
                    "updated_at": created_at.isoformat(),
                    "batch_date": batch_date,
                }
            )

        # 1 to 4 line items per order
        n_items = random.randint(1, 4)
        order_gross = 0.0
        for seq in range(1, n_items + 1):
            prod = random.choice(product_records)
            qty = random.randint(1, 3)
            item_price = prod["unit_price"]
            freight = round(random.uniform(25.0, 120.0), 2)
            line_total = round(item_price * qty + freight, 2)
            order_gross += line_total

            items_rows.append(
                {
                    "order_id": order_id,
                    "order_item_seq": seq,
                    "product_id": prod["product_id"],
                    "quantity": qty,
                    "unit_price": item_price,
                    "freight_amount": freight,
                    "batch_date": batch_date,
                }
            )

        # Split payment across 1 or 2 methods so total_paid == order_gross
        order_gross = round(order_gross, 2)
        if random.random() < 0.35:
            first_share = round(order_gross * random.uniform(0.3, 0.7), 2)
            second_share = round(order_gross - first_share, 2)
            methods = random.sample(PAYMENT_METHODS, 2)
            splits = [(methods[0], first_share), (methods[1], second_share)]
        else:
            splits = [(random.choice(PAYMENT_METHODS), order_gross)]

        for pay_seq, (method, amount) in enumerate(splits, start=1):
            payments_rows.append(
                {
                    "payment_id": f"PAY-{uuid.uuid4().hex[:10].upper()}",
                    "order_id": order_id,
                    "payment_seq": pay_seq,
                    "payment_method": method,
                    "payment_amount": amount,
                    "payment_status": "refunded" if status in ("cancelled", "returned") else "captured",
                    "paid_at": updated_at.isoformat(),
                    "batch_date": batch_date,
                }
            )

    products_df["batch_date"] = batch_date
    customers_df["batch_date"] = batch_date

    products_df.to_parquet(batch_dir / "products.parquet", index=False)
    customers_df.to_parquet(batch_dir / "customers.parquet", index=False)
    pd.DataFrame(orders_rows).to_parquet(batch_dir / "orders.parquet", index=False)
    pd.DataFrame(items_rows).to_parquet(batch_dir / "order_items.parquet", index=False)
    pd.DataFrame(payments_rows).to_parquet(batch_dir / "payments.parquet", index=False)

    print(f"[generate_daily_data] Generated batch {batch_date} -> {batch_dir}")
    return customer_pool


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate daily e-commerce raw data.")
    parser.add_argument(
        "--batch-date",
        default=datetime.now(timezone.utc).strftime("%Y-%m-%d"),
        help="Start batch date (YYYY-MM-DD).",
    )
    parser.add_argument(
        "--days",
        type=int,
        default=3,
        help="Number of consecutive daily batches to generate.",
    )
    parser.add_argument(
        "--orders-per-day",
        type=int,
        default=40,
        help="Number of orders per daily batch.",
    )
    parser.add_argument(
        "--output-dir",
        default="data/raw",
        help="Directory where raw Parquet batches are written.",
    )
    args = parser.parse_args()

    out_path = Path(args.output_dir)
    start_dt = datetime.strptime(args.batch_date, "%Y-%m-%d")

    customer_pool = None
    for offset in range(args.days):
        day_str = (start_dt + timedelta(days=offset)).strftime("%Y-%m-%d")
        customer_pool = generate_batch(
            batch_date=day_str,
            output_dir=out_path,
            n_orders=args.orders_per_day,
            n_new_customers=15 if offset == 0 else 5,
            existing_customers=customer_pool,
        )


if __name__ == "__main__":
    main()
