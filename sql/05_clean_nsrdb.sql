-- =====================================================================
-- 05_clean_nsrdb.sql
-- Purpose: Build clean.nsrdb_tmy (typed hourly typical-year data for the
--          5 locations) from raw.nsrdb_tmy.
--
-- Notes:
--   * Times are local STANDARD time (utc=false, no daylight saving), so
--     every location has exactly 8,760 hours with no gaps or repeats.
--   * A TMY stitches months from different real years; source_year says
--     which year each month came from. hour_of_year (1-8760) is the
--     position in the typical year.
--   * Irradiance (ghi, dni, dhi) is in W/m^2; temperature in deg C;
--     wind speed in m/s (NSRDB units; to confirm in data dictionary).
--   * Utility names mapped to codes through clean.utility_map.
--
-- Uses clean.to_num() from 05_clean_dgstats.sql.
-- Run:  psql -d nem -f sql/05_clean_nsrdb.sql
-- =====================================================================

\set ON_ERROR_STOP on
\timing on
\pset pager off

DROP TABLE IF EXISTS clean.nsrdb_tmy;

CREATE TABLE clean.nsrdb_tmy AS
SELECT
    r.location,
    m.utility_code                                  AS utility,
    clean.to_num(r.site_lat)                        AS site_lat,
    clean.to_num(r.site_lon)                        AS site_lon,
    clean.to_num(r.year)::int                       AS source_year,
    clean.to_num(r.month)::int                      AS month,
    clean.to_num(r.day)::int                        AS day,
    clean.to_num(r.hour)::int                       AS hour,           -- 0-23, local standard time
    ROW_NUMBER() OVER (PARTITION BY r.location
                       ORDER BY clean.to_num(r.month), clean.to_num(r.day), clean.to_num(r.hour))
                                                    AS hour_of_year,
    clean.to_num(r.ghi)                             AS ghi_w_m2,
    clean.to_num(r.dni)                             AS dni_w_m2,
    clean.to_num(r.dhi)                             AS dhi_w_m2,
    clean.to_num(r.clearsky_ghi)                    AS clearsky_ghi_w_m2,
    clean.to_num(r.temperature)                     AS temperature_c,
    clean.to_num(r.wind_speed)                      AS wind_speed_m_s,
    clean.to_num(r.cloud_type)::int                 AS cloud_type,
    clean.to_num(r.solar_zenith_angle)              AS solar_zenith_angle,
    r.source_file
FROM raw.nsrdb_tmy r
JOIN clean.utility_map m ON m.rates_utility = r.utility;

ALTER TABLE clean.nsrdb_tmy ADD PRIMARY KEY (location, month, day, hour);

COMMENT ON TABLE clean.nsrdb_tmy IS
  'NSRDB GOES TMY v4 (tmy-2024), hourly typical year, 5 locations, typed. Local standard time.';


-- ---------------------------------------------------------------------
-- Post-build checks
-- ---------------------------------------------------------------------

-- a. Hours per location (expected 8,760 each; hour_of_year 1..8760)
SELECT location, utility, COUNT(*) AS hours,
       MIN(hour_of_year) AS first_hour, MAX(hour_of_year) AS last_hour,
       MIN(source_year) AS earliest_source_year, MAX(source_year) AS latest_source_year
FROM clean.nsrdb_tmy
GROUP BY location, utility
ORDER BY utility, location;

-- b. Range checks: irradiance can't be negative; GHI above ~1,200 W/m^2
--    is implausible at ground level; night hours (zenith > 90) should
--    have GHI = 0
SELECT location,
       COUNT(*) FILTER (WHERE ghi_w_m2 IS NULL)                      AS ghi_missing,
       COUNT(*) FILTER (WHERE ghi_w_m2 < 0)                          AS ghi_negative,
       COUNT(*) FILTER (WHERE ghi_w_m2 > 1200)                       AS ghi_over_1200,
       COUNT(*) FILTER (WHERE solar_zenith_angle > 90 AND ghi_w_m2 > 0) AS ghi_at_night,
       MAX(ghi_w_m2)                                                 AS max_ghi,
       ROUND(SUM(ghi_w_m2) / 1000, 0)                                AS annual_ghi_kwh_m2
FROM clean.nsrdb_tmy
GROUP BY location
ORDER BY location;
