# Data

Raw data files are **not** stored in this repository. They are too large, and every source is publicly available. Follow the steps below to download each one, then load them with the scripts in `/sql`.

Keep downloaded files outside the repo (for example `~/projects/nem-data/`) or in this folder. Git ignores everything here except this README.

| Source | Where to get it | Save to | Data current as of |
|---|---|---|---|
| California DGStats: Interconnected Applications | [californiadgstats.ca.gov/downloads](https://www.californiadgstats.ca.gov/downloads/). Download the data set, its Data Key (.xlsx) and its Read Me (.pdf). | `nem-data/dgstats/` | 2026-10-31 |
| NASA POWER (regional monthly, west and east of LA) | [power.larc.nasa.gov](https://power.larc.nasa.gov/) | `nem-data/nasa_power/` | TBD (verify) |
| SCE / SDG&E / PG&E Net Surplus Compensation rates | Scraped by `analysis/00_data_scrape_exploration.ipynb` | `nem-data/rates/` | TBD |
| EIA-861 | TBD | | |
| EIA-930 | TBD | | |
| CEC QFER | TBD | | |
| Solar Footprints | TBD | | |
| NREL NSRDB | TBD | | |
| U.S. Census ACS 5-year | TBD | | |

Each row is completed when that source is loaded. Row counts and year coverage are recorded in `docs/data_dictionary.md` after they are verified in SQL.
