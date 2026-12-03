import argparse
import csv
import os
from pathlib import Path

import duckdb
import yaml
from jinja2 import Environment, StrictUndefined


PROJECT_DIR = Path(__file__).resolve().parents[1]
ANSWER_QUERIES = {
    "q2_2026_revenue_by_employer.sql": "q2_2026_revenue_by_employer.csv",
    "q2_2026_utilization_risk.sql": "q2_2026_utilization_risk.csv",
}


def load_dbt_vars(override_yaml):
    project_config = yaml.safe_load(
        (PROJECT_DIR / "dbt_project.yml").read_text(encoding="utf-8")
    )
    variables = project_config.get("vars") or {}
    if not isinstance(variables, dict):
        raise SystemExit("The `vars` section in dbt_project.yml must be a mapping.")

    variables = dict(variables)
    if override_yaml:
        overrides = yaml.safe_load(override_yaml)
        if not isinstance(overrides, dict):
            raise SystemExit("The --vars value must be a YAML mapping.")
        variables.update(overrides)
    return variables


def render_query(query_text, variables):
    def dbt_var(name, default=None):
        if name in variables:
            return variables[name]
        if default is not None:
            return default
        raise ValueError(f"dbt variable {name!r} is not defined.")

    environment = Environment(undefined=StrictUndefined)
    environment.globals["var"] = dbt_var
    return environment.from_string(query_text).render()


def main():
    parser = argparse.ArgumentParser(description="Export the project answer queries to CSV.")
    parser.add_argument(
        "--vars",
        dest="dbt_vars",
        help="YAML mapping of dbt variable overrides, for example '{as_of_date: 2026-06-30}'.",
    )
    args = parser.parse_args()

    database_path = os.environ.get("DBT_DUCKDB_PATH")
    if not database_path:
        raise SystemExit("Set DBT_DUCKDB_PATH to the local carrum.duckdb file before exporting.")
    if not Path(database_path).is_file():
        raise SystemExit(f"DuckDB file not found: {database_path}. Run `dbt build` first.")
    variables = load_dbt_vars(args.dbt_vars)

    answer_dir = PROJECT_DIR / "answers"
    answer_dir.mkdir(exist_ok=True)

    with duckdb.connect(database_path, read_only=True) as connection:
        for query_name, output_name in ANSWER_QUERIES.items():
            query_path = PROJECT_DIR / "analyses" / query_name
            query_text = render_query(query_path.read_text(encoding="utf-8"), variables)
            result = connection.execute(query_text)
            output_path = answer_dir / output_name
            columns = [column[0] for column in result.description]
            currency_columns = {
                index for index, column in enumerate(columns) if column.endswith("_usd")
            }
            with output_path.open("w", newline="", encoding="utf-8") as output_file:
                writer = csv.writer(output_file)
                writer.writerow(columns)
                for row in result.fetchall():
                    formatted_row = [
                        f"{value:.2f}"
                        if index in currency_columns and value is not None
                        else value
                        for index, value in enumerate(row)
                    ]
                    writer.writerow(formatted_row)
            print(f"Wrote {output_path}")


if __name__ == "__main__":
    main()
