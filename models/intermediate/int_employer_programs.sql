-- Resolve each program to the employer account used for reporting.
-- Prefer the direct parent of the program's Salesforce account; if no parent resolves,
-- retain the source account so program attribution remains available.
with accounts as (
    select * from {{ ref('stg_salesforce_accounts') }}
)

select
    p.program_id,
    p.program_name,
    p.service_line,
    p.tpa_name,
    p.go_live_date,
    p.term_end_date,
    p.account_id as source_account_id,
    -- Use the direct parent for reporting when found; otherwise use the program's account.
    coalesce(parent.account_id, a.account_id) as account_id,
    a.parent_account_id,
    -- Preserve the fallback account while exposing a referenced parent that failed to join.
    parent.account_id is null and a.parent_account_id is not null
        and a.parent_account_id <> a.account_id as has_missing_parent
from {{ ref('stg_salesforce_programs') }} p
left join accounts a
    on p.account_id = a.account_id
left join accounts parent
    on a.parent_account_id = parent.account_id
