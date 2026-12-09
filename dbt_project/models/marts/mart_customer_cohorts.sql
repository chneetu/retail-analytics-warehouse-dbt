with customers as (
    select
        customer_id,
        loyalty_tier,
        first_order_at
    from {{ ref('dim_customers') }}
    where is_current_record = true
      and first_order_at is not null
),

orders as (
    select
        customer_id,
        order_id,
        gross_order_amount,
        net_revenue_amount
    from {{ ref('fct_orders') }}
)

select
    cast(date_trunc('month', c.first_order_at) as date) as cohort_month,
    c.loyalty_tier,
    count(distinct c.customer_id) as cohort_customers,
    count(distinct o.order_id) as total_orders,
    sum(o.gross_order_amount) as total_gross_revenue,
    sum(o.net_revenue_amount) as total_net_revenue,
    round(sum(o.net_revenue_amount) / nullif(count(distinct c.customer_id), 0), 2) as avg_customer_ltv,
    current_timestamp as dbt_updated_at
from customers c
left join orders o
    on c.customer_id = o.customer_id
group by 1, 2
