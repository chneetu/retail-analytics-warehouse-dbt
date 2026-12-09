with date_spine as (
    select
        cast(range as date) as date_day
    from range(date '2024-01-01', date '2027-12-31', interval 1 day)
)

select
    cast(strftime(date_day, '%Y%m%d') as integer) as date_key,
    date_day,
    extract(year from date_day) as year_number,
    extract(quarter from date_day) as quarter_number,
    extract(month from date_day) as month_number,
    strftime(date_day, '%B') as month_name,
    extract(day from date_day) as day_of_month,
    extract(dow from date_day) as day_of_week,
    strftime(date_day, '%A') as day_name,
    (extract(dow from date_day) in (0, 6)) as is_weekend
from date_spine
