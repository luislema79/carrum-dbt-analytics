select
    program_id,
    program_name,
    service_line,
    tpa_name,
    go_live_date,
    term_end_date,
    account_id,
    account_name,
    employer_account_id,
    employer_name,
    employer_industry,
    employer_funding_type,
    parent_account_id,
    has_missing_parent
from {{ ref('int_employer_programs') }}
