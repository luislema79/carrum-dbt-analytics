select
    employer_account_id,
    employer_name,
    round(sum(case when report_month = date '2026-04-01' then case_revenue_usd else 0 end), 2) as april_case_revenue_usd,
    round(sum(case when report_month = date '2026-04-01' then platform_fee_revenue_usd else 0 end), 2) as april_platform_fee_usd,
    round(sum(case when report_month = date '2026-04-01' then adjustments_usd else 0 end), 2) as april_adjustments_usd,
    round(sum(case when report_month = date '2026-04-01' then total_revenue_usd else 0 end), 2) as april_total_revenue_usd,
    round(sum(case when report_month = date '2026-05-01' then case_revenue_usd else 0 end), 2) as may_case_revenue_usd,
    round(sum(case when report_month = date '2026-05-01' then platform_fee_revenue_usd else 0 end), 2) as may_platform_fee_usd,
    round(sum(case when report_month = date '2026-05-01' then adjustments_usd else 0 end), 2) as may_adjustments_usd,
    round(sum(case when report_month = date '2026-05-01' then total_revenue_usd else 0 end), 2) as may_total_revenue_usd,
    round(sum(case when report_month = date '2026-06-01' then case_revenue_usd else 0 end), 2) as june_case_revenue_usd,
    round(sum(case when report_month = date '2026-06-01' then platform_fee_revenue_usd else 0 end), 2) as june_platform_fee_usd,
    round(sum(case when report_month = date '2026-06-01' then adjustments_usd else 0 end), 2) as june_adjustments_usd,
    round(sum(case when report_month = date '2026-06-01' then total_revenue_usd else 0 end), 2) as june_total_revenue_usd,
    round(sum(case_revenue_usd), 2) as q2_case_revenue_usd,
    round(sum(platform_fee_revenue_usd), 2) as q2_platform_fee_usd,
    round(sum(adjustments_usd), 2) as q2_adjustments_usd,
    round(sum(total_revenue_usd), 2) as q2_total_revenue_usd
from PUBLISH.fct_monthly_employer_revenue
where report_month between date '2026-04-01' and date '2026-06-01'
group by employer_account_id, employer_name
order by employer_name
