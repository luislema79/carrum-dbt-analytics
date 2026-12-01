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
and runs generic and singular tests. To change the reporting cutoff or Q2 period, override
`as_of_date`, `report_start_month`, and `report_end_month` in `dbt_project.yml` or pass them
with `--vars`.

The local database is written to `carrum.duckdb` under the project directory and is ignored by
Git. The exact build command recreates it from the included seeds. The default profile requires
`DBT_DUCKDB_PATH` so the database location is explicit and portable.

The project uses three schemas: `RAW` contains the seed CSVs loaded directly as tables without
model transformations; `CONFORM` contains the staging and intermediate models; and `PUBLISH`
contains the dimensions, facts, and daily time spine. The schema names are kept exact by the
project's `generate_schema_name` macro.

If `%USERPROFILE%\.dbt\profiles.yml` already exists, keep it and merge the `carrum` profile
from `profiles.yml.example`; do not overwrite other dbt profiles.

## Outputs

- `answers/q2_2026_revenue_by_employer.csv`: one row per employer (plus an explicitly labeled
  unmapped bucket), component totals by April, May, June, and for Q2.
- `answers/q2_2026_utilization_risk.csv`: fee-line shortfalls, pacing, estimated revenue at
  risk, and an escalation recommendation.
- `findings.md`: data-quality register, assumptions, strategy, AI usage, and what must be
  validated before an LLM is used for financial decisions.
- `docs/semantic_contract.md` and `llm/metric_catalog.yml`: definitions, grains, safe query
  rules, and explicit limits for an LLM consuming the project.

## Running the answers directly

The answer SQL files in `analyses/` read only from the documented `PUBLISH` marts. With the local
environment activated and `DBT_DUCKDB_PATH` set, regenerate the CSVs with
`python scripts\export_answers.py`.

## Semantic models

`models/schema.yml` defines MetricFlow semantic models and metrics for monthly employer revenue
and fee-line utilization risk. `models/marts/time_spine_daily.sql` provides the daily time spine
required by MetricFlow. The pacing metric is a ratio of summed completed episodes to summed
expected episodes, not an average of fee-line ratios.

`dbt parse` and `dbt build` validate and build these definitions. This dbt Core project does not
provide a semantic query API; an LLM or BI tool needs a compatible MetricFlow/dbt Semantic Layer
integration. `dbt docs generate` documents the project but does not connect an LLM to the metrics.

## Optional MotherDuck target

Local DuckDB is the default and is the required reproducible target. To use the optional
MotherDuck output in `profiles.yml.example`, create a MotherDuck token and store it as the
`MOTHERDUCK_TOKEN` environment variable. Do not commit the token or put it in a SQL/profile
file. Select it with `dbt build --target motherduck`; set `DBT_DUCKDB_PATH` only for local
builds.

## Business-rule decisions

- `as_of_date` defaults to 2026-06-30. Status events and adjustment memos posted after that
  date are excluded from the as-of results, even if they appear in the supplied extracts.
- For an episode, current status is the latest event at or before the cutoff. Exact duplicate
  episode rows are removed before ranking.
- Surgery month, not the upstream `invoice_month`, determines case revenue month.
- Blank discount is 0%. Values with absolute value at most 1 are interpreted as decimal
  fractions (for example `0.1` means 10%); values greater than 1 are interpreted as whole
  percentage points (for example `5` means 5%).
- Inclusive calendar days define the prorated share of a case fee's effective window. Expected
  volume is prorated to the cutoff date. Revenue at risk is the current positive episode
  shortfall multiplied by the discounted case rate; it is not a forecast of eventual losses.
- A platform fee is recognized in full for any calendar month overlapping its effective
  window. Its discount is applied before monthly revenue is reported.
- Exact duplicate adjustment rows are deduplicated by memo ID. Unresolved program/account
  attribution is retained in `UNMAPPED / UNATTRIBUTED` rather than silently dropped.
- An account rolls up to its named parent when that parent exists; otherwise it is reported
  under its own ID/name, with the missing hierarchy flagged as a data-quality warning.
- Contract fee lines with no program are still priced and reported in the unmapped bucket.
  Episode records with no matching fee line cannot be priced and are excluded from revenue.
- Completed case episodes with a known CASE_RATE fee are priced as instructed even if the surgery
  falls outside that line's effective dates; such cases trigger a warning for contract validation.
  Utilization pacing counts only completions inside the fee line's effective window.

## Tests and known data warnings

Unique keys, not-null constraints, and relationship tests cover core entities. Singular tests
enforce revenue-component reconciliation, monthly mart grain, and completed-only case revenue.
Known source issues such as duplicate events/memos, unresolved IDs, late postings, date
mismatches, and contract-window inconsistencies are warnings, not build failures: the model
retains or explicitly excludes their financial impact and the findings document quantifies it.
New violations of financial invariants fail the build.

## Data and LLM limitations

The extracts do not provide eligible member counts, total covered lives, counterfactual savings,
clinical outcomes, or a complete authoritative parent-account hierarchy. Do not infer
utilization rates per member, savings, clinical quality, or unobserved finance postings from
these marts. See `docs/semantic_contract.md` before asking an LLM to query them.
