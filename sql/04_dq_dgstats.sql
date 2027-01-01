-- =====================================================================
-- 04_dq_dgstats.sql
-- Purpose: Data-quality checks on raw.dgstats_apps.
--          Results are recorded in docs/validation_log.md.
-- Run:  psql -d nem -f sql/04_dq_dgstats.sql
--
-- Raw columns are all TEXT. A value counts as "missing" if it is NULL
-- or only spaces (an empty quoted field loads as '' rather than NULL).
-- =====================================================================

-- Show wide one-row results vertically, so they are readable.
-- (psql commands such as \x cannot have a comment on the same line.)
\x auto


-- ---------------------------------------------------------------------
-- V-006: row counts
-- Expected 2,398,877 = sum over the 5 files of (wc -l minus header and footer)
-- ---------------------------------------------------------------------
SELECT COUNT(*) AS total_rows
FROM raw.dgstats_apps;

-- Should sum to the total; a NULL group would mean rows with no utility
SELECT utility, COUNT(*) AS row_count
FROM raw.dgstats_apps
GROUP BY utility
ORDER BY row_count DESC;


-- ---------------------------------------------------------------------
-- V-011: duplicate keys and table grain
-- ---------------------------------------------------------------------
-- (a) application_ids that appear more than once
SELECT utility, application_id, COUNT(*) AS copies
FROM raw.dgstats_apps
GROUP BY utility, application_id
HAVING COUNT(*) > 1
ORDER BY copies DESC
LIMIT 20;

-- (b) the repeated IDs shown row by row
SELECT application_id, technology_type, system_size_ac,
       nempv_or_nonnempv, service_zip, mounting_method
FROM raw.dgstats_apps
WHERE application_id IN (
    SELECT application_id
    FROM raw.dgstats_apps
    GROUP BY application_id
    HAVING COUNT(*) > 1
)
ORDER BY application_id, technology_type;

-- (c) grain test: is (utility, application_id, technology_type) unique?
--     0 rows = yes
SELECT utility, application_id, technology_type, COUNT(*) AS copies
FROM raw.dgstats_apps
GROUP BY utility, application_id, technology_type
HAVING COUNT(*) > 1
ORDER BY copies DESC
LIMIT 20;


-- ---------------------------------------------------------------------
-- V-012: missing values in the columns the analysis depends on
-- Pattern: COUNT(*) FILTER (WHERE <missing>) counts missing values per
-- column in a single pass over the table.
-- ---------------------------------------------------------------------
SELECT
    COUNT(*)                                                                    AS total_rows,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(application_id), '')    IS NULL)        AS missing_application_id,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(technology_type), '')   IS NULL)        AS missing_technology_type,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(customer_sector), '')   IS NULL)        AS missing_customer_sector,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(application_status), '') IS NULL)       AS missing_application_status,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(system_size_ac), '')    IS NULL)        AS missing_system_size_ac,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(system_size_dc), '')    IS NULL)        AS missing_system_size_dc,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(app_received_date), '') IS NULL)        AS missing_app_received_date,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(app_approved_date), '') IS NULL)        AS missing_app_approved_date,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(service_zip), '')       IS NULL)        AS missing_service_zip,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(service_county), '')    IS NULL)        AS missing_service_county,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(nem_tariff), '')        IS NULL)        AS missing_nem_tariff,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(decommissioned_date), '') IS NULL)      AS missing_decommissioned_date
FROM raw.dgstats_apps;


-- ---------------------------------------------------------------------
-- V-013: category values (what codes actually appear?)
-- Needed before filtering: e.g. is solar spelled 'Photovoltaic' everywhere?
-- ---------------------------------------------------------------------
SELECT 'technology_type' AS column_name, technology_type AS value, COUNT(*) AS row_count
FROM raw.dgstats_apps GROUP BY technology_type
UNION ALL
SELECT 'customer_sector', customer_sector, COUNT(*)
FROM raw.dgstats_apps GROUP BY customer_sector
UNION ALL
SELECT 'application_status', application_status, COUNT(*)
FROM raw.dgstats_apps GROUP BY application_status
UNION ALL
SELECT 'nem_tariff', nem_tariff, COUNT(*)
FROM raw.dgstats_apps GROUP BY nem_tariff
ORDER BY column_name, row_count DESC;


-- ---------------------------------------------------------------------
-- V-014: value formats ("shapes")
-- Pattern: replace every digit with 9 and every letter with A, then count
-- the shapes. '9999-99-99' = ISO date; '99999' = 5-digit ZIP. Rare shapes
-- point straight at malformed values.
-- ---------------------------------------------------------------------
SELECT 'app_approved_date' AS column_name,
       REGEXP_REPLACE(REGEXP_REPLACE(app_approved_date, '[0-9]', '9', 'g'), '[A-Za-z]', 'A', 'g') AS shape,
       COUNT(*) AS row_count,
       MIN(app_approved_date) AS example
FROM raw.dgstats_apps GROUP BY 2
UNION ALL
SELECT 'service_zip',
       REGEXP_REPLACE(REGEXP_REPLACE(service_zip, '[0-9]', '9', 'g'), '[A-Za-z]', 'A', 'g'),
       COUNT(*), MIN(service_zip)
FROM raw.dgstats_apps GROUP BY 2
UNION ALL
SELECT 'system_size_ac',
       REGEXP_REPLACE(REGEXP_REPLACE(system_size_ac, '[0-9]+', '9', 'g'), '[A-Za-z]', 'A', 'g'),
       COUNT(*), MIN(system_size_ac)
FROM raw.dgstats_apps GROUP BY 2
ORDER BY column_name, row_count DESC;


-- ---------------------------------------------------------------------
-- V-015: solar rows by utility  (query written by J. Tostado)
-- Solar = technology_type CONTAINS 'Photovoltaic' or 'Solar PV'.
-- An exact match (= 'Photovoltaic') would miss >1.2M solar rows, because
-- technology_type is a comma-separated list (see V-013).
-- ---------------------------------------------------------------------
SELECT utility, COUNT(*) AS solar_rows
FROM raw.dgstats_apps
WHERE (technology_type ILIKE '%Photovoltaic%' OR technology_type ILIKE '%Solar PV%')
GROUP BY utility
ORDER BY solar_rows DESC;


-- ---------------------------------------------------------------------
-- V-016: negative and zero system sizes, by status
-- V-014 found 2,607 negative system_size_ac values. Are they errors, or
-- do they mean something else (e.g. capacity removed on an expansion)?
-- The ::numeric cast is safe here: V-014 showed every value is shaped
-- 9.9 or -9.9.
-- ---------------------------------------------------------------------
SELECT application_status,
       COUNT(*) FILTER (WHERE system_size_ac::numeric < 0)  AS negative_rows,
       COUNT(*) FILTER (WHERE system_size_ac::numeric = 0)  AS zero_rows,
       MIN(system_size_ac::numeric)                         AS smallest_value,
       COUNT(*)                                             AS total_rows
FROM raw.dgstats_apps
GROUP BY application_status
HAVING COUNT(*) FILTER (WHERE system_size_ac::numeric <= 0) > 0
ORDER BY negative_rows DESC, zero_rows DESC;


-- ---------------------------------------------------------------------
-- V-017: which statuses have a decommission date?
-- V-012 found 70,487 rows with a decommission date, but only ~6,400 rows
-- with a 'Decommissioned*' status.
-- ---------------------------------------------------------------------
SELECT application_status,
       COUNT(*)                                                               AS total_rows,
       COUNT(*) FILTER (WHERE NULLIF(TRIM(decommissioned_date), '') IS NOT NULL) AS has_decommission_date
FROM raw.dgstats_apps
GROUP BY application_status
ORDER BY has_decommission_date DESC;


-- ---------------------------------------------------------------------
-- V-018: where are the blank ZIP codes? (by utility, solar vs. not)
-- 97,747 rows have no ZIP (V-012); they cannot join to Census data.
-- ---------------------------------------------------------------------
SELECT utility,
       (technology_type ILIKE '%Photovoltaic%' OR technology_type ILIKE '%Solar PV%') AS is_solar,
       COUNT(*)                                                         AS total_rows,
       COUNT(*) FILTER (WHERE NULLIF(TRIM(service_zip), '') IS NULL)    AS blank_zip
FROM raw.dgstats_apps
GROUP BY utility, is_solar
ORDER BY utility, is_solar DESC;

-- V-038  Tariff vs. application received-date window (J. Tostado)
-- Counts study-population systems whose received date falls outside the period
-- when their NEM tariff accepted new applications.

WITH base AS (                                      -- CTE 1: per-utility NEM 2.0 start
    SELECT utility, nem_tariff, app_received_date,
           CASE utility
                WHEN 'PGE'  THEN DATE '2016-12-15'
                WHEN 'SCE'  THEN DATE '2017-07-01'
                WHEN 'SDGE' THEN DATE '2016-06-29'
           END AS nem2_start
    FROM clean.dgstats_apps
    WHERE in_study_population
),
windows AS (                                        -- CTE 2: each row's allowed window
    SELECT utility, nem_tariff, app_received_date,
           CASE nem_tariff
                WHEN 'NEM 1.0' THEN DATE '1996-01-01'
                WHEN 'NEM 2.0' THEN nem2_start
                WHEN 'NBT'     THEN DATE '2023-04-15'
           END AS window_start,
           CASE nem_tariff
                WHEN 'NEM 1.0' THEN nem2_start - 1          -- day before NEM 2.0 opened
                WHEN 'NEM 2.0' THEN DATE '2023-04-14'
                WHEN 'NBT'     THEN NULL                    -- still open
           END AS window_end
    FROM base
),
labeled AS (                                        -- CTE 3: label each row
    SELECT utility, nem_tariff,
           CASE
                WHEN app_received_date IS NULL         THEN 'no_date'
                WHEN window_start IS NULL              THEN 'no_window'   -- e.g. 'NEM 1.0 & 2.0'
                WHEN app_received_date <  window_start THEN 'before'
                WHEN app_received_date >  window_end   THEN 'after'       -- NULL end never true
                ELSE 'in'
           END AS window_status
    FROM windows
)
SELECT utility, nem_tariff,
       COUNT(*)                                            AS total,
       COUNT(*) FILTER (WHERE window_status = 'before')    AS before_window,
       COUNT(*) FILTER (WHERE window_status = 'in')        AS in_window,
       COUNT(*) FILTER (WHERE window_status = 'after')     AS after_window,
       COUNT(*) FILTER (WHERE window_status = 'no_date')   AS no_date,
       COUNT(*) FILTER (WHERE window_status = 'no_window') AS no_window
FROM labeled
GROUP BY utility, nem_tariff
ORDER BY utility, nem_tariff;

-- V-038b  After-window rows: received year and days to approval (J. Tostado)

WITH base AS (                                      -- CTE 1: per-utility NEM 2.0 start
    SELECT utility, nem_tariff, app_received_date, app_approved_date,
           CASE utility
                WHEN 'PGE'  THEN DATE '2016-12-15'
                WHEN 'SCE'  THEN DATE '2017-07-01'
                WHEN 'SDGE' THEN DATE '2016-06-29'
           END AS nem2_start
    FROM clean.dgstats_apps
    WHERE in_study_population
),
windows AS (                                        -- CTE 2: each row's allowed window
    SELECT utility, nem_tariff, app_received_date, app_approved_date,
           CASE nem_tariff
                WHEN 'NEM 1.0' THEN DATE '1996-01-01'
                WHEN 'NEM 2.0' THEN nem2_start
                WHEN 'NBT'     THEN DATE '2023-04-15'
           END AS window_start,
           CASE nem_tariff
                WHEN 'NEM 1.0' THEN nem2_start - 1          -- day before NEM 2.0 opened
                WHEN 'NEM 2.0' THEN DATE '2023-04-14'
                WHEN 'NBT'     THEN NULL                    -- still open
           END AS window_end
    FROM base
),
labeled AS (                                        -- CTE 3: label each row
    SELECT utility, nem_tariff, app_received_date, app_approved_date,
           CASE
                WHEN app_received_date IS NULL         THEN 'no_date'
                WHEN window_start IS NULL              THEN 'no_window'   -- e.g. 'NEM 1.0 & 2.0'
                WHEN app_received_date <  window_start THEN 'before'
                WHEN app_received_date >  window_end   THEN 'after'       -- NULL end never true
                ELSE 'in'
           END AS window_status
    FROM windows
)
SELECT utility, nem_tariff,
       EXTRACT(YEAR FROM app_received_date) AS received_year,
       COUNT(*) AS systems,
       PERCENTILE_CONT(0.5) WITHIN GROUP
          (ORDER BY app_approved_date - app_received_date) AS median_days_to_approval
FROM labeled
WHERE window_status = 'after'
GROUP BY utility, nem_tariff, EXTRACT(YEAR FROM app_received_date)
ORDER BY utility, nem_tariff, received_year;

-- V-038c In-window NBT days to approval (comparison)

WITH base AS (                                      -- CTE 1: per-utility NEM 2.0 start
    SELECT utility, nem_tariff, app_received_date, app_approved_date,
           CASE utility
                WHEN 'PGE'  THEN DATE '2016-12-15'
                WHEN 'SCE'  THEN DATE '2017-07-01'
                WHEN 'SDGE' THEN DATE '2016-06-29'
           END AS nem2_start
    FROM clean.dgstats_apps
    WHERE in_study_population
),
windows AS (                                        -- CTE 2: each row's allowed window
    SELECT utility, nem_tariff, app_received_date, app_approved_date,
           CASE nem_tariff
                WHEN 'NEM 1.0' THEN DATE '1996-01-01'
                WHEN 'NEM 2.0' THEN nem2_start
                WHEN 'NBT'     THEN DATE '2023-04-15'
           END AS window_start,
           CASE nem_tariff
                WHEN 'NEM 1.0' THEN nem2_start - 1          -- day before NEM 2.0 opened
                WHEN 'NEM 2.0' THEN DATE '2023-04-14'
                WHEN 'NBT'     THEN NULL                    -- still open
           END AS window_end
    FROM base
),
labeled AS (                                        -- CTE 3: label each row
    SELECT utility, nem_tariff, app_received_date, app_approved_date,
           CASE
                WHEN app_received_date IS NULL         THEN 'no_date'
                WHEN window_start IS NULL              THEN 'no_window'   -- e.g. 'NEM 1.0 & 2.0'
                WHEN app_received_date <  window_start THEN 'before'
                WHEN app_received_date >  window_end   THEN 'after'       -- NULL end never true
                ELSE 'in'
           END AS window_status
    FROM windows
)
SELECT utility, nem_tariff,
       EXTRACT(YEAR FROM app_received_date) AS received_year,
       COUNT(*) AS systems,
       PERCENTILE_CONT(0.5) WITHIN GROUP
          (ORDER BY app_approved_date - app_received_date) AS median_days_to_approval
FROM labeled
WHERE window_status = 'in' AND nem_tariff = 'NBT'
GROUP BY utility, nem_tariff, EXTRACT(YEAR FROM app_received_date)
ORDER BY utility, nem_tariff, received_year;
