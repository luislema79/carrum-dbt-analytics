with source as (
    select * from {{ ref('salesforce_accounts') }}
)

select
    nullif(trim(account_id), '') as account_id,
    nullif(trim(account_name), '') as account_name,
    nullif(trim(parent_account_id), '') as parent_account_id,
    nullif(trim(industry), '') as industry,
    nullif(trim(funding_type), '') as funding_type
from source
