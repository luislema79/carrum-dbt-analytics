# Findings: Q2 2026 revenue and utilization

## 2a. Recognized revenue

The modeled Q2 result, using the June 30, 2026 as-of cutoff, is **$1,338,651.16**:

| Q2 component | Amount |
|---|---:|
| Completed case-rate revenue, net of discounts | $1,052,785.00 |
| Platform fees, net of discounts | $310,500.00 |
| NetSuite adjustments posted by June 30 | -$24,633.84 |
| **Total** | **$1,338,651.16** |

| Surgery/billing month | Case revenue | Platform fees | Adjustments | Total |
|---|---:|---:|---:|---:|
| April | $316,758.00 | $103,500.00 | -$27,770.80 | $392,487.20 |
| May | $411,956.00 | $103,500.00 | $3,136.96 | $518,592.96 |
| June | $324,071.00 | $103,500.00 | $0.00 | $427,571.00 |
| **Q2** | **$1,052,785.00** | **$310,500.00** | **-$24,633.84** | **$1,338,651.16** |

The employer-level and monthly component output is in
[`answers/q2_2026_revenue_by_employer.csv`](answers/q2_2026_revenue_by_employer.csv). The
unmapped bucket totals **$77,850.00** ($54,000 case revenue + $27,000 platform fees - $3,150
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
and 26 adjustment rows. Dollar effects are Q2 values unless noted. Warning tests are intentional
and leave the build successful; the upstream source owners should correct source defects.

| Finding and detection | Magnitude / effect on 2a or 2b | Model treatment and dbt detection | Proper fix |
|---|---|---|---|
| **Repeated episode events.** `episode_id` is an event-history key, not a row key; repeated rows include status transitions. After exact de-duplication, 347 completed case-rate event rows would sum to $1,074,041 if treated as current. | Selecting the latest event as of June 30 produces 340 priced Q2 completions and $1,052,785, avoiding **$21,256** of stale-completion revenue. Separately, using all rows after the cutoff would give 347 completions / $1,075,057 (+7 / +$22,272). | `int_episode_current_status` takes the latest eligible event. `warn_episode_updates_after_as_of` reports 92 post-cutoff rows across 92 episode IDs; 79 IDs have no record by the cutoff. The model excludes all events after the cutoff. | Care platform/data extract: provide a consistent snapshot timestamp and an event-history contract. |
| **22 exact duplicate episode rows.** Found by grouping all source columns. | A naive raw event sum would add **$65,331** of duplicate Q2 case revenue. The mart counts one current episode, so duplicates do not inflate its output. | `stg_care_platform_episodes` uses `distinct`; `warn_episode_source_duplicates` reports the 22 duplicate groups. | Care platform extract should guarantee event-row uniqueness or publish a stable event ID. |
| **5 completed episodes have no surgery date.** All have a Q2 `invoice_month`, but that field is not the recognized-revenue date. | Their referenced case fee rates total **$16,100**. They are excluded from Q2 because the required surgery month cannot be established; using invoice month as a substitute would add that amount without evidence. | `warn_completed_episode_missing_surgery_date`; the revenue model requires a parsed surgery date. | Care platform must populate the actual surgery date. |
| **Mixed date and billing-month formats.** Nine surgery dates use `MM/DD/YYYY`; two adjustments use `04/2026` and `2026-5`. | The alternate date formats parse with no metric change. The two adjustment rows total **-$14,531.46**; failing to normalize them would omit those credits and overstate net revenue by $14,531.46. | Staging parses both surgery formats and normalizes both month formats. `warn_adjustment_month_failed_to_parse` passes now and warns on future unparseable nonblank values. | Standardize source exports to ISO dates and `YYYY-MM`. |
| **Invoice month differs from surgery month.** In Q2, four completed priced episodes differ. | $5,992 is labeled May by the invoice job but occurred in April; $5,600 is labeled June but occurred in May. Using invoice month would shift those amounts between months; Q2 total is unchanged. The all-period warning finds 18 such episodes. | `invoice_month` is retained only for investigation; the mart uses surgery date. `warn_invoice_month_differs_from_surgery_month` warns. | Care platform/billing integration should reconcile and correct the upstream billing month. |
| **Fee references without a case-rate price.** Fifteen Q2 completed episodes reference unknown `FEE-999`; six Q2 completions reference `FEE-403`, which exists but is a PLATFORM_FEE line. | **21 completed Q2 episodes cannot be priced as case revenue** from these extracts. Their value is unknowable, so they are excluded rather than guessed. The scheduled FEE-403 monthly platform fee remains recognized separately. | Relationship and `warn_episode_fee_id_not_in_schedule` tests detect FEE-999; `warn_episode_fee_is_not_case_rate` detects the six platform-fee references. | Care platform and contracting data owners should reconcile fee IDs and enforce case-fee-only episode references. |
| **Completed cases outside a fee line's effective dates.** Four FEE-316 episodes have May surgery dates, but FEE-316 starts June 1. | The exercise's rule prices each completed episode by its referenced case-rate line, so the four are included at $4,200 each: **$16,800**. This may be contractually wrong and needs review. | `warn_completed_case_outside_fee_window` reports the four rows; the revenue model follows the stated completed-case rule rather than silently dropping them. | Contracting and care platform should verify whether the fee ID or effective date is wrong. |
| **Two overlapping CASE_RATE fee-line pairs.** FEE-301/FEE-302 both cover PRG-201 all year; FEE-309/FEE-316 overlap for PRG-208 from June. | No direct 2a change because episodes carry a fee ID. Whether the projections overlap in scope—and therefore make 2b's expected volume too high—cannot be determined from the available columns. | `warn_overlapping_case_fee_lines`; pacing remains at fee-line grain. | Contracting should document procedure/scope for each fee line or remove unintended overlaps. |
| **Two fees start before the Salesforce go-live date.** PRG-210 goes live May 1; FEE-311 and FEE-405 start April 1. | Under the explicit fee-effective-date rule, April's **$12,500 platform fee** is included. Confirm the pre-launch billing with Finance; it is not suppressed by the later Salesforce date. | `warn_fee_effective_before_program_go_live`. | Salesforce and contracting owners should reconcile service start and billing effective dates. |
| **Missing attribution.** FEE-390 (CASE_RATE) and FEE-490 (PLATFORM_FEE) have no program; memo CM-10812 references nonexistent PRG-299. | Q2 includes **$54,000** from FEE-390, **$27,000** from FEE-490, and **-$3,150** from CM-10812 in the unmapped bucket. FEE-390 also appears in utilization at $5,013.70 to-date risk, with no CS owner. | Retained under `UNMAPPED / UNATTRIBUTED`. `warn_adjustment_program_not_found`, relationship tests, and `warn_episode_fee_id_not_in_schedule` expose unresolved links. | Contracting/NetSuite/Salesforce owners should provide valid program IDs and a mapping for legacy fee lines. |
| **One missing account parent.** EMP-108 points to nonexistent EMP-150. | No amount is dropped; Harrow Hospitality is reported under EMP-108 with **$122,084.16** Q2 revenue. The intended corporate roll-up cannot be confirmed. | Falls back to the account itself and flags `has_missing_parent`; `warn_account_parent_not_found` reports it. | Salesforce account hierarchy owner should resolve the parent ID. |
| **Duplicate NetSuite memo.** CM-10491 appears twice with the same April amount of -$5,039.37. | Deduplication prevents the Q2 total from being reduced twice. A raw sum would understate revenue by **$5,039.37**. | Exact duplicates are removed in staging; `int_adjustments_as_of` retains one memo ID. `warn_adjustment_source_duplicates` warns. | NetSuite extract should ensure memo-row uniqueness or include line IDs if repeated memo IDs are legitimate. |
| **Four Q2 adjustments posted after the cutoff.** Their billing month is June, but posting dates are in July. | They total **-$57,093.97**. Excluded at the June 30 cutoff; including the later postings would reduce this as-of Q2 result by that amount. This is a timing policy, not a missing-record fix. | `int_adjustments_as_of` filters by `posted_date`; `warn_adjustments_posted_after_as_of` reports the four rows. | Finance must approve the close policy and rerun with a later as-of date for a finalized quarter. |
| **Discount-unit ambiguity.** Seven fee lines have values; `0.1`, `0.15`, etc. coexist with `5.0` and `12.0`; 13 are blank. | The project interprets values with absolute value ≤1 as fractions, values >1 as percentage points, and blanks as 0%. Q2 discounts total **$58,415** ($49,415 case, $9,000 platform). Alternative source semantics would change recognized revenue. | Normalized in `stg_contract_fee_schedule`; assumption is documented in README and metric catalog. No test can infer the user's intended unit from these values. | Contracting tool should store a typed decimal fraction or explicit unit and validate it at entry. |

Known-safe source variations are handled in staging; known defects that affect interpretation emit
warnings, while the two accounting invariants and monthly mart grain are error-level singular
tests.

## Part 3. LLM-ready pipeline and reliance

The project gives a consumer dbt model/column descriptions, two marts-only answer queries,
[`docs/semantic_contract.md`](docs/semantic_contract.md), a machine-readable
[`llm/metric_catalog.yml`](llm/metric_catalog.yml), and
[`llm/evaluation_cases.csv`](llm/evaluation_cases.csv). These state grains, approved formulas,
as-of behavior, source limits, and examples that require a refusal instead of inference. The
optional chatbot was not built; the evaluation cases are specifications, not claimed model
test results.

The dbt semantic models and metrics are defined in `models/schema.yml`. Building with
`--target motherduck` creates the underlying RAW, CONFORM, and PUBLISH relations and the time
spine, but does not deploy a queryable semantic layer or API inside MotherDuck. A compatible
MetricFlow/dbt Semantic Layer integration is required to query those definitions semantically.

I checked that the local `dbt build` completes, both singular reconciliation/business-rule tests
pass, `dbt docs generate` succeeds, and the two answer CSVs can be regenerated by running their
SQL against the built marts. This checks the pipeline and answer contract, not an LLM's accuracy.
Before Finance relies on generated answers, I would require Finance/Contracting sign-off on
metric and close definitions, reviewed expected-answer evaluations over edge cases, lineage to
source postings, access controls, query/result logging, monitoring for abstentions and numeric
errors, and a human reconciliation/approval path. The current extracts are synthetic; for real
PHI I would not send row-level member data to an external model and would first establish
approved hosting, minimization, access, retention, and audit controls.

## Part 4a. Analytics engineering strategy

1. **Make source ownership and grains explicit first.** Agree on episode/event identity, snapshot
   cutoffs, parent-account roll-up, fee-line scope, adjustment close rules, and named owners for
   Salesforce, care platform, contracting, and NetSuite. This prevents the same source defects
   from being repeatedly “fixed” differently in reports.
2. **Publish tested finance and utilization marts next.** Keep revenue at employer-month grain
   and pacing at fee-line grain, with explicit unmapped buckets and source-quality warnings.
   Finance can reconcile the quarter while Client Success can see a separate utilization signal.
3. **Put controlled changes around those definitions.** Pin adapter/Core versions; require
   pull-request review by Finance for revenue logic and by the data owner for source contracts;
   run `dbt build` and `dbt docs generate` in CI; protect the main branch; and require tests for
   keys, relationships, and reconciliations. A changed canonical metric needs a reviewed
   definition and before/after reconciliation, not just a passing SQL edit.

Canonical metric: **recognized case-rate revenue** is the contracted rate, net of normalized
line discount, for each currently COMPLETED episode, assigned to its surgery month. Finance
owns recognition and discount policy; Contracting confirms rates/discount units; Client Success
confirms that “completed” is the right operational completion state. The definition belongs in
the case-revenue model, its schema documentation, and the semantic contract.

I would not build a dashboard, individual-member utilization denominator, savings estimate, or
unrestricted natural-language SQL agent in the first quarter. Those need authoritative
eligibility/counterfactual data, metric approval, and safe access boundaries first.

## Part 4b. AI usage log

- **Copilot AI assistant in VS Code:** asked to inspect the supplied data/project, implement the
  dbt staging/intermediate/mart layer, create tests and answer SQL, quantify data issues, and
  draft setup/semantic/findings documentation. All reported figures were checked with DuckDB
  queries and the built models.
- **Python CSV profiling and DuckDB:** used locally to count rows, identify formats/duplicates,
  reconcile the marts, and export the required CSV answers.
- **dbt CLI:** used for seed loading, local builds/tests, the MotherDuck connection check, and
  docs generation.
- No chatbot or external LLM was used to generate answers from the data. The source extracts are
  synthetic. No access token or PHI is included in the repository.

## Part 4c. One catch

An initial model draft filtered completed case revenue to fee-line effective dates. That excluded
four completed May cases assigned to FEE-316, whose effective start is June 1, reducing revenue
by $16,800. Comparing the SQL to the exercise's explicit rule—charge the referenced case rate
for every current completed episode—revealed the mismatch. I removed that filter, retained the
cases, added `warn_completed_case_outside_fee_window`, and documented that Contracting must
validate the four assignments. The resulting build still passes its financial tests while
surfacing the source conflict as a warning.
