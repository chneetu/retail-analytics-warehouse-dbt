with orders as (
    select * from {{ ref('stg_orders') }}
),

payments as (
    select * from {{ ref('int_order_payments_pivoted') }}
)

select
    o.customer_id,
    min(o.order_created_at) as first_order_at,
    max(o.order_created_at) as most_recent_order_at,
    count(distinct o.order_id) as lifetime_order_count,
    coalesce(sum(case when o.order_status = 'delivered' then p.total_paid_amount else 0 end), 0) as lifetime_delivered_spend
from orders o
left join payments p
    on o.order_id = p.order_id
group by o.customer_id
