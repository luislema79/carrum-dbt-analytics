# Carrum revenue and utilization analytics

This dbt Core project builds local DuckDB marts from the five synthetic extracts in `seeds/`.
The extracts are dbt seeds so a clean clone needs no source files outside the repository. The
seed tables are loaded as text; staging models handle parsing, normalization, deduplication,
and typing.

## Requirements

- Windows 10/11 and Python 3.10+
- Git
- No Docker, cloud warehouse, or MotherDuck account is required for the local build

## Clean-clone setup (Command Prompt)

Replace `<repository-url>` with the URL of the repository, then run these commands from
Command Prompt:

```cmd
git clone <repository-url> Carrum
cd Carrum\carrum
py -3.10 -m venv .venv
.venv\Scripts\activate.bat
python -m pip install --upgrade pip
python -m pip install -r requirements.txt
if not exist "%USERPROFILE%\.dbt" mkdir "%USERPROFILE%\.dbt"
if not exist "%USERPROFILE%\.dbt\profiles.yml" copy profiles.yml.example "%USERPROFILE%\.dbt\profiles.yml"
set "DBT_DUCKDB_PATH=%CD%\carrum.duckdb"
dbt debug
dbt build
dbt docs generate
python scripts\export_answers.py
```

`dbt build` loads the checked-in CSVs as seeds, creates all staging/intermediate/mart models,
and runs generic and singular tests. `fct_revenue` keeps the latest available episode record
overall, plus full platform-fee month and adjustment posting history. The Q2 answer applies its
surgery-date, posting-date, and report-period cutoffs in the analysis query.
The exporter reads defaults from `dbt_project.yml`. Override variables there, or pass the same
YAML mapping to the build and exporter when changing them, for example:

```cmd
dbt build --vars "{as_of_date: '2026-06-30', report_start_month: '2026-04-01', report_end_month: '2026-06-01'}"
python scripts\export_answers.py --vars "{as_of_date: '2026-06-30', report_start_month: '2026-04-01', report_end_month: '2026-06-01'}"
```

To load or refresh only the CSV seed tables without building models, run `dbt seed`. A normal
clean-clone setup does not need a separate seed step because `dbt build` includes it.

The local database is written to `carrum.duckdb` under the project directory and is ignored by
Git. The exact build command recreates it from the included seeds. The default profile requires
`DBT_DUCKDB_PATH` so the database location is explicit and portable.

The project uses three schemas: `RAW` contains the seed CSVs loaded directly as tables without
model transformations; `CONFORM` contains the staging and intermediate models; and `PUBLISH`
contains `dim_account`, `dim_program`, the facts, and the daily time spine. `dim_program.account_id`
is the parent-resolved reporting account key that links programs to `dim_account`. The schema
names are kept exact by the project's `generate_schema_name` macro.

If `%USERPROFILE%\.dbt\profiles.yml` already exists, keep it and merge the `carrum` profile
from `profiles.yml.example`; do not overwrite other dbt profiles.

## Outputs

- `answers/q2_2026_revenue_by_employer.csv`: one row per reporting account (plus an explicitly
  labeled unmapped bucket), component totals by April, May, June, and for Q2.
- `answers/q2_2026_utilization_risk.csv`: fee-line shortfalls, pacing, estimated revenue at
  risk, and an escalation recommendation.
- `findings.md`: data-quality register, assumptions, strategy, AI usage, and what must be
  validated before an LLM is used for financial decisions.
- `docs/semantic_contract.md` and `llm/metric_catalog.yml`: definitions, grains, safe query
  rules, and explicit limits for an LLM consuming the project.

## Running the answers directly

The answer SQL files in `analyses/` read from the documented `PUBLISH` marts. The Q2 revenue
analysis filters CASE_RATE rows in `PUBLISH.fct_revenue` by surgery date, selects eligible
adjustment versions as of the cutoff, and aggregates at account-month grain. Episode status in
the fact is the latest available record overall, so a post-cutoff status update can change Q2
case revenue. The exporter renders dbt `var()` values using the project defaults or its optional
`--vars` YAML mapping. With the local environment activated and `DBT_DUCKDB_PATH` set, regenerate
the CSVs with `python scripts\export_answers.py`.

## Semantic models

`models/schema.yml` defines a MetricFlow semantic model and metrics for fee-line utilization
risk. `fct_revenue` contains the latest completed CASE_RATE row per episode, PLATFORM_FEE months,
and ADJUSTMENT history and is intentionally not exposed as a directly additive semantic model;
use the Q2 analysis, which filters case surgery dates and selects eligible adjustment memo
versions before aggregating.
`models/marts/time_spine_daily.sql` provides the daily time spine required by MetricFlow. The
pacing metric is a ratio of summed completed episodes to summed expected episodes, not an average
of fee-line ratios.

`dbt parse` and `dbt build` validate and build these definitions. The semantic models and metrics
are dbt metadata: `dbt build --target motherduck` builds their underlying `RAW`, `CONFORM`, and
`PUBLISH` relations and the time spine, but does not deploy a queryable semantic layer or API
inside MotherDuck. A compatible MetricFlow/dbt Semantic Layer integration is needed to query
those definitions. `dbt docs generate` documents the project but does not connect an LLM to the
metrics.

## Optional MotherDuck target

Local DuckDB is the default and is the required reproducible target. To use the optional
MotherDuck output in `profiles.yml.example`, create a MotherDuck token and store it as the
`MOTHERDUCK_TOKEN` environment variable. Do not commit the token or put it in a SQL/profile
file. Select it with `dbt build --target motherduck`; set `DBT_DUCKDB_PATH` only for local
builds.

## Business-rule decisions

- `as_of_date` defaults to 2026-06-30. `fct_revenue` keeps only each episode's latest available
  record overall when its status is COMPLETED; full episode status history remains in staging.
  The Q2 analysis filters surgery dates to the cutoff and adjustment postings to the cutoff, but
  a post-cutoff episode status update can change the Q2 result. Platform-fee months and adjustment
  history are retained in the fact without an as-of filter. The risk fact uses the cutoff for its
  utilization snapshot.
- Exact duplicate episode rows are removed before ranking episode records by latest timestamp.
- Surgery month, not the upstream `invoice_month`, determines case revenue month.
- Blank discount is 0%. As a historical-data assumption, values with absolute value at most 1
  are treated as fractions (`0.05` = 5%, `1.0` = 100%); values with absolute value greater than 1
  are percentage points (`5.0` = 5%).
- Inclusive calendar days define the prorated share of a case fee's effective window. Expected
  volume is prorated to the cutoff date. Revenue at risk is the current positive episode
  shortfall multiplied by the discounted case rate; it is not a forecast of eventual losses.
- A platform fee is recognized in full for any calendar month overlapping its effective
  window. Its discount is applied before monthly revenue is reported.
- Exact duplicate adjustment rows are removed in staging. The revenue analysis selects the
  latest eligible posting per `memo_id` from `fct_revenue` and aggregates adjustments at program
  and billing-month grain before adding them to discounted revenue. This assumes each memo ID
  identifies one adjustment; legitimate multiple lines need a line-level key. Unresolved
  attribution is retained in `UNMAPPED / UNATTRIBUTED` rather than silently dropped.
- An account rolls up to its named parent when that parent exists; otherwise it is reported
  under its own ID/name, with the missing hierarchy flagged as a data-quality warning.
- Contract fee lines with no program are still priced and reported in the unmapped bucket.
  Episode records with no matching fee line cannot be priced and are excluded from revenue.
- Completed case episodes with a known CASE_RATE fee are priced as instructed even if the surgery
  falls outside that line's effective dates; such cases trigger a warning for contract validation.
  Utilization pacing counts only completions inside the fee line's effective window.

## Tests and known data warnings

Unique keys, not-null constraints, and relationship tests cover core entities. Revenue tests
enforce completed-case event coverage, case-only pricing, component amount reconciliation, and
unique event keys.
Known source issues such as duplicate events/memos, unresolved IDs, late postings, date
mismatches, and contract-window inconsistencies are warnings, not build failures: the model
retains or explicitly excludes their financial impact and the findings document quantifies it.
New violations of financial invariants fail the build.

## Data and LLM limitations

The extracts do not provide eligible member counts, total covered lives, counterfactual savings,
clinical outcomes, or a complete authoritative parent-account hierarchy. Do not infer
utilization rates per member, savings, clinical quality, or unobserved finance postings from
these marts. See `docs/semantic_contract.md` before asking an LLM to query them.
