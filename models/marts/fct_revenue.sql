with latest_episode_events as (
    select
        e.episode_id,
        e.fee_id,
        e.surgery_date,
        e.episode_status,
        e.record_updated_at
    from {{ ref('stg_care_platform_episodes') }} e
    -- Rule 1: the latest episode record overall defines current status.
    qualify row_number() over (
        partition by e.episode_id
        order by
            e.record_updated_at desc,
            e.episode_status desc,
            e.fee_id,
            e.surgery_date desc
    ) = 1
),
-- Rule 3: apply the normalized discount to gross fee rates, not to adjustment amounts.
-- Recognize case revenue only for COMPLETED episodes with a CASE_RATE fee line.
case_rate_events as (
    select
        'CASE_RATE' as revenue_component,
        concat(
            'CASE_RATE|',
            e.episode_id,
            '|',
            coalesce(cast(e.record_updated_at as varchar), ''),
            '|',
            coalesce(e.episode_status, ''),
            '|',
            coalesce(e.fee_id, ''),
            '|',
            coalesce(cast(e.surgery_date as varchar), '')
        ) as revenue_event_id,
        e.episode_id,
        cast(null as varchar) as memo_id,
        e.fee_id as fee_id,
        f.fee_type,
        f.program_id,
        coalesce(p.account_id, 'UNMAPPED') as account_id,
        coalesce(a.account_name, 'UNMAPPED / UNATTRIBUTED') as account_name,
        coalesce(p.program_name, 'UNMAPPED PROGRAM') as program_name,
        -- Rule 5: case revenue is reported in the month the surgery occurred.
        date_trunc('month', e.surgery_date)::date as report_month,
        e.surgery_date,
        e.episode_status,
        e.record_updated_at,
        f.effective_start,
        f.effective_end,
        f.rate_usd,
        f.discount_fraction,
        f.rate_usd as gross_amount_usd,
        round(f.rate_usd * f.discount_fraction, 2) as discount_amount_usd,
        cast(null as date) as billing_month,
        cast(null as date) as posted_date,
        cast(null as decimal(18, 2)) as adjustment_usd,
        round(f.rate_usd * (1 - f.discount_fraction), 2) as revenue_usd
    from latest_episode_events e
    join {{ ref('stg_contract_fee_schedule') }} f
        on e.fee_id = f.fee_id
        and f.fee_type = 'CASE_RATE'
    left join {{ ref('dim_program') }} p
        on f.program_id = p.program_id
    left join {{ ref('dim_account') }} a
        on coalesce(p.account_id, 'UNMAPPED') = a.account_id
    where e.episode_status = 'COMPLETED'
),
-- Rule 2: recognize the full platform fee for every effective calendar month, independent of episodes.
platform_fee_months as (
    select
        'PLATFORM_FEE' as revenue_component,
        concat(
            'PLATFORM_FEE|',
            f.fee_id,
            '|',
            cast(month_start::date as varchar)
        ) as revenue_event_id,
        cast(null as varchar) as episode_id,
        cast(null as varchar) as memo_id,
        f.fee_id,
        f.fee_type,
        f.program_id,
        coalesce(p.account_id, 'UNMAPPED') as account_id,
        coalesce(a.account_name, 'UNMAPPED / UNATTRIBUTED') as account_name,
        coalesce(p.program_name, 'UNMAPPED PROGRAM') as program_name,
        month_start::date as report_month,
        cast(null as date) as surgery_date,
        cast(null as varchar) as episode_status,
        cast(null as timestamp) as record_updated_at,
        f.effective_start,
        f.effective_end,
        f.rate_usd,
        f.discount_fraction,
        f.rate_usd as gross_amount_usd,
        round(f.rate_usd * f.discount_fraction, 2) as discount_amount_usd,
        cast(null as date) as billing_month,
        cast(null as date) as posted_date,
        cast(null as decimal(18, 2)) as adjustment_usd,
        round(f.rate_usd * (1 - f.discount_fraction), 2) as revenue_usd
    from {{ ref('stg_contract_fee_schedule') }} f
    cross join lateral generate_series(
        date_trunc('month', f.effective_start),
        date_trunc('month', f.effective_end),
        interval '1 month'
    ) as months(month_start)
    left join {{ ref('dim_program') }} p
        on f.program_id = p.program_id
    left join {{ ref('dim_account') }} a
        on coalesce(p.account_id, 'UNMAPPED') = a.account_id
    where f.fee_type = 'PLATFORM_FEE'
),
-- Rule 4: keep signed adjustments at program and billing-month attribution; they are not discounted.
adjustment_events as (
    select
        'ADJUSTMENT' as revenue_component,
        concat(
            'ADJUSTMENT|',
            coalesce(a.memo_id, ''),
            '|',
            coalesce(a.program_id, ''),
            '|',
            coalesce(cast(a.billing_month as varchar), ''),
            '|',
            coalesce(cast(a.posted_date as varchar), ''),
            '|',
            coalesce(cast(a.adjustment_usd as varchar), ''),
            '|',
            coalesce(a.reason, '')
        ) as revenue_event_id,
        cast(null as varchar) as episode_id,
        a.memo_id,
        cast(null as varchar) as fee_id,
        cast(null as varchar) as fee_type,
        a.program_id,
        coalesce(p.account_id, 'UNMAPPED') as account_id,
        coalesce(ac.account_name, 'UNMAPPED / UNATTRIBUTED') as account_name,
        coalesce(p.program_name, 'UNMAPPED PROGRAM') as program_name,
        a.billing_month as report_month,
        cast(null as date) as surgery_date,
        cast(null as varchar) as episode_status,
        cast(null as timestamp) as record_updated_at,
        cast(null as date) as effective_start,
        cast(null as date) as effective_end,
        cast(null as decimal(18, 2)) as rate_usd,
        cast(null as decimal(9, 6)) as discount_fraction,
        cast(null as decimal(18, 2)) as gross_amount_usd,
        cast(null as decimal(18, 2)) as discount_amount_usd,
        a.billing_month,
        a.posted_date,
        a.adjustment_usd,
        a.adjustment_usd as revenue_usd
    from {{ ref('stg_netsuite_billing_adjustments') }} a
    left join {{ ref('dim_program') }} p
        on a.program_id = p.program_id
    left join {{ ref('dim_account') }} ac
        on coalesce(p.account_id, 'UNMAPPED') = ac.account_id
)

select * from case_rate_events
union all
select * from platform_fee_months
union all
select * from adjustment_events
