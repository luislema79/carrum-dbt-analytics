-- Fails when completed episodes with CASE_RATE fees are missing from, or extra in, the revenue fact.
with latest_episode_events as (
    select e.*
    from {{ ref('stg_care_platform_episodes') }} e
    qualify row_number() over (
        partition by e.episode_id
        order by
            e.record_updated_at desc,
            e.episode_status desc,
            e.fee_id,
            e.surgery_date desc
    ) = 1
),
source_events as (
    select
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
        ) as revenue_event_id
    from latest_episode_events e
    join {{ ref('stg_contract_fee_schedule') }} f
        on e.fee_id = f.fee_id
        and f.fee_type = 'CASE_RATE'
    where e.episode_status = 'COMPLETED'
),
fact_events as (
    select revenue_event_id
    from {{ ref('fct_revenue') }}
    where revenue_component = 'CASE_RATE'
)

select s.revenue_event_id
from source_events s
left join fact_events f
    on s.revenue_event_id = f.revenue_event_id
where f.revenue_event_id is null

union all

select f.revenue_event_id
from fact_events f
left join source_events s
    on f.revenue_event_id = s.revenue_event_id
where s.revenue_event_id is null
