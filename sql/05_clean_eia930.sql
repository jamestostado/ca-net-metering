-- =====================================================================
-- 05_clean_eia930.sql
-- Purpose: Build clean.caiso_hourly from raw.eia930_balance: hourly
--          demand and generation for CAISO (EIA code CISO), 2019 and 2025.
--
-- Decisions:
--   * California ISO only (balancing_authority = 'CISO'); other BAs stay
--     in raw.
--   * Uses EIA's "Adjusted" columns (EIA's own cleaned series). The raw
--     and imputed columns stay in raw for comparison.
--   * Solar: 2019 has one column; 2025 splits solar into "without" and
--     "with integrated battery storage" (V-023). solar_mw adds the 2025
--     parts so both years are comparable.
--   * Time: built from "UTC Time at End of Hour" (unambiguous), then
--     converted to Pacific time. Local clock time has a repeated hour and
--     a skipped hour at daylight-saving changes; UTC does not.
--     hour_ending_pt is the Pacific clock time at the END of the hour;
--     hour_pt (0-23) is the hour it covers.
--
-- Uses clean.to_num() (also strips thousands commas).
-- Run:  psql -d nem -f sql/05_clean_eia930.sql
-- =====================================================================

\set ON_ERROR_STOP on
\timing on
\pset pager off

-- TO_TIMESTAMP reads text in the SESSION's time zone. The EIA column is
-- UTC, so the session is set to UTC for this script; otherwise a Mac set
-- to Pacific time would read every hour 7-8 hours wrong.
SET TIME ZONE 'UTC';

DROP TABLE IF EXISTS clean.caiso_hourly;

CREATE TABLE clean.caiso_hourly AS
WITH base AS (
    SELECT
        TO_TIMESTAMP(utc_time_at_end_of_hour, 'MM/DD/YYYY HH12:MI:SS AM') AS hour_ending_utc,  -- timestamptz
        clean.to_num(demand_mw_adjusted)                        AS demand_mw,
        clean.to_num(demand_forecast_mw)                        AS demand_forecast_mw,
        clean.to_num(net_generation_mw_adjusted)                AS net_generation_mw,
        clean.to_num(total_interchange_mw_adjusted)             AS total_interchange_mw,
        COALESCE(clean.to_num(ng_solar_adjusted),
                 clean.to_num(ng_solar_without_battery_adjusted)
                   + COALESCE(clean.to_num(ng_solar_with_battery_adjusted), 0))
                                                                AS solar_mw,
        COALESCE(clean.to_num(ng_wind_adjusted),
                 clean.to_num(ng_wind_without_battery_adjusted)
                   + COALESCE(clean.to_num(ng_wind_with_battery_adjusted), 0))
                                                                AS wind_mw,
        clean.to_num(ng_natural_gas_adjusted)                   AS natural_gas_mw,
        clean.to_num(ng_battery_storage_adjusted)               AS battery_mw,       -- 2025 only
        source_file
    FROM raw.eia930_balance
    WHERE balancing_authority = 'CISO'
)
SELECT
    hour_ending_utc,
    hour_ending_utc AT TIME ZONE 'America/Los_Angeles'           AS hour_ending_pt,   -- Pacific clock time
    -- year, month, hour that the hour COVERS (its start), in Pacific time
    EXTRACT(YEAR  FROM (hour_ending_utc - interval '1 hour') AT TIME ZONE 'America/Los_Angeles')::int AS year,
    EXTRACT(MONTH FROM (hour_ending_utc - interval '1 hour') AT TIME ZONE 'America/Los_Angeles')::int AS month,
    EXTRACT(HOUR  FROM (hour_ending_utc - interval '1 hour') AT TIME ZONE 'America/Los_Angeles')::int AS hour_pt,
    demand_mw, demand_forecast_mw, net_generation_mw, total_interchange_mw,
    solar_mw, wind_mw, natural_gas_mw, battery_mw,
    demand_mw - solar_mw                                         AS demand_net_of_solar_mw,  -- the "duck curve" series
    source_file
FROM base;

ALTER TABLE clean.caiso_hourly ADD PRIMARY KEY (hour_ending_utc);

COMMENT ON TABLE clean.caiso_hourly IS
  'CAISO (CISO) hourly demand and generation, 2019 and 2025, EIA-930 adjusted series; solar combined across 2025 battery split.';


-- ---------------------------------------------------------------------
-- Post-build checks
-- ---------------------------------------------------------------------

-- a. Hours per year (expected 8,760 for 2019 and 2025; PRIMARY KEY on
--    UTC hour would have failed above if any hour were repeated).
--    year here is the Pacific year of the hour's start, so the first
--    hours of 1 Jan (UTC) may fall in the previous Pacific year.
SELECT year, COUNT(*) AS hours,
       MIN(hour_ending_pt) AS first_hour_pt, MAX(hour_ending_pt) AS last_hour_pt
FROM clean.caiso_hourly
GROUP BY year
ORDER BY year;

-- b. Missing and implausible values by year
SELECT year,
       COUNT(*) FILTER (WHERE demand_mw IS NULL)  AS demand_missing,
       COUNT(*) FILTER (WHERE solar_mw  IS NULL)  AS solar_missing,
       COUNT(*) FILTER (WHERE demand_mw <= 0)     AS demand_not_positive,
       COUNT(*) FILTER (WHERE solar_mw  < 0)      AS solar_negative,
       MIN(solar_mw)                              AS min_solar_mw,
       MAX(solar_mw)                              AS max_solar_mw,
       MAX(demand_mw)                             AS peak_demand_mw
FROM clean.caiso_hourly
GROUP BY year
ORDER BY year;
