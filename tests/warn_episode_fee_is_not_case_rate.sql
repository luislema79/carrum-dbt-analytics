-- Warns when a completed episode is linked to a fee that is not a CASE_RATE.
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

select e.episode_id, e.fee_id, f.fee_type
from latest_episode_events e
join {{ ref('stg_contract_fee_schedule') }} f
    on e.fee_id = f.fee_id
where f.fee_type <> 'CASE_RATE'
  and e.episode_status = 'COMPLETED'
