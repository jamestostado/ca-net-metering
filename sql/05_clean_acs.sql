-- =====================================================================
-- 05_clean_acs.sql
-- Purpose: Build clean.acs_zcta from raw.acs_zcta (ACS 5-year 2020-2024).
--          Typed counts, readable names, and the shares the equity
--          analysis uses (owner-occupied, detached single-family, race/
--          ethnicity groups).
--
-- Fixes applied:
--   * Census "no estimate" codes are large negative numbers (e.g.
--     -666666666 for a median that can't be computed). Any negative
--     value -> NULL. Counts and incomes cannot be negative.
--   * Shares are computed only when the denominator is > 0
--     (NULLIF(denominator, 0) avoids division by zero).
--   * in_ca_zip_range flags ZCTAs 90000-96199 (California's ZIP block).
--     The final California selection is made by joining to DGStats ZIPs.
--
-- Uses clean.to_num() from 05_clean_dgstats.sql (run that first).
-- Run:  psql -d nem -f sql/05_clean_acs.sql
-- Safe to re-run: drops and rebuilds the clean table.
-- =====================================================================

\set ON_ERROR_STOP on
\timing on
\pset pager off

DROP TABLE IF EXISTS clean.acs_zcta;

CREATE TABLE clean.acs_zcta AS
WITH typed AS (
    -- negative values are Census "no estimate" codes -> NULL
    SELECT
        TRIM(zcta)                                                   AS zcta,
        CASE WHEN clean.to_num(b01003_001e) >= 0 THEN clean.to_num(b01003_001e)::int END AS population,
        CASE WHEN clean.to_num(b19013_001e) >= 0 THEN clean.to_num(b19013_001e) END AS median_hh_income,
        CASE WHEN clean.to_num(b19013_001m) >= 0 THEN clean.to_num(b19013_001m) END AS median_hh_income_moe,
        CASE WHEN clean.to_num(b25003_001e) >= 0 THEN clean.to_num(b25003_001e) END AS occupied_units,
        CASE WHEN clean.to_num(b25003_002e) >= 0 THEN clean.to_num(b25003_002e) END AS owner_occupied,
        CASE WHEN clean.to_num(b25003_003e) >= 0 THEN clean.to_num(b25003_003e) END AS renter_occupied,
        CASE WHEN clean.to_num(b25024_001e) >= 0 THEN clean.to_num(b25024_001e) END AS housing_units,
        CASE WHEN clean.to_num(b25024_002e) >= 0 THEN clean.to_num(b25024_002e) END AS detached_1unit,
        CASE WHEN clean.to_num(b03002_001e) >= 0 THEN clean.to_num(b03002_001e) END AS pop_race_total,
        CASE WHEN clean.to_num(b03002_003e) >= 0 THEN clean.to_num(b03002_003e) END AS white_nh,
        CASE WHEN clean.to_num(b03002_004e) >= 0 THEN clean.to_num(b03002_004e) END AS black_nh,
        CASE WHEN clean.to_num(b03002_006e) >= 0 THEN clean.to_num(b03002_006e) END AS asian_nh,
        CASE WHEN clean.to_num(b03002_012e) >= 0 THEN clean.to_num(b03002_012e) END AS hispanic,
        clean.to_num(acs_year)::int                                  AS acs_year
    FROM raw.acs_zcta
)
SELECT t.*,
       (zcta BETWEEN '90000' AND '96199')                         AS in_ca_zip_range,
       ROUND(owner_occupied / NULLIF(occupied_units, 0), 4)        AS owner_share,
       ROUND(detached_1unit / NULLIF(housing_units, 0), 4)         AS detached_share,
       ROUND(white_nh       / NULLIF(pop_race_total, 0), 4)        AS white_nh_share,
       ROUND(black_nh       / NULLIF(pop_race_total, 0), 4)        AS black_nh_share,
       ROUND(asian_nh       / NULLIF(pop_race_total, 0), 4)        AS asian_nh_share,
       ROUND(hispanic       / NULLIF(pop_race_total, 0), 4)        AS hispanic_share
FROM typed t;

ALTER TABLE clean.acs_zcta ADD PRIMARY KEY (zcta);

COMMENT ON TABLE clean.acs_zcta IS
  'ACS 5-year 2020-2024 by ZCTA, typed; Census no-estimate codes -> NULL; shares computed.';


-- ---------------------------------------------------------------------
-- Post-build checks
-- ---------------------------------------------------------------------

-- a. Rows and California-range ZCTAs (expected 33,772 and 1,802; V-021)
SELECT COUNT(*) AS zctas,
       COUNT(*) FILTER (WHERE in_ca_zip_range) AS ca_range_zctas
FROM clean.acs_zcta;

-- b. Census "no estimate" codes that became NULL, by column (CA range)
SELECT
    COUNT(*) FILTER (WHERE clean.to_num(r.b19013_001e) < 0) AS income_no_estimate,
    COUNT(*) FILTER (WHERE clean.to_num(r.b19013_001m) < 0) AS income_moe_no_estimate,
    COUNT(*) FILTER (WHERE clean.to_num(r.b01003_001e) < 0) AS population_negative,
    COUNT(*) FILTER (WHERE clean.to_num(r.b01003_001e) = 0) AS population_zero,
    COUNT(*)                                                AS ca_range_zctas
FROM raw.acs_zcta r
WHERE r.zcta BETWEEN '90000' AND '96199';

-- c. Range checks on the computed shares (all must be between 0 and 1)
SELECT COUNT(*) FILTER (WHERE owner_share    NOT BETWEEN 0 AND 1) AS bad_owner_share,
       COUNT(*) FILTER (WHERE detached_share NOT BETWEEN 0 AND 1) AS bad_detached_share,
       COUNT(*) FILTER (WHERE white_nh_share + black_nh_share + asian_nh_share + hispanic_share > 1.0001)
                                                                  AS race_shares_over_1
FROM clean.acs_zcta;

-- d. How well DGStats ZIPs match ACS ZCTAs (study population only).
--    ZIP and ZCTA are not identical (requirements.md, Section 9).
SELECT COUNT(DISTINCT d.service_zip)                                  AS dgstats_zips,
       COUNT(DISTINCT d.service_zip) FILTER (WHERE a.zcta IS NOT NULL) AS zips_matched_to_zcta,
       COUNT(*)                                                       AS study_rows_with_zip,
       COUNT(*) FILTER (WHERE a.zcta IS NOT NULL)                     AS study_rows_matched,
       COUNT(*) FILTER (WHERE a.zcta IS NOT NULL AND a.median_hh_income IS NOT NULL)
                                                                      AS study_rows_with_income
FROM clean.dgstats_apps d
LEFT JOIN clean.acs_zcta a ON a.zcta = d.service_zip
WHERE d.in_study_population AND d.service_zip IS NOT NULL;
