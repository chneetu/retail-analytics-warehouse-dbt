with source as (
    select * from {{ source('raw', 'products') }}
),

deduplicated as (
    select
        cast(product_id as varchar) as product_id,
        trim(cast(product_name as varchar)) as product_name,
        lower(trim(cast(category as varchar))) as category,
        cast(unit_price as decimal(12, 2)) as unit_price,
        cast(weight_grams as integer) as weight_grams,
        cast(batch_date as date) as batch_date,
        row_number() over (
            partition by product_id
            order by cast(batch_date as date) desc
        ) as row_num
    from source
)

select
    product_id,
    product_name,
    category,
    unit_price,
    weight_grams,
    batch_date
from deduplicated
where row_num = 1
