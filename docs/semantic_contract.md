# Semantic contract for analytics consumers

## Query rules

1. Use `PUBLISH.fct_revenue`, `PUBLISH.fct_risk`,
   `PUBLISH.dim_account`, and `PUBLISH.dim_program` for business answers. Do not reconstruct
   metrics from RAW seeds or other CONFORM models.
2. Read the grain before aggregating. `fct_revenue` contains the latest available episode record
   overall when COMPLETED, PLATFORM_FEE fee-months, and ADJUSTMENT memo/posting history. It has
   no as-of or reporting-period filter. Select the latest eligible adjustment version before
   summing adjustment rows. Use `analyses/q2_2026_revenue_by_employer.sql` for the approved Q2
   result; it filters CASE_RATE surgery dates and adjustment billing/posting dates to the
   configured period and cutoff. A post-cutoff episode status update can affect Q2 case revenue.
   Fee-line pacing is one row per CASE_RATE fee line.
   `account_id` is the parent-resolved reporting key; `dim_program.account_id` links a program to
   `dim_account.account_id`.
3. Q2 2026 means surgery-month April through June for case revenue and April through June billing
   months for adjustments. The analysis applies the configured reporting period and cutoff to
   surgery and posting dates; episode status uses the latest available record overall. Platform
   revenue is earned for each effective calendar month.
4. Case and platform amounts in the analysis are already net of their line discounts. The
   analysis aggregates the selected adjustment versions by program and billing month, then adds
   them after discounted revenue. Never subtract discounts or add adjustments a second time.
5. Account roll-up uses the Salesforce parent when it exists and otherwise uses the program's
   direct account. `UNMAPPED / UNATTRIBUTED` is a real reporting bucket for amounts that cannot
   be assigned to an account.
6. Utilization pacing is completed episodes divided by expected episodes as of 2026-06-30.
   Expected episodes are projected volume pro-rated by inclusive elapsed calendar days. Null
   pacing means expected volume is zero; it is not 0% utilization. When aggregating multiple fee
   lines, calculate sum(completed_episodes) / sum(expected_episodes); do not average fee-line
   pacing ratios.
7. Revenue at risk is only the positive to-date episode shortfall multiplied by discounted
   contract rate. It is not a guarantee of future lost revenue or an estimate of medical savings.

## What this pipeline can answer

- Q2 recognized revenue and its case, platform, and adjustment components by account and month,
  using the documented analysis to resolve historical events and memo versions.
- CASE_RATE fee lines' completed episodes, expected episodes, pacing ratio, and discounted
  revenue value of any shortfall to date.
- Which accounts/programs and fee lines are unmapped or flagged in the documented findings.

## What it cannot answer

The extracts have no eligible-member denominator, enrollment history, referral eligibility,
care-seeking intent, counterfactual claims spend, actual savings, or clinical outcome measures.
Therefore do not claim a per-member utilization rate, explain why members did not use a benefit,
quantify savings, or assess clinical quality. Q2 surgery and adjustment posting dates are limited
to the configured cutoff, but episode status reflects the latest available record, including
post-cutoff updates. Ask for the missing source and metric definition, or explicitly say the
question is not answerable.

## Evidence and uncertainty

For every numeric response, identify the reporting period, as-of cutoff, measure, and grain. Use
the mart row values as the evidence; do not fill missing fee/program/account values from guesses.
Label the unmapped bucket. If the question's intended definition differs from this contract,
ask for clarification rather than silently changing the calculation.
