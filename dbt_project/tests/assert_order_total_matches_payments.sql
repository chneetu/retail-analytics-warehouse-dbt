-- Custom singular test: fails if any delivered order has a discrepancy
-- between gross_order_amount and total_paid_amount beyond a 1.00 rounding tolerance.

select
    order_id,
    gross_order_amount,
    total_paid_amount,
    abs(gross_order_amount - total_paid_amount) as discrepancy
from {{ ref('fct_orders') }}
where order_status = 'delivered'
  and abs(gross_order_amount - total_paid_amount) > 1.00
