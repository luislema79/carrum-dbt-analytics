-- Warns when an account references a parent account that is absent from the source.
{{ config(severity='warn') }}

select a.account_id, a.parent_account_id
from {{ ref('stg_salesforce_accounts') }} a
left join {{ ref('stg_salesforce_accounts') }} parent
    on a.parent_account_id = parent.account_id
where a.parent_account_id is not null
  and a.parent_account_id <> a.account_id
  and parent.account_id is null
