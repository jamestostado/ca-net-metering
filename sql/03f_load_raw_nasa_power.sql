-- =====================================================================
-- 03f_load_raw_nasa_power.sql
-- Purpose: Load NASA POWER regional monthly files into raw.nasa_power_monthly.
--
-- Files (renamed from the original downloads; contents unchanged):
--   nasa_power_west_la_2011_2022.csv  <- "WLA POWER_Regional_Monthly_2011_2022.csv"
--   nasa_power_east_la_2011_2022.csv  <- "ELA POWER_Regional_Monthly_2011_2022 2.csv"
--
-- Each file starts with a text header block (-BEGIN HEADER- ... -END HEADER-)
-- that is not data. sed deletes line 1 through the -END HEADER- line;
-- the next line is the CSV column header, skipped by HEADER true.
--
-- Run from the repo folder:
--   psql -d nem -v powerdir="/path/to/folder with both files" -f sql/03f_load_raw_nasa_power.sql
-- Safe to re-run: empties the table first, inside a transaction.
-- =====================================================================

\set ON_ERROR_STOP on
\timing on
\pset pager off

\cd :powerdir

BEGIN;

TRUNCATE raw.nasa_power_monthly;

ALTER TABLE raw.nasa_power_monthly ALTER COLUMN region      SET DEFAULT 'west_la';
ALTER TABLE raw.nasa_power_monthly ALTER COLUMN source_file SET DEFAULT 'nasa_power_west_la_2011_2022.csv';
\copy raw.nasa_power_monthly (parameter, year, lat, lon, jan, feb, mar, apr, may, jun, jul, aug, sep, oct, nov, dec, ann) FROM PROGRAM 'sed "1,/-END HEADER-/d" nasa_power_west_la_2011_2022.csv' WITH (FORMAT csv, HEADER true)

ALTER TABLE raw.nasa_power_monthly ALTER COLUMN region      SET DEFAULT 'east_la';
ALTER TABLE raw.nasa_power_monthly ALTER COLUMN source_file SET DEFAULT 'nasa_power_east_la_2011_2022.csv';
\copy raw.nasa_power_monthly (parameter, year, lat, lon, jan, feb, mar, apr, may, jun, jul, aug, sep, oct, nov, dec, ann) FROM PROGRAM 'sed "1,/-END HEADER-/d" nasa_power_east_la_2011_2022.csv' WITH (FORMAT csv, HEADER true)

ALTER TABLE raw.nasa_power_monthly ALTER COLUMN region      DROP DEFAULT;
ALTER TABLE raw.nasa_power_monthly ALTER COLUMN source_file DROP DEFAULT;

COMMIT;

-- Quick check: expected west_la 756 rows (63 points x 12 years),
-- east_la 240 rows (20 points x 12 years)
SELECT region,
       COUNT(*)                                AS rows_loaded,
       COUNT(DISTINCT year)                    AS years,
       COUNT(DISTINCT (lat, lon))              AS grid_points,
       MIN(year) AS first_year, MAX(year)      AS last_year
FROM raw.nasa_power_monthly
GROUP BY region
ORDER BY region;
