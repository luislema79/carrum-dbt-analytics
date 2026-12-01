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
    p.account_id,
    a.account_name,
    coalesce(parent.account_id, a.account_id) as employer_account_id,
    coalesce(parent.account_name, a.account_name) as employer_name,
    a.industry as employer_industry,
    a.funding_type as employer_funding_type,
    a.parent_account_id,
    parent.account_id is null and a.parent_account_id is not null
        and a.parent_account_id <> a.account_id as has_missing_parent
from {{ ref('stg_salesforce_programs') }} p
left join accounts a
    on p.account_id = a.account_id
left join accounts parent
    on a.parent_account_id = parent.account_id
