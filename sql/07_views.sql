-- =====================================================================
-- 07_views.sql
-- Purpose: Analysis views: the only things the notebooks and the Power
--          BI report read. Each view answers part of a research question
--          (RQ) from docs/requirements.md. Views hold no data of their
--          own; they always reflect the current clean tables.
--
-- Study population everywhere: clean.dgstats_apps.in_study_population
--   (solar AND active AND net-metered; V-029).
--
-- Run:  psql -d nem -f sql/07_views.sql
-- Safe to re-run: CREATE OR REPLACE / DROP ... IF EXISTS.
-- =====================================================================

\set ON_ERROR_STOP on
\pset pager off


-- ---------------------------------------------------------------------
-- RQ1. Adoption over time, by utility
-- New systems and MW by approval year, plus running totals.
-- CAVEAT (survivorship): built from systems ACTIVE in Oct 2026, so earlier
-- years exclude systems that were later decommissioned or replaced. The
-- running total is "currently active systems approved by year X", not the
-- number that existed at the end of year X.
-- 2026 is a partial year (data through 2026-10-30): flagged.
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS analysis.v_adoption_by_year;
CREATE VIEW analysis.v_adoption_by_year AS
WITH yearly AS (
    SELECT utility,
           approved_year,
           COUNT(*)                                                         AS new_systems,
           ROUND(SUM(system_size_ac_kw) FILTER (WHERE size_valid) / 1000, 2) AS new_mw_ac
    FROM clean.dgstats_apps
    WHERE in_study_population
    GROUP BY utility, approved_year
)
SELECT utility,
       approved_year,
       (approved_year = 2026)                                     AS is_partial_year,
       new_systems,
       new_mw_ac,
       -- Window function: running total within each utility, in year order
       SUM(new_systems) OVER (PARTITION BY utility ORDER BY approved_year) AS cumulative_systems,
       SUM(new_mw_ac)   OVER (PARTITION BY utility ORDER BY approved_year) AS cumulative_mw_ac
FROM yearly;

COMMENT ON VIEW analysis.v_adoption_by_year IS
  'RQ1: new and cumulative active net-metered solar systems and MW by approval year and utility. Survivorship caveat; 2026 partial.';


-- RQ1 detail: same, split by customer sector and NEM tariff (long format
-- for slicing in Power BI)
DROP VIEW IF EXISTS analysis.v_adoption_detail;
CREATE VIEW analysis.v_adoption_detail AS
SELECT utility,
       approved_year,
       (approved_year = 2026)                                             AS is_partial_year,
       COALESCE(customer_sector, 'Not Available')                         AS customer_sector,
       nem_tariff,
       has_storage,
       COUNT(*)                                                           AS new_systems,
       ROUND(SUM(system_size_ac_kw) FILTER (WHERE size_valid) / 1000, 3)  AS new_mw_ac,
       ROUND(AVG(system_size_ac_kw) FILTER (WHERE size_valid), 2)         AS avg_size_kw_ac
FROM clean.dgstats_apps
WHERE in_study_population
GROUP BY utility, approved_year, COALESCE(customer_sector, 'Not Available'), nem_tariff, has_storage;

COMMENT ON VIEW analysis.v_adoption_detail IS
  'RQ1: adoption by year, utility, sector, NEM tariff and storage pairing.';


-- ---------------------------------------------------------------------
-- RQ1 / dashboard: headline numbers per utility
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS analysis.v_study_population_summary;
CREATE VIEW analysis.v_study_population_summary AS
SELECT m.utility_code                                                     AS utility,
       m.display_name,
       COUNT(*)                                                           AS systems,
       COUNT(*) FILTER (WHERE d.customer_sector = 'Residential')          AS residential_systems,
       COUNT(*) FILTER (WHERE d.has_storage)                              AS systems_with_storage,
       COUNT(*) FILTER (WHERE NOT d.size_valid)                           AS systems_invalid_size,
       ROUND(SUM(d.system_size_ac_kw) FILTER (WHERE d.size_valid) / 1000, 1) AS mw_ac,
       MIN(d.app_approved_date)                                           AS earliest_approval,
       MAX(d.app_approved_date)                                           AS latest_approval
FROM clean.dgstats_apps d
JOIN clean.utility_map m ON m.utility_code = d.utility
WHERE d.in_study_population
GROUP BY m.utility_code, m.display_name;

COMMENT ON VIEW analysis.v_study_population_summary IS
  'Headline counts per utility for the study population (as of 2026-10-30).';


-- ---------------------------------------------------------------------
-- Validation: DGStats vs EIA-861 reconciliation (V-027, J. Tostado),
-- end of 2025, net-metered population
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS analysis.v_reconciliation_2025;
CREATE VIEW analysis.v_reconciliation_2025 AS
WITH dg AS (
    SELECT utility,
           COUNT(*)                                                          AS dg_systems,
           COUNT(DISTINCT location_id)                                       AS dg_sites,
           ROUND(SUM(system_size_ac_kw) FILTER (WHERE size_valid) / 1000, 1) AS dg_mw
    FROM clean.dgstats_apps
    WHERE in_study_population AND approved_year <= 2025
    GROUP BY utility
),
eia AS (
    SELECT m.utility_code AS utility,
           MAX(e.value) FILTER (WHERE e.measure = 'Installations') AS eia_systems,
           MAX(e.value) FILTER (WHERE e.measure = 'Capacity MW')   AS eia_mw
    FROM clean.eia861_net_metering e
    JOIN clean.utility_map m ON e.utility_number = m.eia_utility_number
    WHERE e.state = 'CA' AND e.technology = 'Photovoltaic'
      AND e.sector = 'Total' AND NOT e.is_state_adjustment
    GROUP BY m.utility_code
)
SELECT dg.utility,
       dg.dg_systems,
       NULLIF(dg.dg_sites, 0)                                               AS dg_sites,   -- SCE has no location_id
       eia.eia_systems,
       ROUND(100.0 * (dg.dg_systems - eia.eia_systems) / eia.eia_systems, 1) AS systems_pct_diff,
       ROUND(100.0 * (NULLIF(dg.dg_sites, 0) - eia.eia_systems) / eia.eia_systems, 1) AS sites_pct_diff,
       dg.dg_mw,
       eia.eia_mw,
       ROUND(100.0 * (dg.dg_mw - eia.eia_mw) / eia.eia_mw, 1)               AS mw_pct_diff
FROM dg
JOIN eia ON dg.utility = eia.utility;

COMMENT ON VIEW analysis.v_reconciliation_2025 IS
  'DGStats (net-metered, approved by 2025) vs EIA-861 2025, by utility: systems, sites, MW, % differences.';


-- ---------------------------------------------------------------------
-- RQ2 / RQ3. Net Surplus Compensation rates by month
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS analysis.v_nsc_rates;
CREATE VIEW analysis.v_nsc_rates AS
SELECT r.utility,
       m.display_name,
       r.rate_month,
       EXTRACT(YEAR FROM r.rate_month)::int AS year,
       r.rate_per_kwh
FROM clean.nsc_rates r
JOIN clean.utility_map m ON m.utility_code = r.utility;

COMMENT ON VIEW analysis.v_nsc_rates IS
  'RQ2/RQ3: monthly Net Surplus Compensation rate ($/kWh) by utility.';


-- ---------------------------------------------------------------------
-- RQ4. Equity: residential adoption by ZIP (ZCTA) with Census data
-- Base = ZCTAs served by the three IOUs, approximated as ZCTAs with at
-- least one DGStats application of any kind. (Using every CA ZCTA would
-- count areas served by municipal utilities, e.g. LADWP, SMUD, as zero
-- adoption, which would be wrong.)
-- Adoption rate = residential study-population systems per 1,000
-- owner-occupied housing units. Income quintile is computed across the
-- ZCTAs in this view with a valid median income and >= 100 occupied units
-- (very small ZCTAs give unstable rates).
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS analysis.v_zip_equity;
CREATE VIEW analysis.v_zip_equity AS
WITH iou_zips AS (
    SELECT service_zip,
           MODE() WITHIN GROUP (ORDER BY utility) AS main_utility   -- most common utility in the ZIP
    FROM clean.dgstats_apps
    WHERE service_zip IS NOT NULL
    GROUP BY service_zip
),
res AS (
    SELECT service_zip,
           COUNT(*)                                                          AS residential_systems,
           ROUND(SUM(system_size_ac_kw) FILTER (WHERE size_valid) / 1000, 3) AS residential_mw_ac,
           COUNT(*) FILTER (WHERE nem_tariff = 'NBT')                        AS residential_nbt_systems,
           COUNT(*) FILTER (WHERE third_party_owned = 'Yes')                 AS residential_tpo_systems
    FROM clean.dgstats_apps
    WHERE in_study_population AND customer_sector = 'Residential' AND service_zip IS NOT NULL
    GROUP BY service_zip
),
joined AS (
    SELECT a.zcta,
           z.main_utility,
           COALESCE(r.residential_systems, 0)        AS residential_systems,
           COALESCE(r.residential_mw_ac, 0)          AS residential_mw_ac,
           COALESCE(r.residential_nbt_systems, 0)    AS residential_nbt_systems,
           COALESCE(r.residential_tpo_systems, 0)    AS residential_tpo_systems,
           a.population, a.occupied_units, a.owner_occupied, a.renter_occupied,
           a.median_hh_income, a.median_hh_income_moe,
           a.owner_share, a.detached_share,
           a.white_nh_share, a.black_nh_share, a.asian_nh_share, a.hispanic_share
    FROM iou_zips z
    JOIN clean.acs_zcta a ON a.zcta = z.service_zip
    LEFT JOIN res r       ON r.service_zip = z.service_zip
)
SELECT j.*,
       ROUND(1000.0 * residential_systems / NULLIF(owner_occupied, 0), 1)  AS systems_per_1000_owner_units,
       ROUND(1000.0 * residential_systems / NULLIF(occupied_units, 0), 1)  AS systems_per_1000_households,
       (median_hh_income IS NOT NULL AND occupied_units >= 100)            AS in_equity_sample,
       CASE WHEN median_hh_income IS NOT NULL AND occupied_units >= 100
            THEN NTILE(5) OVER (PARTITION BY (median_hh_income IS NOT NULL AND occupied_units >= 100)
                                ORDER BY median_hh_income)
       END                                                                  AS income_quintile   -- 1 = lowest
FROM joined j;

COMMENT ON VIEW analysis.v_zip_equity IS
  'RQ4: residential net-metered solar per ZCTA (IOU-served) with ACS 2020-2024 income, tenure, housing, race/ethnicity; income quintile.';


-- ---------------------------------------------------------------------
-- RQ5. CAISO hourly demand and solar (the duck curve)
-- ---------------------------------------------------------------------
-- v_duck_curve is built on v_caiso_hourly, so drop the dependent view first
-- (dependents before the views they read from; both are recreated below)
DROP VIEW IF EXISTS analysis.v_duck_curve;
DROP VIEW IF EXISTS analysis.v_caiso_hourly;
CREATE VIEW analysis.v_caiso_hourly AS
SELECT hour_ending_pt, year, month, hour_pt,
       CASE WHEN month IN (6, 7, 8, 9)  THEN 'Summer (Jun-Sep)'
            WHEN month IN (3, 4, 5)     THEN 'Spring (Mar-May)'
            WHEN month IN (10, 11)      THEN 'Fall (Oct-Nov)'
            ELSE 'Winter (Dec-Feb)' END                     AS season,
       demand_mw, solar_mw, wind_mw, natural_gas_mw, battery_mw,
       demand_net_of_solar_mw
FROM clean.caiso_hourly;

COMMENT ON VIEW analysis.v_caiso_hourly IS
  'RQ5: CAISO hourly demand, solar, wind, gas, battery and demand net of solar, 2019 and 2025, Pacific clock time.';

-- Average day by year, season and hour: the duck-curve chart
DROP VIEW IF EXISTS analysis.v_duck_curve;
CREATE VIEW analysis.v_duck_curve AS
SELECT year, season, hour_pt,
       ROUND(AVG(demand_mw))              AS avg_demand_mw,
       ROUND(AVG(solar_mw))               AS avg_solar_mw,
       ROUND(AVG(demand_net_of_solar_mw)) AS avg_demand_net_of_solar_mw,
       ROUND(AVG(battery_mw))             AS avg_battery_mw,
       COUNT(*)                           AS hours_averaged
FROM analysis.v_caiso_hourly
GROUP BY year, season, hour_pt;

COMMENT ON VIEW analysis.v_duck_curve IS
  'RQ5: average hourly CAISO demand, solar and net demand by year and season.';


-- ---------------------------------------------------------------------
-- RQ2 / RQ3. Solar resource: typical-year hourly shape (NSRDB) and
-- year-to-year variation (NASA POWER) at the 5 locations
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS analysis.v_solar_profile;
CREATE VIEW analysis.v_solar_profile AS
SELECT location, utility, month, hour AS hour_standard_time,
       ROUND(AVG(ghi_w_m2), 1)       AS avg_ghi_w_m2,
       ROUND(AVG(temperature_c), 1)  AS avg_temperature_c
FROM clean.nsrdb_tmy
GROUP BY location, utility, month, hour;

COMMENT ON VIEW analysis.v_solar_profile IS
  'RQ2/RQ3: typical-year average GHI and temperature by location, month and hour (local standard time).';

DROP VIEW IF EXISTS analysis.v_solar_resource_annual;
CREATE VIEW analysis.v_solar_resource_annual AS
SELECT l.location, l.utility, p.year,
       ROUND(AVG(p.ghi_kwh_m2_day), 3) AS mean_daily_ghi_kwh_m2
FROM clean.location_nasa_cell l
JOIN clean.nasa_power_monthly p
  ON p.lat = l.cell_lat AND p.lon = l.cell_lon
GROUP BY l.location, l.utility, p.year;

COMMENT ON VIEW analysis.v_solar_resource_annual IS
  'RQ2/RQ3: NASA POWER mean daily irradiance by location and year (2011-2022), simple mean of 12 monthly means.';


-- ---------------------------------------------------------------------
-- RQ1. Applications by RECEIVED month and NEM tariff
-- The NBT applies to interconnection applications SUBMITTED on or after
-- 2023-04-15 (D.22-12-056), so the tariff transition is shown by
-- app_received_date, not approval date. 74 rows have no received date
-- (V-012) and are left out of this view.
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS analysis.v_applications_monthly;
CREATE VIEW analysis.v_applications_monthly AS
SELECT utility,
       DATE_TRUNC('month', app_received_date)::date                       AS received_month,
       nem_tariff,
       COUNT(*)                                                           AS systems,
       ROUND(SUM(system_size_ac_kw) FILTER (WHERE size_valid) / 1000, 3)  AS mw_ac
FROM clean.dgstats_apps
WHERE in_study_population AND app_received_date IS NOT NULL
GROUP BY utility, DATE_TRUNC('month', app_received_date), nem_tariff;

COMMENT ON VIEW analysis.v_applications_monthly IS
  'RQ1: active net-metered solar systems by application received month, utility and NEM tariff.';


-- ---------------------------------------------------------------------
-- RQ2 / RQ3. Savings-model inputs
-- Average 2025 bundled residential price and usage per utility (EIA-861
-- Sales, V-034) and the NBT25 export rates for model year 2027 (V-035/36).
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS analysis.v_retail_price_2025;
CREATE VIEW analysis.v_retail_price_2025 AS
SELECT utility, customers, avg_price_usd_per_kwh, avg_monthly_kwh_per_customer,
       avg_monthly_kwh_per_customer * 12 AS avg_annual_kwh_per_customer
FROM clean.retail_price_2025;

COMMENT ON VIEW analysis.v_retail_price_2025 IS
  'RQ3: 2025 bundled residential average price ($/kWh) and usage per customer, by utility (EIA-861).';

DROP VIEW IF EXISTS analysis.v_nbt_export_rates_2027;
CREATE VIEW analysis.v_nbt_export_rates_2027 AS
SELECT utility, month, day_type, hour,
       generation_usd_per_kwh, delivery_usd_per_kwh, total_usd_per_kwh
FROM clean.nbt_export_rates
WHERE rate_name = 'NBT25' AND calendar_year = 2027;

COMMENT ON VIEW analysis.v_nbt_export_rates_2027 IS
  'RQ2/RQ3: NBT25 export rates for calendar year 2027 by utility, month, day type and hour ($/kWh).';


-- ---------------------------------------------------------------------
-- RQ2 / RQ3. Savings model (F-003), model year 2027
-- Same model as sql/10_savings_model.sql (annual-totals step written by
-- J. Tostado), saved as a view for export. A savings CTE computes each
-- tariff's savings once, so payback divides by it instead of repeating
-- the formula. Assumptions and sources: header of 10_savings_model.sql.
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS analysis.v_savings_model;
CREATE VIEW analysis.v_savings_model AS
WITH params AS (
    SELECT 0.0265::numeric AS nem2_nbc_usd_per_kwh,   -- NEM 2.0 non-bypassable charges (SCE bill guide)
           3.60::numeric   AS cost_usd_per_w          -- LBNL 2025 median, host-owned residential
),
size AS (                                             -- F-002 median system
    SELECT utility,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY system_size_dc_kw)::numeric AS kw_dc
    FROM clean.dgstats_apps
    WHERE in_study_population AND size_valid
      AND customer_sector = 'Residential'
      AND approved_year BETWEEN 2023 AND 2025
    GROUP BY utility
),
prod AS (                                             -- hourly kWh for that system
    SELECT p.utility, p.hour_index, p.month, p.day_type, p.hour,
           AVG(p.ac_kwh_per_kw) * s.kw_dc AS kwh
    FROM clean.pvwatts_hourly p
    JOIN size s ON s.utility = p.utility
    GROUP BY p.utility, p.hour_index, p.month, p.day_type, p.hour, s.kw_dc
),
cases AS (
    SELECT * FROM (VALUES (0.3), (0.5), (0.7)) AS c(self_share)
),
annual AS (
    SELECT pr.utility, c.self_share,
           SUM(pr.kwh)                                                   AS production_kwh,
           SUM(pr.kwh * c.self_share)                                    AS self_kwh,
           SUM(pr.kwh - (pr.kwh * c.self_share))                         AS export_kwh,
           SUM((pr.kwh - (pr.kwh * c.self_share)) * e.total_usd_per_kwh) AS nbt_export_credit_usd
    FROM prod pr
    CROSS JOIN cases c
    JOIN clean.nbt_export_rates e
      ON e.utility = pr.utility AND e.month = pr.month AND e.day_type = pr.day_type
     AND e.hour = pr.hour AND e.rate_name = 'NBT25' AND e.calendar_year = 2027
    GROUP BY pr.utility, c.self_share
),
savings AS (                                          -- each formula written once
    SELECT a.*, s.kw_dc, r.avg_price_usd_per_kwh,
           a.production_kwh * r.avg_price_usd_per_kwh                     AS bill_no_solar_usd,
           a.self_kwh * r.avg_price_usd_per_kwh
             + a.export_kwh * (r.avg_price_usd_per_kwh - p.nem2_nbc_usd_per_kwh) AS savings_nem2_usd,
           a.self_kwh * r.avg_price_usd_per_kwh + a.nbt_export_credit_usd AS savings_nbt_usd,
           s.kw_dc * 1000 * p.cost_usd_per_w                              AS system_cost_usd
    FROM annual a
    JOIN size s                    USING (utility)
    JOIN clean.retail_price_2025 r USING (utility)
    CROSS JOIN params p
)
SELECT utility,
       self_share,
       ROUND(kw_dc, 2)                                            AS kw_dc,
       ROUND(production_kwh)                                      AS annual_kwh,
       ROUND(avg_price_usd_per_kwh, 4)                            AS retail_usd_per_kwh,
       ROUND(bill_no_solar_usd)                                   AS bill_no_solar_usd,
       ROUND(savings_nem2_usd)                                    AS savings_nem2_usd,
       ROUND(savings_nbt_usd)                                     AS savings_nbt_usd,
       ROUND(100 * (savings_nbt_usd - savings_nem2_usd) / savings_nem2_usd, 1) AS savings_change_pct,
       ROUND(nbt_export_credit_usd / export_kwh, 4)               AS nbt_avg_export_usd_per_kwh,
       ROUND(system_cost_usd)                                     AS system_cost_usd,
       ROUND(system_cost_usd / savings_nem2_usd, 1)               AS payback_nem2_years,
       ROUND(system_cost_usd / savings_nbt_usd, 1)                AS payback_nbt_years
FROM savings;

COMMENT ON VIEW analysis.v_savings_model IS
  'F-003: illustrative typical-household annual savings and simple payback, NEM 2.0 vs NBT, model year 2027, by utility and self-consumption share.';


-- ---------------------------------------------------------------------
-- Check: list the views and their row counts
-- ---------------------------------------------------------------------
SELECT 'v_adoption_by_year'         AS view_name, COUNT(*) AS row_count FROM analysis.v_adoption_by_year
UNION ALL SELECT 'v_adoption_detail',          COUNT(*) FROM analysis.v_adoption_detail
UNION ALL SELECT 'v_applications_monthly',     COUNT(*) FROM analysis.v_applications_monthly
UNION ALL SELECT 'v_study_population_summary', COUNT(*) FROM analysis.v_study_population_summary
UNION ALL SELECT 'v_reconciliation_2025',      COUNT(*) FROM analysis.v_reconciliation_2025
UNION ALL SELECT 'v_nsc_rates',                COUNT(*) FROM analysis.v_nsc_rates
UNION ALL SELECT 'v_zip_equity',               COUNT(*) FROM analysis.v_zip_equity
UNION ALL SELECT 'v_caiso_hourly',             COUNT(*) FROM analysis.v_caiso_hourly
UNION ALL SELECT 'v_duck_curve',               COUNT(*) FROM analysis.v_duck_curve
UNION ALL SELECT 'v_solar_profile',            COUNT(*) FROM analysis.v_solar_profile
UNION ALL SELECT 'v_solar_resource_annual',    COUNT(*) FROM analysis.v_solar_resource_annual
UNION ALL SELECT 'v_retail_price_2025',        COUNT(*) FROM analysis.v_retail_price_2025
UNION ALL SELECT 'v_nbt_export_rates_2027',    COUNT(*) FROM analysis.v_nbt_export_rates_2027
UNION ALL SELECT 'v_savings_model',            COUNT(*) FROM analysis.v_savings_model;
