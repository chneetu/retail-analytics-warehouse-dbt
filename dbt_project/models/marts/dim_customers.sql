with snapshots as (
    select * from {{ ref('snp_customers') }}
),

order_history as (
    select * from {{ ref('int_customer_order_history') }}
)

select
    s.dbt_scd_id as customer_sk,
    s.customer_id,
    s.customer_name,
    s.customer_email,
    s.customer_city,
    s.customer_state,
    s.loyalty_tier,
    s.dbt_valid_from as valid_from,
    s.dbt_valid_to as valid_to,
    (s.dbt_valid_to is null) as is_current_record,
    coalesce(h.lifetime_order_count, 0) as lifetime_order_count,
    coalesce(h.lifetime_delivered_spend, 0) as lifetime_delivered_spend,
    h.first_order_at,
    h.most_recent_order_at
from snapshots s
left join order_history h
    on s.customer_id = h.customer_id
