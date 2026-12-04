# Findings: Q2 2026 revenue and utilization

## 2a. Recognized revenue

The modeled Q2 result, using June 30, 2026 as the surgery/posting cutoff and latest available
episode status, is **$1,360,923.16**. Episode statuses updated after June 30 can restate Q2:

`fct_revenue` retains only each episode's latest available record overall when COMPLETED, all
effective platform-fee months, and adjustment memo/posting history. Full episode status history
remains in staging. The Q2 analysis filters surgery dates and adjustment postings to the cutoff
and selects the latest eligible memo version before aggregating.

| Q2 component | Amount |
|---|---:|
| Latest-overall completed case-rate revenue, net of discounts | $1,075,057.00 |
| Platform fees, net of discounts | $310,500.00 |
| NetSuite adjustments posted by June 30 | -$24,633.84 |
| **Total** | **$1,360,923.16** |

`fct_revenue.revenue_usd` is additive at the fact's row grain: it contains discounted
amounts for CASE_RATE and PLATFORM_FEE rows, and signed amounts for ADJUSTMENT rows. A
separate row-level `net_revenue` would be misleading because the fact mixes episode,
fee-line/month, and adjustment memo/version grains; repeating a program-month total across
detail rows could double-count it. For Q2, the analysis selects one eligible adjustment
version per memo as of the cutoff, aggregates adjustments by program/month, then sums them
with discounted fee revenue. Net revenue is therefore a program-month aggregation, not a
separate measure on each detail row.

| Surgery/billing month | Case revenue | Platform fees | Adjustments | Total |
|---|---:|---:|---:|---:|
| April | $316,758.00 | $103,500.00 | -$27,770.80 | $392,487.20 |
| May | $408,956.00 | $103,500.00 | $3,136.96 | $515,592.96 |
| June | $349,343.00 | $103,500.00 | $0.00 | $452,843.00 |
| **Q2** | **$1,075,057.00** | **$310,500.00** | **-$24,633.84** | **$1,360,923.16** |

The employer-level and monthly component output is in
[`answers/q2_2026_revenue_by_employer.csv`](answers/q2_2026_revenue_by_employer.csv). The
unmapped bucket totals **$80,850.00** ($57,000 case revenue + $27,000 platform fees - $3,150
adjustment); it is included in the grand total, not silently discarded.

## 2b. Utilization risk

At the configured cutoff, **12 of 14 CASE_RATE fee lines** have a positive to-date shortfall.
The answer query ranks by lowest pacing first. I recommend an initial, explicit triage policy:
immediate escalation below 50% pacing with at least $50,000 at risk; escalation below 75% with
at least $25,000 at risk; monitor the remaining shortfalls. These are operational thresholds,
not contract terms, and Client Success/Finance should approve them before production use.

- **Escalate immediately:** FEE-307 (5 / 19.84 expected, 25.21%, $67,650.41 at risk) and
  FEE-312 (9 / 30 expected, 30.00%, $54,600 at risk). FEE-312's contract ends June 30, making
  the gap especially time-sensitive.
- **Escalate:** FEE-303 (54.74%, $41,794.79), FEE-311 (57.66%, $55,738.36), FEE-305 (63.86%,
  $50,272.26), and FEE-304 (73.94%, **$116,301.37**, the largest dollar shortfall).
- **Monitor, not auto-escalate:** the other six shortfall lines are either closer to pace or
  below the dollar threshold. FEE-390 is nearly on pace but unattributed; fix its account mapping
  before assigning it to a Client Success owner.

The risk output, including each denominator and action label, is in
[`answers/q2_2026_utilization_risk.csv`](answers/q2_2026_utilization_risk.csv). “Revenue at
risk” here is the discounted value of the current projected-to-date episode gap; it is not a
forecast of ultimate revenue loss or employer savings.

## 2c. Data-quality register

Counts below come from the supplied 1,189 episode rows, 20 fee lines, 11 programs, 8 accounts,
and 26 adjustment rows. Q2 effects use the latest-overall episode-status rule; 2b remains
as-of-date-specific. The last column identifies whether the permanent fix belongs upstream or
in the model. Warning-level tests intentionally report known source conditions without failing
the build.

| Problem | How detected | Impact on 2a / 2b | Model treatment | dbt test | Permanent fix |
|---|---|---|---|---|---|
| **Episode status updates after the Q2 cutoff.** Episode status history includes later updates. | Compare `record_updated_at` with June 30; `warn_episode_updates_after_as_of` finds 92 post-cutoff rows across 92 IDs, 79 without any record by the cutoff. | Latest-overall status gives 347 priced Q2 completions / **$1,075,057**, versus 340 / $1,052,785 using June 30 status: **+7 / +$22,272**. Later updates can restate Q2. No direct 2b change; `fct_risk` stays as of the cutoff. | `fct_revenue` keeps only each episode's latest record overall when COMPLETED. Q2 still limits surgery dates to June 30. | `warn_episode_updates_after_as_of`; `assert_completed_case_events_in_revenue_fact`. | **Upstream:** provide a consistent snapshot timestamp and a documented status-history contract. If Finance requires a frozen close, select status as of the cutoff in the model/query. |
| **22 exact duplicate episode rows.** | Group raw episode rows by all source columns; `warn_episode_source_duplicates` reports 22 duplicate groups. | **$0 in the current fact**: exact duplicates are removed before latest-event ranking. A raw sum of historical events would double-count duplicate amounts. | Staging applies `distinct`; latest-event ranking then retains one row per episode. | `warn_episode_source_duplicates`; `assert_completed_case_events_in_revenue_fact`. | **Upstream:** provide a stable event ID and prevent duplicate event rows. Keep model deduplication as a safeguard. |
| **Five completed case episodes have no surgery date.** All have a Q2 invoice month, but invoice month is not the recognition date. | Check latest completed CASE_RATE rows for null `surgery_date`; `warn_completed_episode_missing_surgery_date` reports five. | **$16,100** of nominal case rates cannot be assigned to a surgery month and is excluded from 2a. | Staging parses supported date formats; the analysis excludes rows without a surgery date rather than substituting invoice month. | `warn_completed_episode_missing_surgery_date`. | **Upstream:** populate the actual surgery date. |
| **Mixed date and billing-month formats.** Nine surgery dates use `MM/DD/YYYY`; two adjustment months use `04/2026` or `2026-5`. | Profile raw strings and check staging parse results. | **$0 with current parsing.** If the two adjustment months failed to parse, **-$14,531.46** of credits would be omitted. | Staging parses the supported alternatives and normalizes billing months to month-start dates. | `warn_adjustment_month_failed_to_parse` (currently passes); `warn_completed_episode_missing_surgery_date` catches missing/unparsed surgery dates. | **Upstream:** standardize dates to ISO and billing months to `YYYY-MM`. |
| **Invoice month differs from surgery month.** | Compare `invoice_month_raw` with the month of the latest episode's surgery date; the warning finds 20 such current completed CASE_RATE rows overall. | In Q2, **6 cases / $17,792** move between months when surgery month is used; Q2 total is unchanged. | Fact/reporting use surgery month; invoice month remains diagnostic only. | `warn_invoice_month_differs_from_surgery_month`. | **Upstream:** reconcile the care-platform/billing integration and correct invoice-month source values. |
| **Episode fee IDs are missing or point to a non-case fee.** Fifteen Q2 episodes reference unknown `FEE-999`; seven reference `FEE-403`, a PLATFORM_FEE line. | Left-join latest completed Q2 episodes to the fee schedule and inspect missing matches and `fee_type`. | **22 Q2 episodes are excluded from case-rate revenue.** The rate for `FEE-999` is unknown; `FEE-403` cannot be priced per episode. Its scheduled platform fee remains in 2a. | The fact prices only completed rows matched to CASE_RATE fee lines; no amount is guessed. | `warn_episode_fee_id_not_in_schedule`, fee-ID relationship test, and `warn_episode_fee_is_not_case_rate`. | **Upstream:** reconcile care-platform fee IDs with contracting and require CASE_RATE IDs for episodes. |
| **Four completed cases fall outside their fee line's effective dates.** These FEE-316 surgeries are in May; its schedule starts June 1. | Compare latest completed CASE_RATE surgery dates with fee effective windows; `warn_completed_case_outside_fee_window` reports four. | **$16,800 remains in 2a** under the stated rule to use the episode's referenced rate; exclusion would reduce revenue by that amount. | Retained at the referenced rate and flagged, not silently excluded. | `warn_completed_case_outside_fee_window`. | **Upstream:** Contracting and care-platform owners should correct the fee assignment or effective dates. |
| **Two CASE_RATE fee-line pairs overlap.** FEE-301/FEE-302 overlap for PRG-201; FEE-309/FEE-316 overlap for PRG-208. | Self-join fee lines on program and intersecting effective dates. | No direct 2a effect because episodes carry a fee ID. Possible 2b projection overlap is **not quantifiable** without procedure/scope definitions. | Keep pacing at fee-line grain and surface the overlap; do not combine projections without an approved scope. | `warn_overlapping_case_fee_lines`. | **Upstream:** Contracting should document each line's scope or remove unintended overlap. |
| **Two fee lines start before program go-live.** PRG-210 goes live May 1; FEE-311 and FEE-405 start April 1. | Compare fee `effective_start` with the program go-live date; warning finds two lines. | April's **$12,500 platform fee is included** under the fee-effective-date rule. If go-live is the true billing start, that amount would be removed. | Follow contractual effective dates and warn; do not override them with Salesforce go-live dates. | `warn_fee_effective_before_program_go_live`. | **Upstream:** Salesforce and Contracting should reconcile service and billing start dates. |
| **Missing program/account attribution.** FEE-390 and FEE-490 have no program; CM-10812 references nonexistent PRG-299. | Inspect fee/program joins and adjustment-program relationships. | **$80,850** is in the unmapped Q2 bucket: $57,000 case + $27,000 platform - $3,150 adjustment. FEE-390 also carries **$5,013.70** of 2b risk. | Retain amounts in `UNMAPPED / UNATTRIBUTED`; do not drop or guess attribution. | `warn_adjustment_program_not_found` and relationship warning catch the invalid memo program. There is no dedicated test for null fee-line program IDs. | **Upstream:** Salesforce/Contracting/NetSuite owners should supply valid program and account mappings. |
| **Missing Salesforce account parent.** EMP-108 points to nonexistent EMP-150. | Resolve `parent_account_id` against Salesforce accounts; `warn_account_parent_not_found` reports one. | No revenue is lost; Harrow remains under EMP-108 with **$125,384.16** Q2 revenue. The intended corporate roll-up is unknown. | Fall back to the account itself and flag the missing parent. | `warn_account_parent_not_found`. | **Upstream:** Salesforce hierarchy owner should correct the parent ID. |
| **Duplicate NetSuite memo row.** CM-10491 has an exact duplicate April posting of -$5,039.37. | Group source adjustment rows by all columns; `warn_adjustment_source_duplicates` reports one duplicate group. | **$0 after deduplication.** Without it, Q2 adjustments and total revenue would be understated by **$5,039.37**. | Staging removes exact duplicates; the analysis selects one eligible posting per memo ID. | `warn_adjustment_source_duplicates`; `assert_adjustment_events_in_revenue_fact`. | **Upstream:** NetSuite should ensure row uniqueness or supply a line ID if repeated memo IDs are legitimate. |
| **Four June-billing adjustments were posted after the cutoff.** They were posted in July. | Compare `posted_date` with June 30 for Q2 billing months; `warn_adjustments_posted_after_as_of` reports four. | **-$57,093.97 is excluded** from the June 30 result; including these rows would lower Q2 by that amount. | Retain posting history in the fact; the Q2 query filters to postings on/before the cutoff. | `warn_adjustments_posted_after_as_of`. | **Upstream/policy:** Finance should approve the close cutoff; use a later cutoff for a finalized quarter. |
| **Discount units are ambiguous.** Seven fee lines contain values mixing fractions such as `0.1` with percentage points such as `5.0`; 13 are blank. | Profile raw `discount_pct` values and compare their formats; intent cannot be inferred from the values alone. | The model applies **$59,143** of Q2 discounts ($50,143 case, $9,000 platform) under its documented assumption. The difference under other interpretations is unknown without source semantics. | Normalize values with absolute value ≤1 as fractions, larger values as percentage points, and blanks as zero. | No dbt test can determine the intended unit from these source values. | **Upstream:** Contracting should store a typed fraction or explicit unit and validate it at entry. |

Known-safe source variations are normalized in staging. Warning tests surface conditions requiring owner review; error-level tests enforce latest-completed-case coverage, adjustment coverage, unique event keys, amount reconciliation, and completed-only case revenue.

## Part 3. LLM-ready pipeline and reliance

The project gives a consumer dbt model/column descriptions, two marts-only answer queries,
[`docs/semantic_contract.md`](docs/semantic_contract.md), a machine-readable
[`llm/metric_catalog.yml`](llm/metric_catalog.yml), and
[`llm/evaluation_cases.csv`](llm/evaluation_cases.csv). These state grains, documented formulas,
as-of behavior, source limits, and examples that require a refusal instead of inference. The
optional chatbot was not built; the evaluation cases are specifications, not claimed model
test results.

The dbt semantic models and metrics are defined in `models/schema.yml`. Building with
`--target motherduck` creates the underlying RAW, CONFORM, and PUBLISH relations and the time
spine, but does not deploy a queryable semantic layer or API inside MotherDuck. A compatible
MetricFlow/dbt Semantic Layer integration is required to query those definitions semantically.

The local build completed with 55 passes, 15 known data-quality warnings, and no errors. The
most recent `dbt build --target motherduck` completed with the same results, and a direct query
confirmed `PUBLISH.fct_revenue` was accessible. `dbt docs generate` succeeds, and the two answer
CSVs can be regenerated by running their SQL against the built marts. These checks cover the
pipeline and answer contract, not an LLM's accuracy.
Before Finance relies on generated answers, I would require Finance/Contracting sign-off on
metric and close definitions, reviewed expected-answer evaluations over edge cases, lineage to
source postings, access controls, query/result logging, monitoring for abstentions and numeric
errors, and a human reconciliation/approval path. The current extracts are synthetic; for real
PHI I would not send row-level member data to an external model and would first establish
approved hosting, minimization, access, retention, and audit controls.

## Part 4a. Analytics engineering strategy

### 1. First three builds or changes

1. **Agree source contracts and grains.** With the five available sources, document episode
   identity and current-status selection, fee effective dates and discount units, adjustment
   memo/version rules, and program-to-account rollups. Assign named owners to Salesforce, the
   care platform, Contracting, and NetSuite. This unblocks reliable joins and makes source
   defects and policy decisions attributable.
2. **Publish tested revenue and utilization marts.** Build `fct_revenue` for recognized revenue
   components and `fct_risk` for fee-line pacing. Preserve explicit unmapped buckets and
   source-quality warnings, and reconcile employer-month totals for Finance while giving Client
   Success a separate utilization signal. This unblocks reconciled reporting and answers against
   approved, repeatable data.
3. **Gate production changes.** Protect `main`, require pull requests, run the dbt build and
   docs generation in CI, and deploy to MotherDuck only from reviewed code. This unblocks
   repeatable collaboration among four analysts without relying on a person's local database.

### 2. Canonical metric

**Recognized case-rate revenue** is the contracted fee for each episode whose latest record
overall has status `COMPLETED`, multiplied by `1 - normalized discount fraction`, and assigned
to the surgery month. It excludes platform fees and adjustments, which are separate components
under their own rules. Finance must approve recognition and discount treatment, Contracting
must confirm rates and discount units, and the operational owner must confirm the meaning of
`COMPLETED`. The calculation belongs in `fct_revenue`, its column and grain definitions belong
in `models/schema.yml`, and the dashboard-facing definition belongs in
`llm/metric_catalog.yml` or the semantic contract. The Q2 analysis is a reporting cutoff and
rollup, not the canonical definition.

### 3. Controls for four analysts

- **Contracts:** Make published marts enforced with explicit column names and types.
- **Tests:** Keep not-null, unique, relationship, accepted-value, latest-status, adjustment,
  component coverage, event uniqueness, and revenue reconciliation tests. Critical invariants
  must fail CI; source-quality warnings can remain warnings until owners resolve them.
- **CI and deployments:** Run `dbt build --target local` and `dbt docs generate` on every pull
  request. Deploy to MotherDuck only from protected `main`, and reconcile before and after any
  metric or revenue-total change.
- **Ownership and review:** Name a data/product owner for each published mart. Finance reviews
  metric and recognition changes; Contracting or the source owner reviews fees and source
  contracts; a second engineer reviews implementation. No person may merge their own metric
  change.

### 4. What not to build in the first quarter

Do not build a dashboard until the agreed rules and edge-case decisions are confirmed as
production definitions and the marts reconcile to source data. Do not build an
individual-member utilization denominator until authoritative eligibility and enrollment-period
data exist. Do not build a savings estimate until a counterfactual and validated baseline are
agreed. Do not build an unrestricted natural-language SQL agent until the semantic layer and
access controls are governed and tested.

## Part 4b. AI usage log

- **Copilot AI assistant in VS Code:** asked to inspect the supplied data/project, implement the
  dbt staging/intermediate/mart layer, create tests and answer SQL, quantify data issues, and
  draft setup/semantic/findings documentation. Copilot assisted with analysis of the synthetic
  extracts; all reported figures were checked with DuckDB queries and the built models.
- **Python CSV profiling and DuckDB:** used locally to count rows, identify formats/duplicates,
  reconcile the marts, and export the required CSV answers.
- **dbt CLI:** used for seed loading, local builds/tests, docs generation, and a full
  `dbt build --target motherduck` (55 passes, 15 known data-quality warnings, 0 errors). A
  direct query confirmed `PUBLISH.fct_revenue` was accessible.
- No end-user chatbot or automated LLM answer service was built or used. The source extracts
  are synthetic. No access token or PHI is included in the repository.

## Part 4c. One catch

An initial model draft filtered completed case revenue to fee-line effective dates. That excluded
four completed May cases assigned to FEE-316, whose effective start is June 1, reducing revenue
by $16,800. Comparing the SQL to the exercise's explicit rule—charge the referenced case rate
for every episode whose latest record overall is COMPLETED—revealed the mismatch. I removed
that filter, retained the cases, added `warn_completed_case_outside_fee_window`, and documented
that Contracting must validate the four assignments. The resulting build still passes its
financial tests while surfacing the source conflict as a warning.
