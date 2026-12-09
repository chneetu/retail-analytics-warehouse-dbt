with source as (
    select * from {{ source('raw', 'order_items') }}
),

deduplicated as (
    select
        cast(order_id as varchar) as order_id,
        cast(order_item_seq as integer) as order_item_seq,
        cast(product_id as varchar) as product_id,
        cast(quantity as integer) as quantity,
        cast(unit_price as decimal(12, 2)) as unit_price,
        cast(freight_amount as decimal(12, 2)) as freight_amount,
        round(cast(quantity as decimal(12, 2)) * cast(unit_price as decimal(12, 2)) + cast(freight_amount as decimal(12, 2)), 2) as line_total_amount,
        cast(batch_date as date) as batch_date,
        row_number() over (
            partition by order_id, order_item_seq
            order by cast(batch_date as date) desc
        ) as row_num
    from source
)

select
    order_id,
    order_item_seq,
    product_id,
    quantity,
    unit_price,
    freight_amount,
    line_total_amount,
    batch_date
from deduplicated
where row_num = 1
