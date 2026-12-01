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
qualify row_number() over (
    partition by memo_id
    order by posted_date desc, program_id, billing_month, adjustment_usd desc
) = 1
