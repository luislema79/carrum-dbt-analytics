-- Warns when a completed case's surgery date falls outside its CASE_RATE fee's effective window.
{{ config(severity='warn') }}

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
)

select
    e.episode_id,
    e.fee_id,
    e.surgery_date,
    f.effective_start,
    f.effective_end
from latest_episode_events e
join {{ ref('stg_contract_fee_schedule') }} f
    on e.fee_id = f.fee_id
where f.fee_type = 'CASE_RATE'
  and e.episode_status = 'COMPLETED'
  and e.surgery_date is not null
  and e.surgery_date not between f.effective_start and f.effective_end
