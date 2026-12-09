-- Warns when the raw adjustment source contains multiple rows for one memo.
{{ config(severity='warn') }}

select memo_id, count(*) as source_rows
from {{ ref('netsuite_billing_adjustments') }}
group by memo_id
having count(*) > 1
