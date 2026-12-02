-- Rule 1: only the current COMPLETED episode earns its CASE_RATE fee.
-- Rule 5: use the actual surgery month, not invoice month, as report_month.
with params as (
    select
        cast('{{ var("as_of_date") }}' as date) as as_of_date,
        cast('{{ var("report_start_month") }}' as date) as report_start_month,
        cast('{{ var("report_end_month") }}' as date) as report_end_month
)

select
    e.episode_id,
    e.fee_id,
    f.program_id,
    coalesce(p.account_id, 'UNMAPPED') as account_id,
    date_trunc('month', e.surgery_date)::date as report_month,
    e.surgery_date,
    e.episode_status,
    f.rate_usd as gross_case_revenue_usd,
    f.discount_fraction,
    -- Rule 3: apply the normalized fee-line discount to the gross rate.
    round(f.rate_usd * f.discount_fraction, 2) as case_discount_usd,
    round(f.rate_usd * (1 - f.discount_fraction), 2) as case_revenue_usd
from {{ ref('int_episode_current_status') }} e
join {{ ref('stg_contract_fee_schedule') }} f
    on e.fee_id = f.fee_id
left join {{ ref('int_employer_programs') }} p
    on f.program_id = p.program_id
cross join params
where f.fee_type = 'CASE_RATE'
  and e.episode_status = 'COMPLETED'
  and e.surgery_date is not null
  and e.surgery_date <= params.as_of_date
  and date_trunc('month', e.surgery_date)::date
      between params.report_start_month and params.report_end_month
