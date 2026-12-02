-- Convert blank Salesforce account attributes to NULL for downstream employer mapping.
with source as (
    select * from {{ ref('salesforce_accounts') }}
)

select
    -- Trim text and turn blanks into NULL so missing parent IDs behave as absent in joins.
    nullif(trim(account_id), '') as account_id,
    nullif(trim(account_name), '') as account_name,
    nullif(trim(parent_account_id), '') as parent_account_id,
    nullif(trim(industry), '') as industry,
    nullif(trim(funding_type), '') as funding_type
from source
