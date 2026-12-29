-- =====================================================================
-- 03j_load_raw_pvwatts.sql
-- Purpose: Load PVWatts V8 hourly production into raw.pvwatts_hourly.
--
-- Input: pvwatts_hourly.csv, made by analysis/11_fetch_pvwatts.ipynb
--
-- Run from the repo folder:
--   psql -d nem -v pvdir=/Users/jamestostado/Documents/nem/pvwatts -f sql/03j_load_raw_pvwatts.sql
-- Safe to re-run: empties the table first, inside a transaction.
-- =====================================================================

\set ON_ERROR_STOP on
\timing on
\pset pager off

\cd :pvdir

BEGIN;

TRUNCATE raw.pvwatts_hourly;

ALTER TABLE raw.pvwatts_hourly ALTER COLUMN source_file SET DEFAULT 'pvwatts_hourly.csv';

\copy raw.pvwatts_hourly (location, utility, lat, lon, hour_index, ac_w, station_tz, weather_file, ac_annual_kwh, capacity_factor, param_system_capacity, param_module_type, param_array_type, param_tilt, param_azimuth, param_losses) FROM 'pvwatts_hourly.csv' WITH (FORMAT csv, HEADER true)

ALTER TABLE raw.pvwatts_hourly ALTER COLUMN source_file DROP DEFAULT;

COMMIT;

-- Quick check: expect 43,800 rows = 5 locations x 8,760 hours
SELECT location, utility, COUNT(*) AS hours
FROM raw.pvwatts_hourly
GROUP BY location, utility
ORDER BY utility, location;
