# Data Dictionary

Database: PostgreSQL, database `nem`. Three schemas, built in order by the scripts in `/sql`:

| Schema | Built by | Contents |
|---|---|---|
| `raw` | `02_raw_tables.sql`, `03*_load_raw_*.sql` | Each source exactly as received. All source columns are `text`. |
| `clean` | `05_clean_*.sql` | Typed, standardized tables, with flags for the project's definitions. Each has a primary key that enforces its grain. |
| `analysis` | `07_views.sql` | Views read by the notebooks and the Power BI report (via CSV exports from `08_export_views.sql`). |

Row counts are the verified values recorded in [`validation_log.md`](validation_log.md) (entry in brackets).

---

## Key definitions

| Term | Definition | Where |
|---|---|---|
| **Solar** | `technology_type` contains "Photovoltaic" or "Solar PV" (it is a comma-separated list, so an exact match would miss over half of solar rows) | `clean.dgstats_apps.is_solar` [V-013, V-015] |
| **Active** | `application_status = 'Interconnected'` as of the DGStats extract (data current to 2026-10-31) | `is_active` [V-017] |
| **Net-metered** | `nem_tariff` is present (NEM 1.0, NEM 2.0, NBT, or NEM 1.0 & 2.0) | `is_net_metered` [V-028] |
| **Study population** | Solar AND active AND net-metered: 2,224,322 systems, 19,548.3 MW AC | `in_study_population` [V-029] |
| **Valid size** | `system_size_ac_kw > 0`. Rows with size ≤ 0 stay in system counts but are excluded from MW totals. | `size_valid` [V-016, V-019] |
| **System** | One DGStats row = one application for one technology. A site can have more than one application (PG&E 1.067 and SDG&E 1.075 applications per site in the 2025 population). | [V-011, V-028] |

---

## Clean tables

### `clean.dgstats_apps`
**Source:** California DGStats, Interconnected Applications (5 CSV files; data current as of 2026-10-31). **Grain:** utility + application_id + technology_type (primary key). **Rows:** 2,398,877 [V-006, V-024].

| Column | Type | Description |
|---|---|---|
| `utility` | text | PGE, SCE, SDGE (codes from `clean.utility_map`) |
| `application_id` | text | DGStats application ID |
| `location_id` | text | Site ID. PGE and SDGE only; SCE files do not have it [V-004] |
| `preceding_id`, `superceding_id` | text | Linked earlier / later applications (spelling as in source) |
| `technology_type` | text | As in source, e.g. "Photovoltaic, Battery Energy Storage" |
| `application_status` | text | As in source (25 values) |
| `status_group` | text | Interconnected / Expansion / Decommissioned (5 spellings merged) / Other |
| `is_solar`, `is_active`, `is_net_metered`, `in_study_population` | boolean | See Key definitions |
| `has_storage` | boolean | `technology_type` contains "Battery" |
| `service_zip` | text | 5-digit ZIP; NULL if blank (97,747 rows overall; 1,334 in the study population) [V-012, V-030] |
| `service_city`, `service_county` | text | |
| `customer_sector` | text | Residential, Commercial, Educational, Industrial, Military, Non-Profit, Other Government; "Not Available" → NULL |
| `nem_tariff` | text | NEM 1.0 / NEM 2.0 / NBT / NEM 1.0 & 2.0; blank → NULL |
| `interconnection_program` | text | Utility program code (e.g. PG&E SNEM, SCE NEM-ST) |
| `third_party_owned` | text | Yes / No |
| `mounting_method` | text | |
| `system_size_ac_kw`, `system_size_dc_kw` | numeric | System size, kW |
| `size_valid` | boolean | See Key definitions. 4,777 study-population systems are invalid, all PG&E [V-029] |
| `storage_capacity_kwh` | numeric | |
| `total_system_cost` | numeric | Dollars |
| `cost_per_watt` | numeric | Dollars per watt |
| `app_received_date`, `app_approved_date`, `decommissioned_date` | date | `decommissioned_date` is filled for every non-Interconnected row: it marks when a record stopped being current [V-017] |
| `approved_year` | integer | Year of `app_approved_date` |
| `source_file` | text | Which of the 5 CSV files the row came from |

### `clean.utility_map`
**Grain:** one row per utility. Links the names each source uses.

| Column | Example | Used to join |
|---|---|---|
| `utility_code` | PGE | `clean.*.utility` |
| `dgstats_utility` | PGE | `raw.dgstats_apps.utility` |
| `rates_utility` | PG&E | `raw.nsc_rates.utility`, `raw.nsrdb_tmy.utility` |
| `eia_utility_number` | 14328 | `clean.eia861_net_metering.utility_number` (verified against EIA names [V-026]) |
| `display_name` | Pacific Gas & Electric | Labels |

### `clean.nsc_rates`
**Source:** SCE and SDG&E web tables; PG&E AB920 rate PDFs (2). **Grain:** utility + rate_month (primary key). **Rows:** 424 [V-025].

| Column | Type | Description |
|---|---|---|
| `utility` | text | PGE, SCE, SDGE |
| `rate_month` | date | First day of the month |
| `rate_per_kwh` | numeric | Net Surplus Compensation rate, $/kWh |
| `source` | text | URL or PDF the value came from (PG&E overlap: newer PDF kept) |
| `n_source_rows` | bigint | Rows for this month in raw (2 = listed in both PG&E PDFs) |
| `sources_agree` | boolean | All raw rows for the month had the same rate (true for all 16 overlapping PG&E months) |

Coverage: PG&E 2023-01 to 2026-04; SCE and SDG&E 2011-01 to 2026-12; no missing months.

### `clean.eia861_net_metering`
**Source:** EIA-861 2025, `Net_Metering_2025.xlsx`, sheet "States- Utility Level", reshaped wide → long by `analysis/01_convert_eia861.py`. **Grain:** data_year + state + utility_number + ba_code + technology + measure + sector (primary key). **Rows:** 113,960 [V-020, V-026].

| Column | Type | Description |
|---|---|---|
| `data_year` | integer | 2025 |
| `state`, `utility_number`, `utility_name` | text | |
| `ba_code` | text | Balancing authority; blank → '(none)' |
| `pv_capacity_type` | text | AC or DC: how the utility reports PV capacity (PG&E, SCE, SDG&E: AC) |
| `is_state_adjustment` | boolean | EIA "State Adjustment" row (utility 99999), not a utility |
| `technology` | text | Photovoltaic, Battery, Wind, Other, All Technologies |
| `measure` | text | e.g. Capacity MW, Installations, Energy Sold Back MWh |
| `sector` | text | Residential, Commercial, Industrial, Transportation, Total |
| `value` | numeric | NULL where EIA reported "." |
| `value_was_no_data` | boolean | EIA reported "." (67,229 values) |

### `clean.acs_zcta`
**Source:** U.S. Census ACS 5-year 2020–2024, all U.S. ZCTAs. **Grain:** zcta (primary key). **Rows:** 33,772 (1,802 in CA ZIP range) [V-021, V-030].

| Column | ACS variable | Description |
|---|---|---|
| `zcta` | — | ZIP Code Tabulation Area (Census approximation of a ZIP code) |
| `population` | B01003_001E | Total population |
| `median_hh_income`, `median_hh_income_moe` | B19013_001E / _001M | Median household income and its margin of error (inflation-adjusted dollars) |
| `occupied_units`, `owner_occupied`, `renter_occupied` | B25003_001E/002E/003E | Occupied housing units by tenure |
| `housing_units`, `detached_1unit` | B25024_001E/002E | Housing units; 1-unit detached |
| `pop_race_total`, `white_nh`, `black_nh`, `asian_nh`, `hispanic` | B03002_001E/003E/004E/006E/012E | Population by Hispanic origin and race (NH = not Hispanic or Latino) |
| `owner_share`, `detached_share`, `*_share` | computed | Shares of the matching total; NULL when the total is 0 |
| `in_ca_zip_range` | computed | ZCTA between 90000 and 96199 |
| `acs_year` | — | 2024 (= 2020–2024 estimates) |

Census "no estimate" codes (large negative numbers) are set to NULL: 212 CA-range ZCTAs have no median income estimate.

### `clean.nsrdb_tmy`
**Source:** NREL/NLR NSRDB GOES TMY v4.0.0, `tmy-2024`, hourly. **Grain:** location + month + day + hour (primary key). **Rows:** 43,800 = 5 locations × 8,760 [V-010, V-031].

| Column | Type | Description |
|---|---|---|
| `location` | text | fresno, san_jose (PGE); long_beach, san_bernardino (SCE); san_diego (SDGE) |
| `utility` | text | Utility serving the location |
| `site_lat`, `site_lon` | numeric | NSRDB grid cell used (within ~0.02° of the requested point) |
| `source_year` | integer | Real year the TMY took this month from (1999–2024) |
| `month`, `day`, `hour` | integer | Local **standard** time (no daylight saving) |
| `hour_of_year` | bigint | 1–8,760 |
| `ghi_w_m2`, `dni_w_m2`, `dhi_w_m2`, `clearsky_ghi_w_m2` | numeric | Irradiance, W/m² |
| `temperature_c` | numeric | Air temperature, °C |
| `wind_speed_m_s` | numeric | m/s |
| `cloud_type` | integer | NSRDB cloud type code |
| `solar_zenith_angle` | numeric | Degrees; > 90 = sun below horizon |

### `clean.nasa_power_monthly` and `clean.location_nasa_cell`
**Source:** NASA POWER, ALLSKY_SFC_SW_DWN, regional monthly 2011–2022, 1° grid (west and east of LA). **Grain:** lat + lon + year + month. **Rows:** 11,952 [V-022, V-032].

| Column | Type | Description |
|---|---|---|
| `region` | text | west_la / east_la (which download) |
| `lat`, `lon` | numeric | Grid cell centre |
| `year`, `month` | integer | |
| `ghi_kwh_m2_day` | numeric | Mean daily all-sky surface irradiance, kWh/m²/day |

`clean.location_nasa_cell` links each NSRDB location to the 1° cell containing it (`cell_lat`, `cell_lon`).

### `clean.caiso_hourly`
**Source:** EIA-930 hourly BALANCE files, 2019 and 2025, CAISO (`CISO`) only, EIA "Adjusted" series. **Grain:** hour_ending_utc (primary key). **Rows:** 17,520 = 2 × 8,760 [V-023, V-033].

| Column | Type | Description |
|---|---|---|
| `hour_ending_utc` | timestamptz | End of the hour, UTC |
| `hour_ending_pt` | timestamp | End of the hour, Pacific clock time (with daylight saving) |
| `year`, `month`, `hour_pt` | integer | Pacific year, month and hour (0–23) the hour covers |
| `demand_mw`, `demand_forecast_mw`, `net_generation_mw`, `total_interchange_mw` | numeric | MW |
| `solar_mw` | numeric | Solar net generation; 2025 = with + without integrated battery storage. Slightly negative at night (plant self-consumption) |
| `wind_mw`, `natural_gas_mw` | numeric | MW |
| `battery_mw` | numeric | Battery storage net generation (2025 only; negative = charging) |
| `demand_net_of_solar_mw` | numeric | `demand_mw − solar_mw` (the "duck curve") |

---

## Analysis views (`07_views.sql`; exported to CSV by `08_export_views.sql`)

| View | Grain | Research question | Notes |
|---|---|---|---|
| `v_study_population_summary` | utility | RQ1 / dashboard | Systems, residential, with storage, invalid size, MW, approval date range |
| `v_adoption_by_year` | utility + approved_year | RQ1 | New and **cumulative** systems and MW (running totals with `SUM() OVER`). **Survivorship caveat:** built from systems active in Oct 2026, so earlier years exclude systems later removed or replaced. 2026 is partial (`is_partial_year`). |
| `v_adoption_detail` | utility + year + sector + tariff + storage | RQ1 | For slicing in Power BI |
| `v_reconciliation_2025` | utility | Validation | DGStats (net-metered, approved by 2025) vs EIA-861: systems, sites, MW, % differences [V-027, V-028] |
| `v_nsc_rates` | utility + month | RQ2 / RQ3 | NSC rate, $/kWh |
| `v_zip_equity` | zcta | RQ4 | Residential study-population systems per ZCTA with ACS data. **Base = ZCTAs with at least one DGStats application** (IOU-served), so municipal-utility areas are not counted as zero adoption. `systems_per_1000_owner_units`, `systems_per_1000_households`. `income_quintile` (1 = lowest) is calculated only where `in_equity_sample` (income present and ≥ 100 occupied units). |
| `v_caiso_hourly` | hour | RQ5 | Adds `season` (Winter Dec–Feb, Spring Mar–May, Summer Jun–Sep, Fall Oct–Nov) |
| `v_duck_curve` | year + season + hour_pt | RQ5 | Average demand, solar, net demand and battery by hour |
| `v_solar_profile` | location + month + hour | RQ2 / RQ3 | Typical-year average GHI and temperature (standard time) |
| `v_solar_resource_annual` | location + year | RQ2 / RQ3 | NASA POWER mean daily irradiance, 2011–2022 |

## Raw tables

Each `raw` table mirrors its source file's columns (renamed to snake_case), all `text`, plus lineage columns (`source_file` or `source`, `loaded_at`). See the header comments in `02_raw_tables.sql` for the column-name mappings and source quirks (e.g. EIA-930's 2025 header typo "Solar witho Integrated Battery Storage").
