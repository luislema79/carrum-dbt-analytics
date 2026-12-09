-- Fails when revenue component amounts are missing or do not reconcile within one cent.
select *
from {{ ref('fct_revenue') }}
where (
    revenue_component = 'CASE_RATE'
    and rate_usd is not null
    and (
        gross_amount_usd is null
        or discount_amount_usd is null
        or revenue_usd is null
        or abs(revenue_usd - (gross_amount_usd - discount_amount_usd)) > 0.01
    )
)
or (
    revenue_component = 'PLATFORM_FEE'
    and (
        rate_usd is null
        or gross_amount_usd is null
        or discount_amount_usd is null
        or revenue_usd is null
        or abs(revenue_usd - (gross_amount_usd - discount_amount_usd)) > 0.01
    )
)
or (
    revenue_component = 'ADJUSTMENT'
    and (
        adjustment_usd is null
        or revenue_usd is null
        or abs(revenue_usd - adjustment_usd) > 0.01
    )
)
