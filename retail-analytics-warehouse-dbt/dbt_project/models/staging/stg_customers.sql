with source as (
    select * from {{ source('raw', 'customers') }}
),

deduplicated as (
    select
        cast(customer_id as varchar) as customer_id,
        trim(cast(customer_name as varchar)) as customer_name,
        lower(trim(cast(customer_email as varchar))) as customer_email,
        trim(cast(customer_city as varchar)) as customer_city,
        trim(cast(customer_state as varchar)) as customer_state,
        lower(trim(cast(loyalty_tier as varchar))) as loyalty_tier,
        cast(updated_at as timestamptz) as updated_at,
        cast(batch_date as date) as batch_date,
        row_number() over (
            partition by customer_id
            order by cast(updated_at as timestamptz) desc
        ) as row_num
    from source
)

select
    customer_id,
    customer_name,
    customer_email,
    customer_city,
    customer_state,
    loyalty_tier,
    updated_at,
    batch_date
from deduplicated
where row_num = 1
