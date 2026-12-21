# Effectiveness of California Net Metering Policies

A PostgreSQL + Python analysis of how California's net metering policies (NEM 1.0, NEM 2.0, and the Net Billing Tariff) have affected rooftop solar adoption, customer savings, utility revenue, and grid operations.

> **Status:** In progress. The data layer is being built (Phase 1, starting 2026-12-21). Findings will be added after the analysis is complete.

---

## The question

[1–2 sentences: why net metering matters and what this project asks.]

Research questions:
1. How has net metering participation changed over time?
2. How much energy is exported, and how does that affect utility revenue?
3. Do solar customers save money, and how do savings differ across tariffs?
4. Are some demographic groups benefiting more than others?
5. How does net metering affect the grid at peak and off-peak hours?

Full scope: [`docs/requirements.md`](docs/requirements.md)

## Key findings

_To be added after the analysis. Every number here will link to the query or notebook that produced it._

## Data sources

| Source | What it provides | Years | Rows |
|---|---|---|---|
| [California DGStats](https://www.californiadgstats.ca.gov/downloads/) | Interconnected solar systems | TBD | TBD |
| SCE / SDG&E / PG&E rate tables | Net Surplus Compensation rates | TBD | TBD |
| [EIA-861](https://www.eia.gov/electricity/data/eia861/) | Net metering customers by utility | TBD | TBD |
| [EIA-930](https://www.eia.gov/survey/#eia-930) | Hourly CAISO demand | TBD | TBD |
| [CEC QFER](https://data.ca.gov/dataset/qfer-cec-1304-power-plant-owner-reporting-database) | Power plant data | TBD | TBD |
| [Solar Footprints](https://data.ca.gov/dataset/solar-footprints-in-california) | Rooftop vs. ground-mount area | — | TBD |
| [NREL NSRDB](https://nsrdb.nrel.gov/) | Hourly irradiance | TBD | TBD |
| [NASA POWER](https://power.larc.nasa.gov/) | Daily solar resource | TBD | TBD |
| U.S. Census ACS 5-year | Income and homeownership by ZCTA | TBD | TBD |

Row counts are filled in from `sql/04_dq_*.sql` results. Download steps are in [`data/README.md`](data/README.md).

## Data quality

[Summary of what was checked and found, linking to [`docs/validation_log.md`](docs/validation_log.md).]

## Repository structure

```
├── data/          Download instructions only (raw data is not committed)
├── sql/           Numbered scripts: run in order
├── analysis/      Python notebooks (read CSV exports of SQL views)
├── dashboard/     Power BI screenshots and PDF export
└── docs/          Requirements, data dictionary, validation log, methods
```

## Database schema

[Diagram or table: `raw` → `clean` → `analysis` views.]

## How to run

**Prerequisites:** PostgreSQL, Python 3 with pandas, and a free NREL API key.

```bash
# 1. Clone and configure
git clone <repo-url> && cd <repo>
cp .env.example .env              # add your NREL API key

# 2. Download data (see data/README.md)

# 3. Build the database
createdb nem
psql -d nem -f sql/01_create_schemas.sql
# ... run the remaining scripts in numerical order

# 4. Export the views to CSV and run the notebooks in analysis/
```

## Limitations

- Customer bills are **modeled**, not observed. Customer-level billing data is not public.
- ZIP codes are matched to Census ZCTAs approximately.
- [More to be added as found.]

## Tools

[List only the tools actually used, finalized at the end of the project.]

## Author

James Tostado: [LinkedIn / email]
