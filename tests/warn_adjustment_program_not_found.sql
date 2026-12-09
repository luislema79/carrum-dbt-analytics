-- Warns when an adjustment references a program missing from the program source.
{{ config(severity='warn') }}

select distinct a.program_id
from {{ ref('stg_netsuite_billing_adjustments') }} a
left join {{ ref('stg_salesforce_programs') }} p
    on a.program_id = p.program_id
where a.program_id is not null
  and p.program_id is null
