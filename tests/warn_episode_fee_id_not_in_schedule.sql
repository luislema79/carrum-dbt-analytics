{{ config(severity='warn') }}

select distinct e.fee_id
from {{ ref('stg_care_platform_episodes') }} e
left join {{ ref('stg_contract_fee_schedule') }} f
    on e.fee_id = f.fee_id
where f.fee_id is null
