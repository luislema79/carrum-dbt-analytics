-- One row per program, linked to its parent-resolved reporting account.
select
    program_id,
    program_name,
    service_line,
    tpa_name,
    go_live_date,
    term_end_date,
    source_account_id,
    coalesce(account_id, 'UNMAPPED') as account_id,
    parent_account_id,
    has_missing_parent
from {{ ref('int_employer_programs') }}
