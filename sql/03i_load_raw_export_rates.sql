-- =====================================================================
-- 03i_load_raw_export_rates.sql
-- Purpose: Load Net Billing Tariff export rates (vintage NBT25):
--   * SCE:   NBT25 MIDAS File.csv              -> raw.nbt_export_midas
--   * SDG&E: LY2025 NBT Pricing Upload MIDAS.csv (this is the file with
--            NBT25; the "Current Year" file has NBT00 only, despite its
--            Readme; V-036)                     -> raw.nbt_export_midas
--   * PG&E:  pge_eec_2025.csv (from the 2025 PDF price sheet)
--                                               -> raw.pge_eec_sheet
--
-- Expected files in the folder passed as ratesdir (renamed, no spaces):
--   sce_nbt25_midas.csv, sdge_nbt25_midas.csv, pge_eec_2025.csv
--
-- Run from the repo folder:
--   psql -d nem -v ratesdir="/path/to/export_rates" -f sql/03i_load_raw_export_rates.sql
-- Safe to re-run: empties both tables first, inside a transaction.
-- =====================================================================

\set ON_ERROR_STOP on
\timing on
\pset pager off

\cd :ratesdir

BEGIN;

TRUNCATE raw.nbt_export_midas;
TRUNCATE raw.pge_eec_sheet;

ALTER TABLE raw.nbt_export_midas ALTER COLUMN source_file SET DEFAULT 'sce_nbt25_midas.csv';
\copy raw.nbt_export_midas (rin, rate_name, date_start, time_start, date_end, time_end, day_start, day_end, value_name, value, unit, rate_type, sector) FROM 'sce_nbt25_midas.csv' WITH (FORMAT csv, HEADER true)

ALTER TABLE raw.nbt_export_midas ALTER COLUMN source_file SET DEFAULT 'sdge_nbt25_midas.csv';
\copy raw.nbt_export_midas (rin, rate_name, date_start, time_start, date_end, time_end, day_start, day_end, value_name, value, unit, rate_type, sector) FROM 'sdge_nbt25_midas.csv' WITH (FORMAT csv, HEADER true)

ALTER TABLE raw.nbt_export_midas ALTER COLUMN source_file DROP DEFAULT;

\copy raw.pge_eec_sheet (utility, rate_name, calendar_year, month, day_type, hour, component, value, source_file) FROM 'pge_eec_2025.csv' WITH (FORMAT csv, HEADER true)

COMMIT;

-- Quick check (expected: SCE 368,160 rows; SDG&E 350,640; PG&E 1,152)
SELECT source_file, rin, rate_name, COUNT(*) AS rows_loaded
FROM raw.nbt_export_midas
GROUP BY 1, 2, 3
ORDER BY 1, 2;

SELECT rate_name, calendar_year, COUNT(*) AS rows_loaded
FROM raw.pge_eec_sheet
GROUP BY 1, 2;
