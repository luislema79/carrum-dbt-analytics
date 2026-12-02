-- Assemble revenue components at account-month grain, including zero-revenue months.
with params as (
    select
        cast('{{ var("as_of_date") }}' as date) as as_of_date,
        cast('{{ var("report_start_month") }}' as date) as report_start_month,
        cast('{{ var("report_end_month") }}' as date) as report_end_month
),
report_months as (
    -- Generate the inclusive month-start dates configured for this reporting window.
    select month_start::date as report_month
    from params,
    lateral generate_series(
        params.report_start_month,
        params.report_end_month,
        interval '1 month'
    ) as months(month_start)
),
case_components as (
    -- Aggregate eligible episode-level amounts to account-month grain.
    select
        account_id,
        report_month,
        sum(gross_case_revenue_usd) as case_rate_gross_usd,
        sum(case_discount_usd) as case_discount_usd,
        sum(case_revenue_usd) as case_revenue_usd,
        0::decimal(18, 2) as platform_fee_gross_usd,
        0::decimal(18, 2) as platform_discount_usd,
        0::decimal(18, 2) as platform_fee_revenue_usd,
        0::decimal(18, 2) as adjustments_usd
    from {{ ref('int_case_rate_revenue') }}
    group by account_id, report_month
),
platform_components as (
    -- Rule 2: recognize the full gross rate each effective calendar month, independent of episodes.
    select
        coalesce(p.account_id, 'UNMAPPED') as account_id,
        m.report_month,
        0::decimal(18, 2) as case_rate_gross_usd,
        0::decimal(18, 2) as case_discount_usd,
        0::decimal(18, 2) as case_revenue_usd,
        f.rate_usd as platform_fee_gross_usd,
        -- Rule 3: apply the normalized fee-line discount to the gross monthly fee.
        round(f.rate_usd * f.discount_fraction, 2) as platform_discount_usd,
        round(f.rate_usd * (1 - f.discount_fraction), 2) as platform_fee_revenue_usd,
        0::decimal(18, 2) as adjustments_usd
    from {{ ref('stg_contract_fee_schedule') }} f
    left join {{ ref('dim_program') }} p
        on f.program_id = p.program_id
    cross join params
    join report_months m
        -- Each month intersecting the fee's effective window receives the full monthly rate.
        on m.report_month between date_trunc('month', f.effective_start)::date
            and date_trunc('month', f.effective_end)::date
    where f.fee_type = 'PLATFORM_FEE'
      and f.effective_start <= params.as_of_date
),
adjustment_components as (
    -- Rule 4: assign adjustments to their program and billing month, after fee discounts.
    select
        coalesce(p.account_id, 'UNMAPPED') as account_id,
        date_trunc('month', a.billing_month)::date as report_month,
        0::decimal(18, 2) as case_rate_gross_usd,
        0::decimal(18, 2) as case_discount_usd,
        0::decimal(18, 2) as case_revenue_usd,
        0::decimal(18, 2) as platform_fee_gross_usd,
        0::decimal(18, 2) as platform_discount_usd,
        0::decimal(18, 2) as platform_fee_revenue_usd,
        a.adjustment_usd as adjustments_usd
    from {{ ref('int_adjustments_as_of') }} a
    left join {{ ref('dim_program') }} p
        on a.program_id = p.program_id
    cross join params
    where a.billing_month is not null
      and a.billing_month <= params.as_of_date
      and date_trunc('month', a.billing_month)::date
          between params.report_start_month and params.report_end_month
),
components as (
    -- Stack case, platform, and adjustment amounts before monthly aggregation.
    select * from case_components
    union all
    select * from platform_components
    union all
    select * from adjustment_components
),
monthly_totals as (
    -- Sum each revenue component at account-month grain; discounts are already applied.
    select
        account_id,
        report_month,
        sum(case_rate_gross_usd) as case_rate_gross_usd,
        sum(case_discount_usd) as case_discount_usd,
        sum(case_revenue_usd) as case_revenue_usd,
        sum(platform_fee_gross_usd) as platform_fee_gross_usd,
        sum(platform_discount_usd) as platform_discount_usd,
        sum(platform_fee_revenue_usd) as platform_fee_revenue_usd,
        sum(adjustments_usd) as adjustments_usd
    from components
    group by account_id, report_month
),
accounts as (
    -- Keep mapped accounts even without revenue, plus the explicit unmapped bucket if present.
    select distinct account_id
    from {{ ref('dim_program') }}
    where account_id is not null
    union
    select distinct account_id
    from monthly_totals
    where account_id = 'UNMAPPED'
)

select
    e.account_id,
    coalesce(a.account_name, 'UNMAPPED / UNATTRIBUTED') as account_name,
    m.report_month,
    coalesce(t.case_rate_gross_usd, 0) as case_rate_gross_usd,
    coalesce(t.case_discount_usd, 0) as case_discount_usd,
    coalesce(t.case_revenue_usd, 0) as case_revenue_usd,
    coalesce(t.platform_fee_gross_usd, 0) as platform_fee_gross_usd,
    coalesce(t.platform_discount_usd, 0) as platform_discount_usd,
    coalesce(t.platform_fee_revenue_usd, 0) as platform_fee_revenue_usd,
    coalesce(t.adjustments_usd, 0) as adjustments_usd,
    -- Rule 4: add adjustments after net case-rate and platform-fee revenue.
    round(
        coalesce(t.case_revenue_usd, 0)
        + coalesce(t.platform_fee_revenue_usd, 0)
        + coalesce(t.adjustments_usd, 0),
        2
    )::decimal(18, 2) as total_revenue_usd
from accounts e
-- Produce every account-month combination; missing component totals are zero-filled above.
cross join report_months m
left join monthly_totals t
    on e.account_id = t.account_id
    and m.report_month = t.report_month
left join {{ ref('dim_account') }} a
    on e.account_id = a.account_id
