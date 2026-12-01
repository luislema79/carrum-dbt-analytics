{{ config(severity='warn') }}

select episode_id, surgery_date, invoice_month_raw
from {{ ref('int_episode_current_status') }}
where episode_status = 'COMPLETED'
  and surgery_date is not null
  and invoice_month_raw is not null
  and invoice_month_raw <> strftime(surgery_date, '%Y-%m')
