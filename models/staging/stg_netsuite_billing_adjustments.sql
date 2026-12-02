-- Remove exact duplicate extracts and normalize supported billing-month formats.
with source as (
    select distinct * from {{ ref('netsuite_billing_adjustments') }}
),
cleaned as (
    select
        nullif(trim(memo_id), '') as memo_id,
        nullif(trim(program_id), '') as program_id,
        trim(billing_month) as billing_month_raw,
        try_cast(nullif(trim(adjustment_usd), '') as decimal(18, 2)) as adjustment_usd,
        nullif(trim(reason), '') as reason,
        try_cast(nullif(trim(posted_date), '') as date) as posted_date
    from source
)

select
    *,
    -- Billing month has no day, so normalize supported formats to the first of the month.
    case
        when regexp_matches(billing_month_raw, '^[0-9]{4}-[0-9]{1,2}$') then
            make_date(
                cast(split_part(billing_month_raw, '-', 1) as integer),
                cast(split_part(billing_month_raw, '-', 2) as integer),
                1
            )
        when regexp_matches(billing_month_raw, '^[0-9]{1,2}/[0-9]{4}$') then
            make_date(
                cast(split_part(billing_month_raw, '/', 2) as integer),
                cast(split_part(billing_month_raw, '/', 1) as integer),
                1
            )
        else null
    end as billing_month
from cleaned
