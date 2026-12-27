"""
02_convert_eia861_sales.py
Convert the EIA-861 "Sales to Ultimate Customers" workbook (sheet
"States") into a long-format CSV that PostgreSQL can load with \\copy.

Same approach as 01_convert_eia861.py:
  * The sheet has 3 stacked header rows: sector (RESIDENTIAL, ...),
    measure (Revenues, Sales, Customers) and unit (Thousand Dollars,
    Megawatthours, Count). Wide -> long gives one row per
    utility row x sector x measure.
  * Values stay as text exactly as in the workbook; all states and all
    rows are kept (the SQL checks see everything).

Why this file matters: revenue / sales = average price per kWh, and
sales / customers = average use per customer, by utility and sector.
In California, rows are split by "Service Type" (Bundled vs Delivery,
the latter for customers whose energy comes from a community choice
aggregator), so prices must be computed from Bundled rows only.

Run on the Mac (Anaconda Python):
  python analysis/02_convert_eia861_sales.py ~/Documents/nem/ca-net-metering/eia861/Sales_Ult_Cust_2025.xlsx ~/Documents/nem/ca-net-metering/eia861/eia861_sales_2025.csv
"""
import re
import sys
from pathlib import Path

import pandas as pd

SHEET = "States"
HEADER_ROWS = 3

# Readable names for the identifier columns (header text -> column name)
ID_NAMES = {
    "data_year": "data_year",
    "utility_number": "utility_number",
    "utility_name": "utility_name",
    "part": "part",
    "service_type": "service_type",
    "data_type_o_observed_i_imputed": "data_type",   # O = observed, I = imputed
    "state": "state",
    "ownership": "ownership",
    "ba_code": "ba_code",
}


def snake(text):
    return re.sub(r"[^A-Za-z0-9]+", "_", str(text)).strip("_").lower()


def main(src, out):
    src, out = Path(src).expanduser(), Path(out).expanduser()
    grid = pd.read_excel(src, sheet_name=SHEET, header=None, dtype=str)

    sector = grid.iloc[0].ffill()        # RESIDENTIAL, COMMERCIAL, ... (merged cells)
    measure = grid.iloc[1].copy()        # Revenues, Sales, Customers
    unit = grid.iloc[2]                  # Thousand Dollars, Megawatthours, Count
    for i in range(1, len(measure)):     # carry measure labels within a sector block
        if pd.isna(measure.iloc[i]) and sector.iloc[i] == sector.iloc[i - 1]:
            measure.iloc[i] = measure.iloc[i - 1]

    data = grid.iloc[HEADER_ROWS:].reset_index(drop=True).dropna(how="all")

    id_cols, value_cols = {}, []
    for c in grid.columns:
        if sector[c] == "Utility Characteristics":
            name = snake(unit[c])
            id_cols[c] = ID_NAMES.get(name, name)
        else:
            value_cols.append(c)

    ids = data[list(id_cols)].rename(columns=id_cols)
    print("Identifier columns:", list(ids.columns))

    frames = []
    for c in value_cols:
        part = ids.copy()
        part["sector"] = sector[c]
        part["measure"] = measure[c]
        part["unit"] = unit[c]
        part["value"] = data[c]
        frames.append(part)

    long = pd.concat(frames, ignore_index=True)
    long["source_file"] = src.name
    long.to_csv(out, index=False)

    print(f"Utility rows in sheet: {len(data)}")
    print(f"Value columns: {len(value_cols)}")
    print(f"Long rows written: {len(long)} (= utility rows x value columns)")
    print("Sectors:", long["sector"].dropna().unique().tolist())
    print("Columns written:", list(long.columns))
    print("Saved:", out)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("Usage: python 02_convert_eia861_sales.py <input.xlsx> <output.csv>")
    main(sys.argv[1], sys.argv[2])
