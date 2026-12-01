select *
from {{ ref('fct_monthly_employer_revenue') }}
where abs(
    total_revenue_usd
    - (case_revenue_usd + platform_fee_revenue_usd + adjustments_usd)
) > 0.01
