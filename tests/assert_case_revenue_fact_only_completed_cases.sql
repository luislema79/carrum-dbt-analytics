-- Fails when a CASE_RATE revenue row is not a priced completed case.
select *
from {{ ref('fct_revenue') }}
where revenue_component = 'CASE_RATE'
  and (
      episode_status is distinct from 'COMPLETED'
      or fee_type is distinct from 'CASE_RATE'
      or rate_usd is null
  )
