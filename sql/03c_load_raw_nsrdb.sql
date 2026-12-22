-- =====================================================================
-- 03c_load_raw_nsrdb.sql
-- Purpose: Load NSRDB GOES TMY v4.0.0 hourly data into raw.nsrdb_tmy,
--          exactly as built by the notebook (nsrdb_tmy.csv).
--
-- Run from the repo folder:
--   psql -d nem -v nsrdbdir="/path/to/folder with nsrdb_tmy.csv" -f sql/03c_load_raw_nsrdb.sql
--
-- Safe to re-run: empties the table first, inside a transaction.
-- =====================================================================

\set ON_ERROR_STOP on
\timing on

\cd :nsrdbdir

BEGIN;

TRUNCATE raw.nsrdb_tmy;

\copy raw.nsrdb_tmy (location, utility, site_lat, site_lon, year, month, day, hour, minute, temperature, alpha, aerosol_optical_depth, asymmetry, clearsky_dhi, clearsky_dni, clearsky_ghi, cloud_fill_flag, cloud_type, dew_point, dhi, dni, fill_flag, ghi, ozone, relative_humidity, solar_zenith_angle, ssa, surface_albedo, pressure, precipitable_water, wind_direction, wind_speed, source_file) FROM 'nsrdb_tmy.csv' WITH (FORMAT csv, HEADER true)

COMMIT;

-- Quick check: rows per location (expected 8,760 each, 43,800 total)
SELECT location, utility, site_lat, site_lon, COUNT(*) AS rows_loaded
FROM raw.nsrdb_tmy
GROUP BY location, utility, site_lat, site_lon
ORDER BY utility, location;
