{{
    config(
        materialized='incremental',
        unique_key='order_id',
        incremental_strategy='merge',
        on_schema_change='append_new_columns'
    )
}}

with orders as (
    select * from {{ ref('stg_orders') }}
    {% if is_incremental() %}
        -- 3-day lookback window to capture late-arriving status updates
        where order_updated_at >= (
            select max(order_updated_at) - interval '3 days' from {{ this }}
        )
    {% endif %}
),

order_totals as (
    select
        order_id,
        count(*) as item_count,
        sum(quantity) as total_units,
        sum(line_total_amount) as gross_order_amount
    from {{ ref('stg_order_items') }}
    group by order_id
),

payments as (
    select * from {{ ref('int_order_payments_pivoted') }}
),

customer_scd as (
    select * from {{ ref('snp_customers') }}
)

select
    o.order_id,
    o.customer_id,
    coalesce(c.dbt_scd_id, md5(o.customer_id)) as customer_sk,
    coalesce(c.loyalty_tier, 'unknown') as customer_loyalty_tier_at_order,
    coalesce(c.customer_city, 'unknown') as customer_city_at_order,
    cast(strftime(cast(o.order_created_at as date), '%Y%m%d') as integer) as order_date_key,
    o.order_status,
    o.order_created_at,
    o.order_updated_at,
    coalesce(ot.item_count, 0) as item_count,
    coalesce(ot.total_units, 0) as total_units,
    coalesce(ot.gross_order_amount, 0) as gross_order_amount,
    case
        when o.order_status in ('cancelled', 'returned') then coalesce(ot.gross_order_amount, 0)
        else 0
    end as refunded_amount,
    case
        when o.order_status = 'delivered' then coalesce(ot.gross_order_amount, 0)
        else 0
    end as net_revenue_amount,
    coalesce(p.total_paid_amount, 0) as total_paid_amount,
    coalesce(p.upi_amount, 0) as upi_amount,
    coalesce(p.credit_card_amount, 0) as credit_card_amount,
    coalesce(p.wallet_amount, 0) as wallet_amount,
    coalesce(p.debit_card_amount, 0) as debit_card_amount,
    coalesce(p.payment_count, 0) as payment_count,
    current_timestamp as dbt_updated_at
from orders o
left join order_totals ot
    on o.order_id = ot.order_id
left join payments p
    on o.order_id = p.order_id
left join customer_scd c
    on o.customer_id = c.customer_id
    and o.order_created_at >= c.dbt_valid_from
    and o.order_created_at < coalesce(c.dbt_valid_to, cast('9999-12-31 23:59:59+00:00' as timestamptz))
