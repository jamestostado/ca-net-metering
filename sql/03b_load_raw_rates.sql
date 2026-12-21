-- =====================================================================
-- 03b_load_raw_rates.sql
-- Purpose: Load Net Surplus Compensation (NSC) rates for SCE, SDG&E,
--          and PG&E into raw.nsc_rates, exactly as scraped.
--
-- Input: nsc_rates.csv, built by analysis/00_data_scrape_exploration.ipynb
--        (columns: utility, month_text, year_text, rate_text, source)
--
-- Run from the repo folder:
--   psql -d nem -v ratesdir="/path/to/folder with nsc_rates.csv" -f sql/03b_load_raw_rates.sql
--
-- Safe to re-run: empties the table first, inside a transaction.
-- Note: empty CSV fields load as NULL (e.g. SCE year_text, because SCE
-- publishes month and year in one field).
-- =====================================================================

\set ON_ERROR_STOP on
\timing on

\cd :ratesdir

BEGIN;

TRUNCATE raw.nsc_rates;

\copy raw.nsc_rates (utility, month_text, year_text, rate_text, source) FROM 'nsc_rates.csv' WITH (FORMAT csv, HEADER true)

COMMIT;

-- Quick check: rows loaded per utility and source
SELECT utility, source, COUNT(*) AS rows_loaded
FROM raw.nsc_rates
GROUP BY utility, source
ORDER BY utility, source;
