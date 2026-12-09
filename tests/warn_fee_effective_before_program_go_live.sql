-- Warns when a fee becomes effective before its program's go-live date.
{{ config(severity='warn') }}

select
    f.fee_id,
    f.program_id,
    f.effective_start,
    p.go_live_date
from {{ ref('stg_contract_fee_schedule') }} f
join {{ ref('stg_salesforce_programs') }} p
    on f.program_id = p.program_id
where f.effective_start < p.go_live_date
