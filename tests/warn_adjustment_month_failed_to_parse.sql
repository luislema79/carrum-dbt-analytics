-- Warns when a provided adjustment billing month cannot be parsed.
{{ config(severity='warn') }}

select memo_id, billing_month_raw
from {{ ref('stg_netsuite_billing_adjustments') }}
where billing_month_raw is not null
  and billing_month is null
