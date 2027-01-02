"""
12_build_powerbi_workbook.py
Combine the five dashboard CSV exports into one Excel workbook (one sheet per
table) so the Power BI service can import them as a single semantic model.

The Power BI web service imports one uploaded file per semantic model, and this
project has no OneDrive, so a single workbook is the simplest way to keep all
five tables in one model.

Also converts Postgres boolean text (t/f) to real True/False values, and keeps
ZIP codes (zcta) as text so leading zeros are not lost.

Run on the Mac (Anaconda base env) from the repo folder:
    python analysis/12_build_powerbi_workbook.py ~/Documents/nem/exports

Output: <exports folder>/ca_net_metering_powerbi.xlsx  (data file; not committed)
"""
import sys
from pathlib import Path

import pandas as pd

# sheet name (shown as the table name in Power BI) -> exported CSV
TABLES = {
    "Adoption by year":     "v_adoption_by_year.csv",
    "Applications monthly": "v_applications_monthly.csv",
    "Savings model":        "v_savings_model.csv",
    "ZIP equity":           "v_zip_equity.csv",
    "Duck curve":           "v_duck_curve.csv",
}
BOOL_COLUMNS = {"is_partial_year", "in_equity_sample"}   # written by Postgres as t/f
TEXT_COLUMNS = {"zcta"}                                  # keep leading zeros


def main(export_dir: Path) -> None:
    out_path = export_dir / "ca_net_metering_powerbi.xlsx"
    with pd.ExcelWriter(out_path, engine="openpyxl") as writer:
        for sheet, csv_name in TABLES.items():
            df = pd.read_csv(export_dir / csv_name,
                             dtype={c: str for c in TEXT_COLUMNS})
            for col in BOOL_COLUMNS & set(df.columns):
                bad = set(df[col].dropna().unique()) - {"t", "f"}
                if bad:
                    raise ValueError(f"{csv_name}.{col}: unexpected values {bad}")
                df[col] = df[col].map({"t": True, "f": False})
            df.to_excel(writer, sheet_name=sheet, index=False)
            print(f"{sheet:<22} {len(df):>6,} rows  <- {csv_name}")
    print(f"\nSaved {out_path}")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: python analysis/12_build_powerbi_workbook.py <exports folder>")
    main(Path(sys.argv[1]).expanduser())
