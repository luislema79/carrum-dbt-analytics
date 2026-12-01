{{ config(severity='warn') }}

select episode_id, fee_id, invoice_month_raw
from {{ ref('int_episode_current_status') }}
where episode_status = 'COMPLETED'
  and surgery_date is null
