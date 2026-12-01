import csv
import os
from pathlib import Path

import duckdb


PROJECT_DIR = Path(__file__).resolve().parents[1]
ANSWER_QUERIES = {
    "q2_2026_revenue_by_employer.sql": "q2_2026_revenue_by_employer.csv",
    "q2_2026_utilization_risk.sql": "q2_2026_utilization_risk.csv",
}


def main():
    database_path = os.environ.get("DBT_DUCKDB_PATH")
    if not database_path:
        raise SystemExit("Set DBT_DUCKDB_PATH to the local carrum.duckdb file before exporting.")
    if not Path(database_path).is_file():
        raise SystemExit(f"DuckDB file not found: {database_path}. Run `dbt build` first.")

    answer_dir = PROJECT_DIR / "answers"
    answer_dir.mkdir(exist_ok=True)

    with duckdb.connect(database_path, read_only=True) as connection:
        for query_name, output_name in ANSWER_QUERIES.items():
            query_path = PROJECT_DIR / "analyses" / query_name
            result = connection.execute(query_path.read_text(encoding="utf-8"))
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
