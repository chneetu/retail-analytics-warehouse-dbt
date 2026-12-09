with payments as (
    select * from {{ ref('stg_payments') }}
)

select
    order_id,
    count(distinct payment_id) as payment_count,
    sum(payment_amount) as total_paid_amount,
    sum(case when payment_method = 'upi' then payment_amount else 0 end) as upi_amount,
    sum(case when payment_method = 'credit_card' then payment_amount else 0 end) as credit_card_amount,
    sum(case when payment_method = 'wallet' then payment_amount else 0 end) as wallet_amount,
    sum(case when payment_method = 'debit_card' then payment_amount else 0 end) as debit_card_amount
from payments
group by order_id
