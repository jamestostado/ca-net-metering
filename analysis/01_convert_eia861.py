"""
01_convert_eia861.py
Convert the EIA-861 net metering workbook (utility-level sheet) into a
long-format CSV that PostgreSQL can load with \\copy.

Why a conversion step:
  * \\copy cannot read Excel files.
  * The sheet has 3 stacked header rows (technology / measure / sector)
    and over 100 data columns. Reshaping wide -> long gives a table with
    a fixed set of columns: one row per utility x technology x measure x sector.

What is NOT changed:
  * Every value stays as text, exactly as in the workbook. EIA's "." for
    "no data" is kept as "." (handled in SQL cleaning).
  * All states and all rows are kept (including EIA "State Adjustment"
    rows), so the SQL checks can see everything.

Run on the Mac (Anaconda Python):
  python analysis/01_convert_eia861.py ~/Documents/nem/eia861/Net_Metering_2025.xlsx ~/Documents/nem/eia861/eia861_net_metering_2025.csv
"""
import re
import sys
from pathlib import Path

import pandas as pd

SHEET = "States- Utility Level"
HEADER_ROWS = 3


def snake(text):
    text = re.sub(r"[^A-Za-z0-9]+", "_", str(text)).strip("_").lower()
    return text


def main(src, out):
    src, out = Path(src).expanduser(), Path(out).expanduser()
    grid = pd.read_excel(src, sheet_name=SHEET, header=None, dtype=str)

    # The 3 header rows. Excel merged cells come through as blanks, so
    # carry each group label to the right until the next label starts.
    tech = grid.iloc[0].ffill()
    measure = grid.iloc[1].copy()
    sector = grid.iloc[2]
    # A measure label only carries within its own technology group
    for i in range(1, len(measure)):
        if pd.isna(measure.iloc[i]) and tech.iloc[i] == tech.iloc[i - 1]:
            measure.iloc[i] = measure.iloc[i - 1]

    data = grid.iloc[HEADER_ROWS:].reset_index(drop=True)
    data = data.dropna(how="all")  # drop completely empty rows

    # Identifier columns: the "Utility Characteristics" block, plus any
    # "Type" column (AC/DC for how capacity is reported)
    id_cols, value_cols = {}, []
    for c in grid.columns:
        if tech[c] == "Utility Characteristics":
            id_cols[c] = snake(sector[c])                       # year, state, utility_number, ...
        elif str(sector[c]).strip() == "Type":
            id_cols[c] = f"{snake(tech[c])}_{snake(measure[c])}_type"  # e.g. photovoltaic_capacity_mw_type
        else:
            value_cols.append(c)

    ids = data[list(id_cols)].rename(columns=id_cols)
    print("Identifier columns:", list(ids.columns))

    frames = []
    for c in value_cols:
        part = ids.copy()
        part["technology"] = tech[c]
        part["measure"] = measure[c]
        part["sector"] = sector[c]
        part["value"] = data[c]
        frames.append(part)

    long = pd.concat(frames, ignore_index=True)
    long["source_file"] = src.name
    long.to_csv(out, index=False)

    print(f"Utility rows in sheet: {len(data)}")
    print(f"Value columns: {len(value_cols)}")
    print(f"Long rows written: {len(long)} (= utility rows x value columns)")
    print("Technologies:", long['technology'].dropna().unique().tolist())
    print("Columns written:", list(long.columns))
    print("Saved:", out)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("Usage: python 01_convert_eia861.py <input.xlsx> <output.csv>")
    main(sys.argv[1], sys.argv[2])
