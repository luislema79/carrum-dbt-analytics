-- Rule 3: normalize human-entered discounts here; fct_revenue applies them to gross fee revenue.
-- Keep episode projections as whole-window counts; pacing prorates them downstream.
with source as (
    select * from {{ ref('contract_fee_schedule') }}
),
typed as (
    select
        nullif(trim(fee_id), '') as fee_id,
        nullif(trim(program_id), '') as program_id,
        upper(nullif(trim(fee_type), '')) as fee_type,
        try_cast(nullif(trim(rate), '') as decimal(18, 2)) as rate_usd,
        -- The contract projection is a whole-window count; pacing is prorated downstream.
        try_cast(nullif(trim(projected_episodes), '') as integer) as projected_episodes,
        try_cast(nullif(trim(discount_pct), '') as decimal(9, 6)) as discount_pct_raw,
        try_cast(nullif(trim(effective_start), '') as date) as effective_start,
        try_cast(nullif(trim(effective_end), '') as date) as effective_end
    from source
)

select
    *,
    case
        when discount_pct_raw is null then 0::decimal(9, 6)
        -- Rule 3 assumption: abs(value) <= 1 is a fraction; larger values are percentage points.
        -- Thus 0.05 and 5.0 both mean 5%; blanks mean 0%, and 1.0 means 100%.
        when abs(discount_pct_raw) <= 1 then discount_pct_raw
        else discount_pct_raw / 100
    end as discount_fraction
from typed
