select
    product_id,
    product_name,
    category,
    unit_price,
    weight_grams
from {{ ref('stg_products') }}
