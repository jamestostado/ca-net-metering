-- =====================================================================
-- 05_clean_dgstats.sql
-- Purpose: Build clean.dgstats_apps from raw.dgstats_apps:
--          typed columns, standardized codes, and flags that encode the
--          project's definitions. Also builds clean.utility_map and two
--          safe-conversion helper functions used by all clean scripts.
--
-- Decisions applied (see docs/validation_log.md):
--   * Solar  = technology_type contains 'Photovoltaic' or 'Solar PV' (V-013, V-015)
--   * Active = application_status = 'Interconnected' (V-017; decided 2026-12-23)
--   * Size   = system sizes <= 0 kept as rows, but size_valid = false and
--              excluded from capacity totals; no sign-flipping (V-016, V-019)
--   * Net-metered = nem_tariff is not blank (V-028; decided 2026-12-23).
--     STUDY POPULATION = in_study_population = solar AND active AND net-metered
--   * Grain  = one row per utility + application_id + technology_type (V-011),
--              enforced below by a primary key
--
-- Run:  psql -d nem -f sql/05_clean_dgstats.sql
-- Safe to re-run: drops and rebuilds the clean table.
-- =====================================================================

\set ON_ERROR_STOP on
\timing on
\pset pager off


-- ---------------------------------------------------------------------
-- 1. Helper functions: convert text safely.
-- A plain cast ('abc'::numeric) stops the whole query with an error.
-- These return NULL instead, so one bad value can't block the build,
-- and the post-build check (section 4) counts how many values failed.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION clean.to_num(t text) RETURNS numeric
LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE
             WHEN REPLACE(TRIM(t), ',', '') ~ '^-?[0-9]+(\.[0-9]+)?$'
             THEN REPLACE(TRIM(t), ',', '')::numeric
           END
$$;

CREATE OR REPLACE FUNCTION clean.to_date_iso(t text) RETURNS date
LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE
             WHEN TRIM(t) ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
             THEN TRIM(t)::date
           END
$$;


-- ---------------------------------------------------------------------
-- 2. Utility lookup table: one row per utility, with the name each
--    source uses. Joins between sources go through this table instead
--    of hard-coded spellings (V-006: DGStats says 'PGE', rates say 'PG&E').
-- EIA utility numbers are checked against raw.eia861_net_metering by the
-- query at the end of this script.
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS clean.utility_map;
CREATE TABLE clean.utility_map (
    utility_code       text PRIMARY KEY,   -- short code used in clean tables
    dgstats_utility    text NOT NULL,      -- as written in DGStats
    rates_utility      text NOT NULL,      -- as written in raw.nsc_rates
    eia_utility_number text NOT NULL,      -- EIA-861 utility number
    display_name       text NOT NULL
);

INSERT INTO clean.utility_map VALUES
    ('PGE',  'PGE',  'PG&E',  '14328', 'Pacific Gas & Electric'),
    ('SCE',  'SCE',  'SCE',   '17609', 'Southern California Edison'),
    ('SDGE', 'SDGE', 'SDG&E', '16609', 'San Diego Gas & Electric');


-- ---------------------------------------------------------------------
-- 3. Clean table. Keeps the columns the analysis uses; the full 122
--    raw columns stay available in raw.dgstats_apps.
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS clean.dgstats_apps;

CREATE TABLE clean.dgstats_apps AS
SELECT
    -- identity
    m.utility_code                                          AS utility,
    TRIM(r.application_id)                                  AS application_id,
    NULLIF(TRIM(r.location_id), '')                         AS location_id,      -- site ID; PGE and SDGE only (SCE files lack it, V-004)
    NULLIF(TRIM(r.preceding_id), '')                        AS preceding_id,
    NULLIF(TRIM(r.superceding_id), '')                      AS superceding_id,
    TRIM(r.technology_type)                                 AS technology_type,

    -- status
    TRIM(r.application_status)                              AS application_status,
    CASE
        WHEN r.application_status = 'Interconnected'        THEN 'Interconnected'
        WHEN r.application_status ILIKE 'Expansion%'        THEN 'Expansion'
        WHEN r.application_status ILIKE 'Decommissioned%'   THEN 'Decommissioned'  -- 5 spellings (V-013)
        ELSE 'Other'
    END                                                     AS status_group,

    -- definitions as flags
    (r.technology_type ILIKE '%Photovoltaic%'
     OR r.technology_type ILIKE '%Solar PV%')               AS is_solar,
    (r.application_status = 'Interconnected')               AS is_active,
    (r.technology_type ILIKE '%Battery%')                   AS has_storage,
    (NULLIF(TRIM(r.nem_tariff), '') IS NOT NULL)            AS is_net_metered,
    ((r.technology_type ILIKE '%Photovoltaic%' OR r.technology_type ILIKE '%Solar PV%')
      AND r.application_status = 'Interconnected'
      AND NULLIF(TRIM(r.nem_tariff), '') IS NOT NULL)       AS in_study_population,

    -- location
    CASE WHEN TRIM(r.service_zip) ~ '^[0-9]{5}$'
         THEN TRIM(r.service_zip) END                       AS service_zip,
    NULLIF(TRIM(r.service_city), '')                        AS service_city,
    NULLIF(TRIM(r.service_county), '')                      AS service_county,

    -- customer and tariff
    NULLIF(NULLIF(TRIM(r.customer_sector), ''), 'Not Available') AS customer_sector,
    CASE TRIM(r.nem_tariff)
        WHEN '1.0'       THEN 'NEM 1.0'
        WHEN '2.0'       THEN 'NEM 2.0'
        WHEN 'NBT'       THEN 'NBT'
        WHEN '1.0 & 2.0' THEN 'NEM 1.0 & 2.0'   -- 12 rows (V-013); kept as its own value
    END                                                     AS nem_tariff,
    NULLIF(TRIM(r.interconnection_program), '')             AS interconnection_program,
    NULLIF(TRIM(r.third_party_owned), '')                   AS third_party_owned,
    NULLIF(TRIM(r.mounting_method), '')                     AS mounting_method,

    -- sizes (kW) and the validity flag
    clean.to_num(r.system_size_ac)                          AS system_size_ac_kw,
    clean.to_num(r.system_size_dc)                          AS system_size_dc_kw,
    COALESCE(clean.to_num(r.system_size_ac) > 0, false)     AS size_valid,
    clean.to_num(r.storage_capacity_kwh)                    AS storage_capacity_kwh,

    -- cost
    clean.to_num(r.total_system_cost)                       AS total_system_cost,
    clean.to_num(r.cost_per_watt)                           AS cost_per_watt,

    -- dates
    clean.to_date_iso(r.app_received_date)                  AS app_received_date,
    clean.to_date_iso(r.app_approved_date)                  AS app_approved_date,
    clean.to_date_iso(r.decommissioned_date)                AS decommissioned_date,
    EXTRACT(YEAR FROM clean.to_date_iso(r.app_approved_date))::int AS approved_year,

    -- lineage
    r.source_file
FROM raw.dgstats_apps r
JOIN clean.utility_map m ON m.dgstats_utility = r.utility;

-- Enforce the grain: the build fails here if any combination repeats.
ALTER TABLE clean.dgstats_apps
    ADD PRIMARY KEY (utility, application_id, technology_type);

-- Indexes on the columns the analysis filters and groups by
CREATE INDEX ON clean.dgstats_apps (is_solar, is_active);
CREATE INDEX ON clean.dgstats_apps (in_study_population);
CREATE INDEX ON clean.dgstats_apps (approved_year);
CREATE INDEX ON clean.dgstats_apps (service_zip);

COMMENT ON TABLE clean.dgstats_apps IS
  'DGStats applications, typed and standardized. Grain: utility + application_id + technology_type. Flags: is_solar, is_active, is_net_metered, in_study_population, size_valid, has_storage.';


-- ---------------------------------------------------------------------
-- 4. Post-build checks (results go to the validation log)
-- ---------------------------------------------------------------------

-- 4a. Row count: clean must equal raw (no rows lost in the utility join)
SELECT (SELECT COUNT(*) FROM raw.dgstats_apps)   AS raw_rows,
       (SELECT COUNT(*) FROM clean.dgstats_apps) AS clean_rows;

-- 4b. Conversion failures: values present in raw that became NULL in clean.
--     Expected 0 for sizes and approved date (V-014 formats were clean).
SELECT
    COUNT(*) FILTER (WHERE NULLIF(TRIM(r.system_size_ac), '') IS NOT NULL AND c.system_size_ac_kw IS NULL)          AS failed_size_ac,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(r.system_size_dc), '') IS NOT NULL AND c.system_size_dc_kw IS NULL)          AS failed_size_dc,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(r.app_approved_date), '') IS NOT NULL AND c.app_approved_date IS NULL)      AS failed_approved_date,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(r.app_received_date), '') IS NOT NULL AND c.app_received_date IS NULL)      AS failed_received_date,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(r.decommissioned_date), '') IS NOT NULL AND c.decommissioned_date IS NULL)  AS failed_decommissioned_date,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(r.total_system_cost), '') IS NOT NULL AND c.total_system_cost IS NULL)      AS failed_total_cost,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(r.service_zip), '') IS NOT NULL AND c.service_zip IS NULL)                  AS failed_zip,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(r.nem_tariff), '') IS NOT NULL AND c.nem_tariff IS NULL)                    AS unmapped_tariff
FROM raw.dgstats_apps r
JOIN clean.dgstats_apps c
  ON c.application_id = TRIM(r.application_id)
 AND c.technology_type = TRIM(r.technology_type);

-- 4c. The study population (solar AND active AND net-metered) by utility
SELECT utility,
       COUNT(*)                                          AS study_population,
       COUNT(*) FILTER (WHERE NOT size_valid)            AS invalid_size,
       ROUND(SUM(system_size_ac_kw) FILTER (WHERE size_valid) / 1000, 1) AS capacity_mw_ac,
       MIN(app_approved_date)                            AS earliest_approval,
       MAX(app_approved_date)                            AS latest_approval
FROM clean.dgstats_apps
WHERE in_study_population
GROUP BY utility
ORDER BY utility;

-- 4d. Status groups: every raw status lands in exactly one group
SELECT status_group, COUNT(*) AS row_count
FROM clean.dgstats_apps
GROUP BY status_group
ORDER BY row_count DESC;

-- 4e. Check the EIA utility numbers in utility_map against EIA-861 names
SELECT m.utility_code, m.eia_utility_number,
       STRING_AGG(DISTINCT e.utility_name, ' | ') AS eia_name_for_that_number
FROM clean.utility_map m
LEFT JOIN raw.eia861_net_metering e
  ON e.utility_number = m.eia_utility_number AND e.state = 'CA'
GROUP BY m.utility_code, m.eia_utility_number
ORDER BY m.utility_code;
