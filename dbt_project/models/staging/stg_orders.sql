with source as (
    select * from {{ source('raw', 'orders') }}
),

deduplicated as (
    select
        cast(order_id as varchar) as order_id,
        cast(customer_id as varchar) as customer_id,
        lower(trim(cast(order_status as varchar))) as order_status,
        cast(order_created_at as timestamptz) as order_created_at,
        cast(updated_at as timestamptz) as order_updated_at,
        cast(batch_date as date) as batch_date,
        row_number() over (
            partition by order_id
            order by cast(updated_at as timestamptz) desc
        ) as row_num
    from source
)

select
    order_id,
    customer_id,
    order_status,
    order_created_at,
    order_updated_at,
    batch_date
from deduplicated
where row_num = 1
