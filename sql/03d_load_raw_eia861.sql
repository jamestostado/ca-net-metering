-- =====================================================================
-- 03d_load_raw_eia861.sql
-- Purpose: Load EIA-861 net metering (utility level, long format) into
--          raw.eia861_net_metering.
--
-- Input: eia861_net_metering_2025.csv, made by
--        analysis/01_convert_eia861.py from Net_Metering_2025.xlsx
--
-- Run from the repo folder:
--   psql -d nem -v eiadir="/path/to/folder with the csv" -f sql/03d_load_raw_eia861.sql
--
-- Safe to re-run: empties the table first, inside a transaction.
-- =====================================================================

\set ON_ERROR_STOP on
\timing on

\cd :eiadir

BEGIN;

TRUNCATE raw.eia861_net_metering;

\copy raw.eia861_net_metering (year, state, utility_number, utility_name, ba_code, photovoltaic_capacity_mw_type, technology, measure, sector, value, source_file) FROM 'eia861_net_metering_2025.csv' WITH (FORMAT csv, HEADER true)

COMMIT;

-- Quick check: utilities and rows per state (California shown first)
SELECT state,
       COUNT(DISTINCT utility_number) AS utilities,
       COUNT(*)                       AS rows_loaded
FROM raw.eia861_net_metering
GROUP BY state
ORDER BY (state = 'CA') DESC, state
LIMIT 10;
