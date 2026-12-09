-- Warns when an episode record was updated after the configured as-of date.
{{ config(severity='warn') }}

select episode_id, record_updated_at
from {{ ref('stg_care_platform_episodes') }}
where cast(record_updated_at as date) > cast('{{ var("as_of_date") }}' as date)
