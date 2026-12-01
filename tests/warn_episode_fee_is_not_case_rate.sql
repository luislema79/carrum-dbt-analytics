{{ config(severity='warn') }}

select distinct e.episode_id, e.fee_id, f.fee_type
from {{ ref('int_episode_current_status') }} e
join {{ ref('stg_contract_fee_schedule') }} f
    on e.fee_id = f.fee_id
where f.fee_type <> 'CASE_RATE'
  and e.episode_status = 'COMPLETED'
