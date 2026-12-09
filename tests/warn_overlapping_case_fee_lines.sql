-- Warns when two CASE_RATE fee lines for the same program have overlapping effective dates.
{{ config(severity='warn') }}

select
    a.program_id,
    a.fee_id as first_fee_id,
    b.fee_id as second_fee_id
from {{ ref('stg_contract_fee_schedule') }} a
join {{ ref('stg_contract_fee_schedule') }} b
    on a.program_id = b.program_id
    and a.fee_id < b.fee_id
    and a.fee_type = 'CASE_RATE'
    and b.fee_type = 'CASE_RATE'
    and a.effective_start <= b.effective_end
    and b.effective_start <= a.effective_end
