with params as (
    select cast('{{ var("as_of_date") }}' as date) as as_of_date
),
case_fees as (
    select *
    from {{ ref('stg_contract_fee_schedule') }}
    where fee_type = 'CASE_RATE'
),
completed as (
    select
        f.fee_id,
        count(distinct e.episode_id) as completed_episodes
    from case_fees f
    left join {{ ref('int_episode_current_status') }} e
        on e.fee_id = f.fee_id
        and e.episode_status = 'COMPLETED'
        and e.surgery_date between f.effective_start and f.effective_end
        and e.surgery_date <= cast('{{ var("as_of_date") }}' as date)
    group by f.fee_id
),
window_progress as (
    select
        f.*,
        p.as_of_date,
        date_diff('day', f.effective_start, f.effective_end) + 1 as window_days,
        case
            when p.as_of_date < f.effective_start then 0
            else date_diff(
                'day',
                f.effective_start,
                least(p.as_of_date, f.effective_end)
            ) + 1
        end as elapsed_days
    from case_fees f
    cross join params p
)

select
    f.fee_id,
    f.program_id,
    coalesce(p.program_name, 'UNMAPPED PROGRAM') as program_name,
    coalesce(p.employer_account_id, 'UNMAPPED') as employer_account_id,
    coalesce(p.employer_name, 'UNMAPPED / UNATTRIBUTED') as employer_name,
    f.effective_start,
    f.effective_end,
    f.as_of_date,
    f.rate_usd,
    f.discount_fraction,
    f.projected_episodes,
    f.elapsed_days,
    f.window_days,
    f.projected_episodes * f.elapsed_days / nullif(f.window_days, 0)
        as expected_episodes,
    coalesce(c.completed_episodes, 0) as completed_episodes,
    coalesce(c.completed_episodes, 0)
        / nullif(f.projected_episodes * f.elapsed_days / nullif(f.window_days, 0), 0)
        as pacing_ratio,
    greatest(
        f.projected_episodes * f.elapsed_days / nullif(f.window_days, 0)
            - coalesce(c.completed_episodes, 0),
        0
    ) as shortfall_episodes,
    round(
        greatest(
            f.projected_episodes * f.elapsed_days / nullif(f.window_days, 0)
                - coalesce(c.completed_episodes, 0),
            0
        ) * f.rate_usd * (1 - f.discount_fraction),
        2
    ) as revenue_at_risk_usd
from window_progress f
left join completed c
    on f.fee_id = c.fee_id
left join {{ ref('int_employer_programs') }} p
    on f.program_id = p.program_id
