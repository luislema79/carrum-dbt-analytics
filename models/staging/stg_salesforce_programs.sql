-- Clean Salesforce program attributes and parse lifecycle dates for downstream models.
with source as (
    select * from {{ ref('salesforce_programs') }}
)

select
    nullif(trim(program_id), '') as program_id,
    nullif(trim(account_id), '') as account_id,
    nullif(trim(program_name), '') as program_name,
    nullif(trim(service_line), '') as service_line,
    nullif(trim(tpa_name), '') as tpa_name,
    -- Invalid or blank lifecycle dates become NULL rather than failing the model.
    try_cast(nullif(trim(go_live_date), '') as date) as go_live_date,
    try_cast(nullif(trim(term_end_date), '') as date) as term_end_date
from source
