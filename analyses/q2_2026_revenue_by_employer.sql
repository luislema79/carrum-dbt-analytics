-- Apply one shared quarter window and close cutoff to the revenue components.
with params as (
    select
        cast('{{ var("as_of_date") }}' as date) as as_of_date,
        cast('{{ var("report_start_month") }}' as date) as report_start_month,
        cast('{{ var("report_end_month") }}' as date) as report_end_month
),
-- Select discounted case and platform revenue within the report window and cutoff.
fee_revenue as (
    select
        r.account_id,
        r.report_month,
        r.revenue_component,
        r.revenue_usd
    from PUBLISH.fct_revenue r
    cross join params
    where r.revenue_component in ('CASE_RATE', 'PLATFORM_FEE')
      and r.report_month between params.report_start_month and params.report_end_month
      and (
          (
              r.revenue_component = 'CASE_RATE'
              and r.surgery_date is not null
              and r.surgery_date <= params.as_of_date
              and r.rate_usd is not null
          )
          or (
              r.revenue_component = 'PLATFORM_FEE'
              and r.report_month <= date_trunc('month', params.as_of_date)::date
              and r.effective_start <= params.as_of_date
          )
      )
),
-- Keep the latest adjustment posting per memo, or per event when memo_id is null, through the cutoff.
adjustments_as_of as (
    select
        a.memo_id,
        a.revenue_event_id,
        a.program_id,
        a.billing_month,
        a.posted_date,
        a.adjustment_usd
    from PUBLISH.fct_revenue a
    cross join params
    where a.revenue_component = 'ADJUSTMENT'
      and a.posted_date <= params.as_of_date
    qualify row_number() over (
        -- Group memo revisions together; fall back to the event key so NULL memo IDs do not share one partition.
        partition by coalesce(a.memo_id, a.revenue_event_id)
        order by
            a.posted_date desc,
            a.program_id,
            a.billing_month,
            a.adjustment_usd desc,
            a.revenue_event_id
    ) = 1
),
-- Aggregate eligible adjustments by program and billing month before mapping them to accounts.
adjustment_revenue as (
    select
        coalesce(p.account_id, 'UNMAPPED') as account_id,
        date_trunc('month', a.billing_month)::date as report_month,
        'ADJUSTMENT' as revenue_component,
        sum(a.adjustment_usd) as revenue_usd
    from adjustments_as_of a
    cross join params
    left join PUBLISH.dim_program p
        on a.program_id = p.program_id
    where a.billing_month between params.report_start_month and params.report_end_month
    group by
        a.program_id,
        coalesce(p.account_id, 'UNMAPPED'),
        date_trunc('month', a.billing_month)::date
),
-- Combine discounted fee revenue with selected adjustments before calculating account totals.
selected_revenue as (
    select * from fee_revenue
    union all
    select * from adjustment_revenue
),
-- Pivot the selected component rows into monthly and Q2 totals at account grain.
account_totals as (
    select
        account_id,
        round(sum(case when report_month = date '2026-04-01' and revenue_component = 'CASE_RATE' then revenue_usd else 0 end), 2) as april_case_revenue_usd,
        round(sum(case when report_month = date '2026-04-01' and revenue_component = 'PLATFORM_FEE' then revenue_usd else 0 end), 2) as april_platform_fee_usd,
        round(sum(case when report_month = date '2026-04-01' and revenue_component = 'ADJUSTMENT' then revenue_usd else 0 end), 2) as april_adjustments_usd,
        round(sum(case when report_month = date '2026-04-01' then revenue_usd else 0 end), 2) as april_total_revenue_usd,
        round(sum(case when report_month = date '2026-05-01' and revenue_component = 'CASE_RATE' then revenue_usd else 0 end), 2) as may_case_revenue_usd,
        round(sum(case when report_month = date '2026-05-01' and revenue_component = 'PLATFORM_FEE' then revenue_usd else 0 end), 2) as may_platform_fee_usd,
        round(sum(case when report_month = date '2026-05-01' and revenue_component = 'ADJUSTMENT' then revenue_usd else 0 end), 2) as may_adjustments_usd,
        round(sum(case when report_month = date '2026-05-01' then revenue_usd else 0 end), 2) as may_total_revenue_usd,
        round(sum(case when report_month = date '2026-06-01' and revenue_component = 'CASE_RATE' then revenue_usd else 0 end), 2) as june_case_revenue_usd,
        round(sum(case when report_month = date '2026-06-01' and revenue_component = 'PLATFORM_FEE' then revenue_usd else 0 end), 2) as june_platform_fee_usd,
        round(sum(case when report_month = date '2026-06-01' and revenue_component = 'ADJUSTMENT' then revenue_usd else 0 end), 2) as june_adjustments_usd,
        round(sum(case when report_month = date '2026-06-01' then revenue_usd else 0 end), 2) as june_total_revenue_usd,
        round(sum(case when revenue_component = 'CASE_RATE' then revenue_usd else 0 end), 2) as q2_case_revenue_usd,
        round(sum(case when revenue_component = 'PLATFORM_FEE' then revenue_usd else 0 end), 2) as q2_platform_fee_usd,
        round(sum(case when revenue_component = 'ADJUSTMENT' then revenue_usd else 0 end), 2) as q2_adjustments_usd,
        round(sum(revenue_usd), 2) as q2_total_revenue_usd
    from selected_revenue
    group by account_id
),
-- Keep program accounts with no revenue and include any revenue-only accounts.
accounts as (
    select distinct account_id
    from PUBLISH.dim_program

    union

    select distinct account_id
    from selected_revenue
)
-- Return one row per account with its name and zero-filled monthly and Q2 totals.
select
    a.account_id,
    coalesce(d.account_name, 'UNMAPPED / UNATTRIBUTED') as account_name,
    coalesce(t.april_case_revenue_usd, 0::decimal(18, 2)) as april_case_revenue_usd,
    coalesce(t.april_platform_fee_usd, 0::decimal(18, 2)) as april_platform_fee_usd,
    coalesce(t.april_adjustments_usd, 0::decimal(18, 2)) as april_adjustments_usd,
    coalesce(t.april_total_revenue_usd, 0::decimal(18, 2)) as april_total_revenue_usd,
    coalesce(t.may_case_revenue_usd, 0::decimal(18, 2)) as may_case_revenue_usd,
    coalesce(t.may_platform_fee_usd, 0::decimal(18, 2)) as may_platform_fee_usd,
    coalesce(t.may_adjustments_usd, 0::decimal(18, 2)) as may_adjustments_usd,
    coalesce(t.may_total_revenue_usd, 0::decimal(18, 2)) as may_total_revenue_usd,
    coalesce(t.june_case_revenue_usd, 0::decimal(18, 2)) as june_case_revenue_usd,
    coalesce(t.june_platform_fee_usd, 0::decimal(18, 2)) as june_platform_fee_usd,
    coalesce(t.june_adjustments_usd, 0::decimal(18, 2)) as june_adjustments_usd,
    coalesce(t.june_total_revenue_usd, 0::decimal(18, 2)) as june_total_revenue_usd,
    coalesce(t.q2_case_revenue_usd, 0::decimal(18, 2)) as q2_case_revenue_usd,
    coalesce(t.q2_platform_fee_usd, 0::decimal(18, 2)) as q2_platform_fee_usd,
    coalesce(t.q2_adjustments_usd, 0::decimal(18, 2)) as q2_adjustments_usd,
    coalesce(t.q2_total_revenue_usd, 0::decimal(18, 2)) as q2_total_revenue_usd
from accounts a
left join PUBLISH.dim_account d
    on a.account_id = d.account_id
left join account_totals t
    on a.account_id = t.account_id
order by account_name
