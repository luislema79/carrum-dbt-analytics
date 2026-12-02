-- One row per Salesforce account, plus a reporting member for unresolved attribution.
with accounts as (
    select
        account_id,
        account_name,
        parent_account_id,
        industry,
        funding_type
    from {{ ref('stg_salesforce_accounts') }}
)

select
    account_id,
    account_name,
    parent_account_id,
    industry,
    funding_type
from accounts

union all

select
    'UNMAPPED' as account_id,
    'UNMAPPED / UNATTRIBUTED' as account_name,
    null::varchar as parent_account_id,
    null::varchar as industry,
    null::varchar as funding_type
