-- =====================================================================
-- 03h_load_raw_eia861_sales.sql
-- Purpose: Load EIA-861 sales to ultimate customers (long format) into
--          raw.eia861_sales.
--
-- Input: eia861_sales_2025.csv, made by analysis/02_convert_eia861_sales.py
--
-- Run from the repo folder:
--   psql -d nem -v eiadir="/path/to/folder with the csv" -f sql/03h_load_raw_eia861_sales.sql
-- Safe to re-run: empties the table first, inside a transaction.
-- =====================================================================

\set ON_ERROR_STOP on
\timing on
\pset pager off

\cd :eiadir

BEGIN;

TRUNCATE raw.eia861_sales;

\copy raw.eia861_sales (data_year, utility_number, utility_name, part, service_type, data_type, state, ownership, ba_code, sector, measure, unit, value, source_file) FROM 'eia861_sales_2025.csv' WITH (FORMAT csv, HEADER true)

COMMIT;

-- Quick check: rows loaded, and the rows for the three project utilities
SELECT COUNT(*) AS rows_loaded FROM raw.eia861_sales;

SELECT utility_number, utility_name, part, service_type, data_type, COUNT(*) AS long_rows
FROM raw.eia861_sales
WHERE state = 'CA' AND utility_number IN ('14328', '17609', '16609')
GROUP BY 1, 2, 3, 4, 5
ORDER BY 1, 3, 4;
