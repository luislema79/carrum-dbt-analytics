-- Rule 1: the most recent episode record on or before the cutoff defines its current status.
with params as (
    select cast('{{ var("as_of_date") }}' as date) as as_of_date
),
eligible_records as (
    select e.*
    from {{ ref('stg_care_platform_episodes') }} e
    cross join params
    where cast(e.record_updated_at as date) <= params.as_of_date
)

select
    episode_id,
    member_id,
    fee_id,
    procedure_category,
    provider_id,
    surgery_date,
    episode_status,
    invoice_month_raw,
    record_updated_at
from eligible_records
-- Stable secondary ordering makes the selected current row deterministic on timestamp ties.
qualify row_number() over (
    partition by episode_id
    order by record_updated_at desc, episode_status desc, fee_id, surgery_date desc
) = 1
