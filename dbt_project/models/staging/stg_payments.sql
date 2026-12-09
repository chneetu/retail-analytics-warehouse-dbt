with source as (
    select * from {{ source('raw', 'payments') }}
),

deduplicated as (
    select
        cast(payment_id as varchar) as payment_id,
        cast(order_id as varchar) as order_id,
        cast(payment_seq as integer) as payment_seq,
        lower(trim(cast(payment_method as varchar))) as payment_method,
        cast(payment_amount as decimal(12, 2)) as payment_amount,
        lower(trim(cast(payment_status as varchar))) as payment_status,
        cast(paid_at as timestamptz) as paid_at,
        cast(batch_date as date) as batch_date,
        row_number() over (
            partition by payment_id
            order by cast(paid_at as timestamptz) desc
        ) as row_num
    from source
)

select
    payment_id,
    order_id,
    payment_seq,
    payment_method,
    payment_amount,
    payment_status,
    paid_at,
    batch_date
from deduplicated
where row_num = 1
