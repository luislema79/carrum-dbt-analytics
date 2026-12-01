{{ config(severity='warn') }}

select
    e.episode_id,
    e.fee_id,
    e.surgery_date,
    f.effective_start,
    f.effective_end
from {{ ref('int_episode_current_status') }} e
join {{ ref('stg_contract_fee_schedule') }} f
    on e.fee_id = f.fee_id
where f.fee_type = 'CASE_RATE'
  and e.episode_status = 'COMPLETED'
  and e.surgery_date is not null
  and e.surgery_date not between f.effective_start and f.effective_end
