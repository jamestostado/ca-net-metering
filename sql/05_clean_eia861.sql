-- =====================================================================
-- 05_clean_eia861.sql
-- Purpose: Build clean.eia861_net_metering from raw.eia861_net_metering
--          (long format: one row per utility x technology x measure x sector).
--
-- Fixes applied:
--   * EIA's "." (no data) -> NULL; values converted with clean.to_num()
--     (defined in 05_clean_dgstats.sql; run that first).
--   * Rows with no state and no utility number (one sheet row = 110 long
--     rows; V-020) are excluded: they are not a utility.
--   * EIA "State Adjustment" rows (utility_number 99999; in CA one per
--     balancing authority, 5 rows) are kept but flagged, so they can be
--     left out of utility comparisons.
--   * ba_code blank -> '(none)', so the grain can be enforced with a key.
--
-- Grain: year + state + utility_number + ba_code + technology + measure + sector
--
-- Run:  psql -d nem -f sql/05_clean_eia861.sql
-- Safe to re-run: drops and rebuilds the clean table.
-- =====================================================================

\set ON_ERROR_STOP on
\timing on
\pset pager off

DROP TABLE IF EXISTS clean.eia861_net_metering;

CREATE TABLE clean.eia861_net_metering AS
SELECT
    clean.to_num(year)::int                         AS data_year,
    TRIM(state)                                     AS state,
    TRIM(utility_number)                            AS utility_number,
    TRIM(utility_name)                              AS utility_name,
    COALESCE(NULLIF(TRIM(ba_code), ''), '(none)')   AS ba_code,
    NULLIF(TRIM(photovoltaic_capacity_mw_type), '') AS pv_capacity_type,   -- 'AC' or 'DC'
    (TRIM(utility_number) = '99999')                AS is_state_adjustment,
    TRIM(technology)                                AS technology,
    TRIM(measure)                                   AS measure,
    TRIM(sector)                                    AS sector,
    clean.to_num(value)                             AS value,
    (TRIM(value) = '.')                             AS value_was_no_data,
    source_file
FROM raw.eia861_net_metering
WHERE NULLIF(TRIM(state), '') IS NOT NULL
  AND NULLIF(TRIM(utility_number), '') IS NOT NULL;

ALTER TABLE clean.eia861_net_metering
    ADD PRIMARY KEY (data_year, state, utility_number, ba_code, technology, measure, sector);

COMMENT ON TABLE clean.eia861_net_metering IS
  'EIA-861 net metering by utility, long format, typed. "." -> NULL. State Adjustment rows flagged.';


-- ---------------------------------------------------------------------
-- Post-build checks
-- ---------------------------------------------------------------------

-- a. Rows: raw vs clean, and how many were excluded (expected: 110,
--    the one sheet row with no state/utility)
SELECT (SELECT COUNT(*) FROM raw.eia861_net_metering)   AS raw_rows,
       (SELECT COUNT(*) FROM clean.eia861_net_metering) AS clean_rows,
       (SELECT COUNT(*) FROM raw.eia861_net_metering)
     - (SELECT COUNT(*) FROM clean.eia861_net_metering) AS excluded_rows;

-- b. What the excluded rows contain (to confirm they are not data)
SELECT utility_name, technology, measure, sector, value
FROM raw.eia861_net_metering
WHERE NULLIF(TRIM(state), '') IS NULL OR NULLIF(TRIM(utility_number), '') IS NULL
LIMIT 10;

-- c. Conversion: values that were neither a number nor "." (expected 0)
SELECT COUNT(*) FILTER (WHERE value IS NULL AND NOT value_was_no_data) AS failed_values,
       COUNT(*) FILTER (WHERE value_was_no_data)                      AS no_data_values,
       COUNT(*)                                                       AS total_values
FROM clean.eia861_net_metering;

-- d. The three utilities in this project are present, once each
SELECT m.utility_code, e.utility_name, e.ba_code, e.pv_capacity_type,
       COUNT(*) AS long_rows
FROM clean.utility_map m
JOIN clean.eia861_net_metering e
  ON e.utility_number = m.eia_utility_number AND e.state = 'CA'
GROUP BY 1, 2, 3, 4
ORDER BY 1;
