-- Rule 6: compare cutoff-date completions with projected episodes prorated by elapsed effective-window days.
-- Value only positive shortfalls at the discounted case rate.
with params as (
    select cast('{{ var("as_of_date") }}' as date) as as_of_date
),
case_fee_completions as (
    select
        f.fee_id,
        f.program_id,
        f.effective_start,
        f.effective_end,
        f.rate_usd,
        f.discount_fraction,
        f.projected_episodes,
        count(distinct e.episode_id) as completed_episodes
    from {{ ref('stg_contract_fee_schedule') }} f
    -- Completion status comes from the latest episode snapshot available at the configured cutoff.
    left join {{ ref('int_episode_current_status') }} e
        on e.fee_id = f.fee_id
        and e.episode_status = 'COMPLETED'
        and e.surgery_date between f.effective_start and f.effective_end
        and e.surgery_date <= cast('{{ var("as_of_date") }}' as date)
    where f.fee_type = 'CASE_RATE'
    group by
        f.fee_id,
        f.program_id,
        f.effective_start,
        f.effective_end,
        f.rate_usd,
        f.discount_fraction,
        f.projected_episodes
),
window_progress as (
    select
        f.*,
        p.as_of_date,
        -- Count both the effective start and end dates in the full fee window.
        date_diff('day', f.effective_start, f.effective_end) + 1 as window_days,
        -- Count elapsed active days through the cutoff, capped at the fee's end date.
        case
            when p.as_of_date < f.effective_start then 0
            else date_diff(
                'day',
                f.effective_start,
                least(p.as_of_date, f.effective_end)
            ) + 1
        end as elapsed_days
    from case_fee_completions f
    cross join params p
)

select
    f.fee_id,
    f.program_id,
    coalesce(p.program_name, 'UNMAPPED PROGRAM') as program_name,
    coalesce(a.account_id, 'UNMAPPED') as account_id,
    coalesce(a.account_name, 'UNMAPPED / UNATTRIBUTED') as account_name,
    f.effective_start,
    f.effective_end,
    f.as_of_date,
    f.rate_usd,
    f.discount_fraction,
    f.projected_episodes,
    f.elapsed_days,
    f.window_days,
    -- Scale the full-window projection by the share of effective days elapsed.
    f.projected_episodes * f.elapsed_days / nullif(f.window_days, 0)
        as expected_episodes,
    f.completed_episodes,
    -- Compare actual completions with the time-prorated expectation; NULL when expectation is zero.
    -- Ratios below 1 are behind pace; ratios above 1 are ahead.
    f.completed_episodes
        / nullif(f.projected_episodes * f.elapsed_days / nullif(f.window_days, 0), 0)
        as pacing_ratio,
    -- Report only positive shortfalls; exceeding the expectation cannot create negative risk.
    greatest(
        f.projected_episodes * f.elapsed_days / nullif(f.window_days, 0)
            - f.completed_episodes,
        0
    ) as shortfall_episodes,
    -- Convert the episode shortfall to dollars using the discounted fee-line rate.
    round(
        greatest(
            f.projected_episodes * f.elapsed_days / nullif(f.window_days, 0)
                - f.completed_episodes,
            0
        ) * f.rate_usd * (1 - f.discount_fraction),
        2
    ) as revenue_at_risk_usd
from window_progress f
left join {{ ref('dim_program') }} p
    on f.program_id = p.program_id
left join {{ ref('dim_account') }} a
    on p.account_id = a.account_id
