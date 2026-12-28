-- =====================================================================
-- 04_dq_eia930.sql
-- Data-quality checks on EIA-930 CAISO (CISO) hourly data.
--
-- V-039  EIA-930 timing vs. solar geometry (J. Tostado, 2026-12-28)
--   Question: do 2019 and 2025 hours line up with the sun?
--   Reference: solar output is roughly symmetric around solar noon,
--   about 12:40-12:55 PDT for CAISO's mostly southern-California fleet,
--   so the output-weighted centroid should be ~12.7-12.9 (hour beginning
--   + 0.5, PDT). Apr-Sep only, so every month is in daylight time.
--   Result and decision: see docs/validation_log.md, V-039.
--
-- Run:  psql -d nem -P pager=off -f sql/04_dq_eia930.sql
-- =====================================================================

\set ON_ERROR_STOP on


-- ---------------------------------------------------------------------
-- V-039a  Hour of peak average solar, by season and year
--   Pattern: ROW_NUMBER() OVER (PARTITION BY ...) to keep the top row
--   in each group.
-- ---------------------------------------------------------------------
WITH ranked AS (
    SELECT season, year, hour_pt, avg_solar_mw,
           ROW_NUMBER() OVER (PARTITION BY season, year ORDER BY avg_solar_mw DESC) AS rn
    FROM analysis.v_duck_curve
)
SELECT season, year, hour_pt AS peak_solar_hour, avg_solar_mw
FROM ranked
WHERE rn = 1
ORDER BY season, year;


-- ---------------------------------------------------------------------
-- V-039b  Raw timestamps: are local and UTC 7 h apart in April (PDT)?
--   Rules out the Pacific-time conversion in 05_clean_eia930.sql.
-- ---------------------------------------------------------------------
SELECT source_file, data_date, hour_number,
       local_time_at_end_of_hour, utc_time_at_end_of_hour
FROM raw.eia930_balance
WHERE balancing_authority = 'CISO'
  AND data_date IN ('04/15/2019', '04/15/2025')
  AND hour_number IN ('12', '13')
ORDER BY data_date, hour_number;


-- ---------------------------------------------------------------------
-- V-039c  Solar output centroid by year (Apr-Sep)
--   Pattern: weighted average = SUM(value * weight) / SUM(weight).
--   hour_pt is hour beginning, so + 0.5 gives the middle of the hour.
-- ---------------------------------------------------------------------
SELECT year,
       ROUND(SUM((hour_pt + 0.5) * solar_mw) / SUM(solar_mw), 2) AS solar_centroid_pdt
FROM analysis.v_caiso_hourly
WHERE month BETWEEN 4 AND 9
  AND solar_mw > 0
GROUP BY year
ORDER BY year;


-- ---------------------------------------------------------------------
-- V-039d  Solar output centroid by year and month
--   Steady values within a year = a uniform offset, not a mid-year change.
-- ---------------------------------------------------------------------
SELECT year, month,
       ROUND(SUM((hour_pt + 0.5) * solar_mw) / SUM(solar_mw), 2) AS solar_centroid_pdt
FROM analysis.v_caiso_hourly
WHERE month BETWEEN 4 AND 9
  AND solar_mw > 0
GROUP BY year, month
ORDER BY year, month;


-- ---------------------------------------------------------------------
-- V-039e  2025: solar-only vs. solar-with-battery series
--   Tests whether hybrid battery output (included in solar_mw, V-023)
--   explains the late 2025 centroid. Reads the raw columns directly.
--   Pattern: SUM(...) FILTER (WHERE ...), like COUNT(*) FILTER.
-- ---------------------------------------------------------------------
SET TIME ZONE 'UTC';   -- raw timestamps are UTC text (same as 05_clean_eia930.sql)

WITH h AS (
    SELECT EXTRACT(HOUR FROM (TO_TIMESTAMP(utc_time_at_end_of_hour, 'MM/DD/YYYY HH12:MI:SS AM') - interval '1 hour')
                   AT TIME ZONE 'America/Los_Angeles')::int + 0.5           AS hour_mid_pt,
           EXTRACT(MONTH FROM (TO_TIMESTAMP(utc_time_at_end_of_hour, 'MM/DD/YYYY HH12:MI:SS AM') - interval '1 hour')
                   AT TIME ZONE 'America/Los_Angeles')::int                 AS month,
           clean.to_num(ng_solar_without_battery_adjusted)                  AS solar_only_mw,
           clean.to_num(ng_solar_with_battery_adjusted)                     AS solar_hybrid_mw
    FROM raw.eia930_balance
    WHERE balancing_authority = 'CISO'
      AND source_file LIKE '%2025%'
)
SELECT ROUND(SUM(hour_mid_pt * solar_only_mw)   FILTER (WHERE solar_only_mw > 0)
           / SUM(solar_only_mw)                 FILTER (WHERE solar_only_mw > 0), 2)   AS centroid_solar_only,
       ROUND(SUM(hour_mid_pt * solar_hybrid_mw) FILTER (WHERE solar_hybrid_mw > 0)
           / SUM(solar_hybrid_mw)               FILTER (WHERE solar_hybrid_mw > 0), 2) AS centroid_solar_plus_battery,
       ROUND(100.0 * SUM(solar_hybrid_mw) FILTER (WHERE solar_hybrid_mw > 0)
           / SUM(COALESCE(solar_only_mw,0) + COALESCE(solar_hybrid_mw,0))
             FILTER (WHERE COALESCE(solar_only_mw,0) + COALESCE(solar_hybrid_mw,0) > 0), 1) AS hybrid_share_pct
FROM h
WHERE month BETWEEN 4 AND 9;
