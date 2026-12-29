-- =====================================================================
-- 05_clean_pvwatts.sql
-- Purpose: Typed PVWatts production on the 2027 clock, ready to join to
--          the NBT25 export rates (clean.nbt_export_rates).
--
-- Time: PVWatts hour_index counts hours from Jan 1 00:00 local STANDARD
--   time (UTC-8, no daylight saving). Export rates use local clock time
--   (with daylight saving) and weekday/weekend. So each hour is placed on
--   the 2027 calendar (the model year), read as UTC-8, then converted to
--   America/Los_Angeles clock time. In daylight-saving months the clock
--   hour is the standard-time hour + 1. Hours are hour beginning.
-- Day type: Saturday/Sunday = Weekend. Utility holidays (also "Weekend"
--   in the export-rate sheets) are not marked: about 8 days a year.
--
-- Run: psql -d nem -f sql/05_clean_pvwatts.sql
-- =====================================================================

\set ON_ERROR_STOP on
\pset pager off

BEGIN;

DROP TABLE IF EXISTS clean.pvwatts_hourly;

CREATE TABLE clean.pvwatts_hourly AS
WITH typed AS (
    SELECT m.utility_code                                          AS utility,
           r.location,
           r.hour_index::int                                       AS hour_index,
           TIMESTAMP '2027-01-01 00:00' + r.hour_index::int * INTERVAL '1 hour' AS ts_standard,
           clean.to_num(r.ac_w) / 1000.0                           AS ac_kwh_per_kw
    FROM raw.pvwatts_hourly r
    JOIN clean.utility_map m ON m.rates_utility = r.utility        -- 'PG&E' -> 'PGE'
),
clock AS (
    SELECT *,
           (ts_standard AT TIME ZONE 'Etc/GMT+8')                  -- read as UTC-8 (POSIX sign is reversed)
               AT TIME ZONE 'America/Los_Angeles'                  AS ts_clock
    FROM typed
)
SELECT utility,
       location,
       hour_index,
       ts_standard,
       ts_clock,
       EXTRACT(MONTH FROM ts_clock)::int                           AS month,
       CASE WHEN EXTRACT(ISODOW FROM ts_clock) IN (6, 7)
            THEN 'Weekend' ELSE 'Weekday' END                      AS day_type,
       EXTRACT(HOUR FROM ts_clock)::int                            AS hour,
       ac_kwh_per_kw
FROM clock;

ALTER TABLE clean.pvwatts_hourly ADD PRIMARY KEY (location, hour_index);

COMMENT ON TABLE clean.pvwatts_hourly IS
  'PVWatts V8 AC output (kWh per kW DC) by location and hour, placed on the 2027 local clock (hour beginning).';

COMMIT;


-- ---------------------------------------------------------------------
-- Checks
-- ---------------------------------------------------------------------

-- a. Rows and annual output per location (expect 8,760; matches the
--    notebook's annual_kwh_per_kw); no NULL or negative output.
SELECT utility, location,
       COUNT(*)                                        AS hours,
       ROUND(SUM(ac_kwh_per_kw), 1)                    AS annual_kwh_per_kw,
       COUNT(*) FILTER (WHERE ac_kwh_per_kw IS NULL)   AS null_output,
       COUNT(*) FILTER (WHERE ac_kwh_per_kw < 0)       AS negative_output
FROM clean.pvwatts_hourly
GROUP BY utility, location
ORDER BY utility, location;

-- b. Clock conversion: in July the output-weighted mean clock hour should
--    be about 1 hour later than in January (daylight saving), near solar noon.
SELECT month,
       ROUND(SUM((hour + 0.5) * ac_kwh_per_kw) / SUM(ac_kwh_per_kw), 2) AS output_centroid_clock
FROM clean.pvwatts_hourly
WHERE month IN (1, 7)
GROUP BY month
ORDER BY month;

-- c. Every utility x month x day type x hour has export rates for 2027.
--    Expect 0 rows.
SELECT DISTINCT p.utility, p.month, p.day_type, p.hour
FROM clean.pvwatts_hourly p
LEFT JOIN clean.nbt_export_rates e
       ON e.utility = p.utility AND e.month = p.month AND e.day_type = p.day_type
      AND e.hour = p.hour AND e.rate_name = 'NBT25' AND e.calendar_year = 2027
WHERE e.utility IS NULL
ORDER BY 1, 2, 3, 4;
