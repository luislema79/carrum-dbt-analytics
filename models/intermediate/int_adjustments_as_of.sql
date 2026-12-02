-- Assumption: each memo_id identifies one adjustment; legitimate multiple lines need a line-level key.
with params as (
    select cast('{{ var("as_of_date") }}' as date) as as_of_date
),
eligible_memos as (
    select a.*
    from {{ ref('stg_netsuite_billing_adjustments') }} a
    cross join params
    where a.posted_date <= params.as_of_date
      and a.memo_id is not null
)

select
    memo_id,
    program_id,
    billing_month,
    adjustment_usd,
    reason,
    posted_date
from eligible_memos
-- Keep only the latest eligible version so a repeated memo is not counted twice.
qualify row_number() over (
    partition by memo_id
    order by posted_date desc, program_id, billing_month, adjustment_usd desc
) = 1
