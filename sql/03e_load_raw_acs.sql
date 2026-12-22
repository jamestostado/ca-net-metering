-- =====================================================================
-- 03e_load_raw_acs.sql
-- Purpose: Load ACS 5-year ZCTA data (acs_zcta_2024.csv) into raw.acs_zcta.
--
-- Run from the repo folder:
--   psql -d nem -v acsdir="/path/to/folder with acs_zcta_2024.csv" -f sql/03e_load_raw_acs.sql
--
-- Safe to re-run: empties the table first, inside a transaction.
-- =====================================================================

\set ON_ERROR_STOP on
\timing on
\pset pager off

\cd :acsdir

BEGIN;

TRUNCATE raw.acs_zcta;

\copy raw.acs_zcta (zcta, name, b01003_001e, b19013_001e, b19013_001m, b25003_001e, b25003_002e, b25003_003e, b25024_001e, b25024_002e, b03002_001e, b03002_003e, b03002_004e, b03002_006e, b03002_012e, acs_year) FROM 'acs_zcta_2024.csv' WITH (FORMAT csv, HEADER true)

COMMIT;

-- Quick check: total ZCTAs, and California-range ZCTAs (90000-96199)
SELECT COUNT(*)                                             AS zctas_loaded,
       COUNT(*) FILTER (WHERE zcta BETWEEN '90000' AND '96199') AS ca_range_zctas
FROM raw.acs_zcta;
