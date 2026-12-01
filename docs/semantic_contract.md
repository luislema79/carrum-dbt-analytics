# Semantic contract for analytics consumers

## Query rules

1. Use only `PUBLISH.fct_monthly_employer_revenue`, `PUBLISH.fct_fee_line_utilization_risk`, and
   `PUBLISH.dim_employer_program` for business answers. Do not reconstruct metrics from RAW seeds
   or CONFORM models.
2. Read the grain before aggregating. Revenue is one row per employer-month. Fee-line pacing is
   one row per CASE_RATE fee line. Join fee-line results to programs by `program_id` only after
   preserving fee-line grain; do not sum repeated program-level values after a one-to-many join.
3. Q2 2026 means surgery-month April through June for case revenue and April through June billing
   months for adjustments. Platform revenue is earned for each effective calendar month.
4. `case_revenue_usd` and `platform_fee_revenue_usd` are already net of their line discounts.
   `total_revenue_usd` already includes adjustments. Never subtract discounts or add adjustments
   a second time.
5. Account roll-up uses Salesforce parent when the parent exists. `UNMAPPED / UNATTRIBUTED` is a
   real reporting bucket for amounts that cannot be assigned to an employer.
6. Utilization pacing is completed episodes divided by expected episodes as of 2026-06-30.
   Expected episodes are projected volume pro-rated by inclusive elapsed calendar days. Null
   pacing means expected volume is zero; it is not 0% utilization. When aggregating multiple fee
   lines, calculate sum(completed_episodes) / sum(expected_episodes); do not average fee-line
   pacing ratios.
7. Revenue at risk is only the positive to-date episode shortfall multiplied by discounted
   contract rate. It is not a guarantee of future lost revenue or an estimate of medical savings.

## What this pipeline can answer

- Q2 recognized revenue and its case, platform, and adjustment components by employer and month.
- CASE_RATE fee lines' completed episodes, expected episodes, pacing ratio, and discounted
  revenue value of any shortfall to date.
- Which accounts/programs and fee lines are unmapped or flagged in the documented findings.

## What it cannot answer

The extracts have no eligible-member denominator, enrollment history, referral eligibility,
care-seeking intent, counterfactual claims spend, actual savings, or clinical outcome measures.
Therefore do not claim a per-member utilization rate, explain why members did not use a benefit,
quantify savings, assess clinical quality, or answer post-cutoff financial activity. Ask for the
missing source and metric definition, or explicitly say the question is not answerable.

## Evidence and uncertainty

For every numeric response, identify the reporting period, as-of cutoff, measure, and grain. Use
the mart row values as the evidence; do not fill missing fee/program/account values from guesses.
Label the unmapped bucket. If the question's intended definition differs from this contract,
ask for clarification rather than silently changing the calculation.
