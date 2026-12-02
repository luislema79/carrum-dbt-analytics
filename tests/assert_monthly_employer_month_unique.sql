select account_id, report_month, count(*) as row_count
from {{ ref('fct_monthly_employer_revenue') }}
group by account_id, report_month
having count(*) > 1
