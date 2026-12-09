{{
    config(
        materialized='incremental',
        unique_key=['order_id', 'order_item_seq'],
        incremental_strategy='merge',
        on_schema_change='append_new_columns'
    )
}}

with items as (
    select * from {{ ref('stg_order_items') }}
),

orders as (
    select
        order_id,
        customer_id,
        order_status,
        order_created_at,
        order_updated_at
    from {{ ref('stg_orders') }}
    {% if is_incremental() %}
        where order_updated_at >= (
            select max(order_updated_at) - interval '3 days' from {{ this }}
        )
    {% endif %}
)

select
    md5(concat(i.order_id, '-', cast(i.order_item_seq as varchar))) as order_item_sk,
    i.order_id,
    i.order_item_seq,
    o.customer_id,
    i.product_id,
    o.order_status,
    o.order_created_at,
    o.order_updated_at,
    i.quantity,
    i.unit_price,
    i.freight_amount,
    i.line_total_amount
from items i
inner join orders o
    on i.order_id = o.order_id
