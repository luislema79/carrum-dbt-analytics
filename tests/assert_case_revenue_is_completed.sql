select *
from {{ ref('int_case_rate_revenue') }}
where episode_status <> 'COMPLETED'
   or surgery_date is null
   or gross_case_revenue_usd is null
