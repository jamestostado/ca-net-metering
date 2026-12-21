-- =====================================================================
-- 01_create_schemas.sql
-- Purpose: Create the three schemas (layers) used by this project.
--
--   raw       Data exactly as received from each source. All columns are
--             text. Never edited by hand; reloaded from source files.
--   clean     Typed, standardized, deduplicated tables built from raw
--             by the 05_clean_*.sql scripts.
--   analysis  Views that answer the research questions. Read by the
--             Python notebooks and the Power BI report.
--
-- Run:  psql -d nem -f sql/01_create_schemas.sql
-- Safe to re-run: IF NOT EXISTS skips schemas that already exist.
-- =====================================================================

CREATE SCHEMA IF NOT EXISTS raw;
CREATE SCHEMA IF NOT EXISTS clean;
CREATE SCHEMA IF NOT EXISTS analysis;

COMMENT ON SCHEMA raw      IS 'Source data as received; all text columns; no edits.';
COMMENT ON SCHEMA clean    IS 'Typed, standardized, deduplicated tables built from raw.';
COMMENT ON SCHEMA analysis IS 'Views for the memo, notebooks, and Power BI report.';
