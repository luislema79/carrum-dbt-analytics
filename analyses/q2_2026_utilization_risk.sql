select
    fee_id,
    account_id,
    account_name,
    program_id,
    program_name,
    completed_episodes,
    round(expected_episodes, 2) as expected_episodes,
    round(pacing_ratio, 4) as pacing_ratio,
    round(shortfall_episodes, 2) as shortfall_episodes,
    revenue_at_risk_usd,
    -- Operational triage bands; these labels do not change the underlying risk measure.
    case
        when pacing_ratio < 0.50 and revenue_at_risk_usd >= 50000 then 'Escalate immediately'
        when pacing_ratio < 0.75 and revenue_at_risk_usd >= 25000 then 'Escalate'
        when pacing_ratio < 1 then 'Monitor'
        else 'On pace'
    end as client_success_action
from PUBLISH.fct_risk
-- Limit the answer to fee lines behind their prorated completion target.
where expected_episodes > completed_episodes
-- Show the most behind-pace and highest-dollar gaps first; fee_id breaks ties.
order by pacing_ratio asc, revenue_at_risk_usd desc, fee_id
