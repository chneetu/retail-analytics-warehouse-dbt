{% snapshot snp_customers %}

{{
    config(
        target_schema='snapshots',
        unique_key='customer_id',
        strategy='check',
        check_cols=['customer_city', 'loyalty_tier'],
        invalidate_hard_deletes=True
    )
}}

select
    customer_id,
    customer_name,
    customer_email,
    customer_city,
    customer_state,
    loyalty_tier,
    updated_at
from {{ ref('stg_customers') }}

{% endsnapshot %}
