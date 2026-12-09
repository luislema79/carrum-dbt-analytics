-- Fails when adjustment source events and revenue-fact events do not match exactly.
with source_events as (
    select
        concat(
            'ADJUSTMENT|',
            coalesce(a.memo_id, ''),
            '|',
            coalesce(a.program_id, ''),
            '|',
            coalesce(cast(a.billing_month as varchar), ''),
            '|',
            coalesce(cast(a.posted_date as varchar), ''),
            '|',
            coalesce(cast(a.adjustment_usd as varchar), ''),
            '|',
            coalesce(a.reason, '')
        ) as revenue_event_id
    from {{ ref('stg_netsuite_billing_adjustments') }} a
),
fact_events as (
    select revenue_event_id
    from {{ ref('fct_revenue') }}
    where revenue_component = 'ADJUSTMENT'
)

select s.revenue_event_id
from source_events s
left join fact_events f
    on s.revenue_event_id = f.revenue_event_id
where f.revenue_event_id is null

union all

select f.revenue_event_id
from fact_events f
left join source_events s
    on f.revenue_event_id = s.revenue_event_id
where s.revenue_event_id is null
