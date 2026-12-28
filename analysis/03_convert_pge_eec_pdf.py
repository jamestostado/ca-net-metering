"""
03_convert_pge_eec_pdf.py
Extract PG&E Solar Billing Plan Energy Export Credit (EEC) values from a
PG&E "EEC Values Price Sheet" PDF into a long CSV for PostgreSQL.

PG&E publishes these values only as one-page PDF sheets (SCE and SDG&E
publish CSV files). Each sheet:
  * title: "<calendar year> Energy Export Credit (EEC) Values -
    <vintage> Interconnection Application Year"
    (e.g. sheet "2026" = vintage 2026, values for calendar year 2027)
  * top table = Weekday, bottom table = Weekend/Holiday
  * 24 rows (12:00 AM ... 11:00 PM) x 12 months x (Produced, Delivered)
    "Produced" = generation component, "Delivered" = delivery component;
    total export credit = Produced + Delivered (PG&E "How To" guide)

The script checks the structure (48 rows of 24 values) and stops if the
PDF does not match, rather than guessing. Values are written as text,
exactly as printed (without "$").

Run on the Mac (Anaconda Python; needs pypdf: pip install pypdf):
  python analysis/03_convert_pge_eec_pdf.py "<price sheet>.pdf" ~/Documents/nem/export_rates/pge/pge_eec_2025.csv
"""
import csv
import re
import sys
from pathlib import Path

from pypdf import PdfReader

MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
          "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
TITLE = re.compile(r"(\d{4}) Energy Export Credit \(EEC\) Values\s*-\s*(\d{4}) Interconnection Application Year")
VALUE = re.compile(r"\$(\d+\.\d+)")


def main(src, out):
    src, out = Path(src).expanduser(), Path(out).expanduser()
    text = "\n".join(page.extract_text() for page in PdfReader(src).pages)

    title = TITLE.search(text)
    if not title:
        sys.exit("Could not find the sheet title (calendar year / application year).")
    calendar_year, vintage = title.group(1), title.group(2)

    # Data rows: lines that hold exactly 24 dollar values
    rows = [VALUE.findall(line) for line in text.splitlines()]
    rows = [r for r in rows if len(r) == 24]
    if len(rows) != 48:
        sys.exit(f"Expected 48 rows of 24 values (24 weekday + 24 weekend), found {len(rows)}.")

    records = []
    for i, values in enumerate(rows):
        day_type = "Weekday" if i < 24 else "Weekend"     # top table = weekday (checked against the page image)
        hour = i % 24                                       # 12:00 AM = 0 ... 11:00 PM = 23
        for m, month in enumerate(MONTHS):
            produced, delivered = values[2 * m], values[2 * m + 1]
            records.append(["PGE", f"NBT{vintage[-2:]}", calendar_year, month, day_type, hour, "generation", produced, src.name])
            records.append(["PGE", f"NBT{vintage[-2:]}", calendar_year, month, day_type, hour, "delivery",   delivered, src.name])

    with open(out, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["utility", "rate_name", "calendar_year", "month", "day_type", "hour",
                    "component", "value", "source_file"])
        w.writerows(records)

    print(f"Sheet: vintage {vintage} (rate NBT{vintage[-2:]}), calendar year {calendar_year}")
    print(f"Rows written: {len(records)} (expected 2 day types x 24 hours x 12 months x 2 components = 1,152)")
    print("Saved:", out)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("Usage: python 03_convert_pge_eec_pdf.py <price_sheet.pdf> <output.csv>")
    main(sys.argv[1], sys.argv[2])
