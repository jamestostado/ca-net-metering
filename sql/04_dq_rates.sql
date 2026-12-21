-- =====================================================================
-- 04_dq_rates.sql
-- Purpose: Data-quality checks on raw.nsc_rates (SCE, SDG&E, PG&E
--          Net Surplus Compensation rates, as scraped).
--          Results are recorded in docs/validation_log.md.
-- Run:  psql -d nem -f sql/04_dq_rates.sql
-- =====================================================================

-- V-007: rows by utility and source
-- Expected: SCE 192, SDG&E 192, PG&E 28 per PDF (56 total) = 440
SELECT utility, source, COUNT(*) AS row_count
FROM raw.nsc_rates
GROUP BY utility, source
ORDER BY utility, source;

-- V-008: missing year by utility
-- SCE expected 100% missing: SCE publishes month and year in one field
-- (month_text, e.g. 'July 2026'), so year_text is empty by design.
-- COUNT(*) FILTER keeps every utility in the output, so a 0 is shown
-- rather than the utility disappearing (as it would with WHERE).
SELECT utility,
       COUNT(*)                                  AS total_rows,
       COUNT(*) FILTER (WHERE year_text IS NULL) AS missing_year
FROM raw.nsc_rates
GROUP BY utility
ORDER BY utility;
