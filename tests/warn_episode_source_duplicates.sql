-- Warns when the raw episode source contains exact duplicate rows.
{{ config(severity='warn') }}

select *
from {{ ref('care_platform_episodes') }}
group by all
having count(*) > 1
