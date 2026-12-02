-- Normalize blank episode fields and source dates, and collapse exact duplicate rows.
with source as (
    select distinct * from {{ ref('care_platform_episodes') }}
)

select
    nullif(trim(episode_id), '') as episode_id,
    nullif(trim(member_id), '') as member_id,
    nullif(trim(fee_id), '') as fee_id,
    nullif(trim(procedure_category), '') as procedure_category,
    nullif(trim(provider_id), '') as provider_id,
    -- The source mixes MM/DD/YYYY and ISO dates; parse each format explicitly.
    case
        when contains(trim(surgery_date), '/') then
            try_strptime(trim(surgery_date), '%m/%d/%Y')::date
        else try_cast(nullif(trim(surgery_date), '') as date)
    end as surgery_date,
    upper(nullif(trim(episode_status), '')) as episode_status,
    nullif(trim(invoice_month), '') as invoice_month_raw,
    try_cast(nullif(trim(record_updated_at), '') as timestamp) as record_updated_at
from source
