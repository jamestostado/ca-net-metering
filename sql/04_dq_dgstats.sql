-- =====================================================================
-- 04_dq_dgstats.sql
-- Purpose: Data-quality checks on raw.dgstats_apps.
--          Results are recorded in docs/validation_log.md.
-- Run:  psql -d nem -f sql/04_dq_dgstats.sql
-- =====================================================================

-- V-006: total rows
-- Expected 2,398,877 = sum over the 5 files of (wc -l minus header and footer)
SELECT COUNT(*) AS total_rows
FROM raw.dgstats_apps;

-- V-006: rows by utility
-- Should sum to the total; a NULL group would mean rows with no utility
SELECT utility, COUNT(*) AS row_count
FROM raw.dgstats_apps
GROUP BY utility
ORDER BY row_count DESC;
