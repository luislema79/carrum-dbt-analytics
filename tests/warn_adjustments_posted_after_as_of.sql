-- Warns when an adjustment was posted after the configured as-of date.
{{ config(severity='warn') }}

select memo_id, program_id, billing_month, posted_date
from {{ ref('stg_netsuite_billing_adjustments') }}
where posted_date > cast('{{ var("as_of_date") }}' as date)
