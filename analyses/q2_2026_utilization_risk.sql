select
    fee_id,
    employer_account_id,
    employer_name,
    program_id,
    program_name,
    completed_episodes,
    round(expected_episodes, 2) as expected_episodes,
    round(pacing_ratio, 4) as pacing_ratio,
    round(shortfall_episodes, 2) as shortfall_episodes,
    revenue_at_risk_usd,
    case
        when pacing_ratio < 0.50 and revenue_at_risk_usd >= 50000 then 'Escalate immediately'
        when pacing_ratio < 0.75 and revenue_at_risk_usd >= 25000 then 'Escalate'
        when pacing_ratio < 1 then 'Monitor'
        else 'On pace'
    end as client_success_action
from PUBLISH.fct_fee_line_utilization_risk
where expected_episodes > completed_episodes
order by pacing_ratio asc, revenue_at_risk_usd desc, fee_id
