-- =====================================================================
-- 05_clean_export_rates.sql
-- Purpose: Build clean.nbt_export_rates: one Net Billing Tariff export
--          rate ($/kWh) per utility x calendar year x month x day type x
--          hour, split into generation and delivery components.
--          Vintage NBT25 (applied in 2025). MODEL YEAR = 2027 for all three
--          utilities (decided 2026-12-26, V-036): PG&E's price sheets show
--          2027 values (the 2025 sheet = NBT25 / 2027), and SCE and SDG&E
--          files also contain 2027, so all utilities use the same year.
--
-- MIDAS files (SCE, SDG&E): timestamps are UTC. The calendar year is
-- taken in PACIFIC time; taken from the UTC date, Dec 31 evening hours
-- fall into the next year (V-036). Month, day type and hour come from
-- ValueName (Pacific prevailing time; checked: 100% agreement with the
-- converted timestamps). Each month x day type x hour must have exactly
-- one value per year: the build checks this (n_distinct_values).
--
-- PG&E (PDF sheet): one calendar year per sheet.
--
-- Total export credit = generation + delivery. The generation component
-- applies only to bundled customers (CCA customers get their CCA's
-- generation export rate), consistent with the bundled retail price.
--
-- Run:  psql -d nem -f sql/05_clean_export_rates.sql
-- =====================================================================

\set ON_ERROR_STOP on
\timing on
\pset pager off

SET TIME ZONE 'UTC';   -- TO_TIMESTAMP reads the UTC text as UTC (see 05_clean_eia930.sql)

DROP TABLE IF EXISTS clean.nbt_export_rates;

CREATE TABLE clean.nbt_export_rates AS
WITH midas AS (
    SELECT
        CASE WHEN rin LIKE 'USCA-XXSC%' OR rin LIKE 'USCA-SCXX%' THEN 'SCE'
             WHEN rin LIKE 'USCA-XXSD%' OR rin LIKE 'USCA-SDXX%' THEN 'SDGE' END    AS utility,
        rate_name,
        CASE WHEN SUBSTRING(rin FROM 6 FOR 2) = 'XX' THEN 'generation' ELSE 'delivery' END AS component,
        EXTRACT(YEAR FROM TO_TIMESTAMP(date_start || ' ' || time_start, 'MM/DD/YYYY HH24:MI:SS')
                          AT TIME ZONE 'America/Los_Angeles')::int                 AS calendar_year,
        SPLIT_PART(value_name, ' ', 1)                                             AS month_abbr,
        SPLIT_PART(value_name, ' ', 2)                                             AS day_type,
        REPLACE(SPLIT_PART(value_name, ' ', 3), 'HS', '')::int                     AS hour,
        clean.to_num(value)                                                        AS value
    FROM raw.nbt_export_midas
),
pge AS (
    SELECT utility, rate_name, component,
           calendar_year::int AS calendar_year, month AS month_abbr, day_type,
           hour::int AS hour, clean.to_num(value) AS value
    FROM raw.pge_eec_sheet
),
combined AS (
    SELECT * FROM midas
    UNION ALL
    SELECT * FROM pge
)
SELECT utility,
       rate_name,
       calendar_year,
       EXTRACT(MONTH FROM TO_DATE(month_abbr, 'Mon'))::int                AS month,
       day_type,
       hour,
       MAX(value) FILTER (WHERE component = 'generation')                 AS generation_usd_per_kwh,
       MAX(value) FILTER (WHERE component = 'delivery')                   AS delivery_usd_per_kwh,
       MAX(value) FILTER (WHERE component = 'generation')
         + MAX(value) FILTER (WHERE component = 'delivery')               AS total_usd_per_kwh,
       -- quality: each component should have exactly one value per slot
       COUNT(DISTINCT value) FILTER (WHERE component = 'generation')      AS n_distinct_generation,
       COUNT(DISTINCT value) FILTER (WHERE component = 'delivery')        AS n_distinct_delivery
FROM combined
GROUP BY utility, rate_name, calendar_year, month_abbr, day_type, hour;

ALTER TABLE clean.nbt_export_rates
    ADD PRIMARY KEY (utility, rate_name, calendar_year, month, day_type, hour);

COMMENT ON TABLE clean.nbt_export_rates IS
  'NBT export rates ($/kWh) by utility, vintage, calendar year (Pacific), month, day type, hour; generation + delivery = total.';


-- ---------------------------------------------------------------------
-- Post-build checks
-- ---------------------------------------------------------------------

-- a. Slots per utility for the model year: 2027, NBT25
--    (expected 576 each = 12 months x 2 day types x 24 hours; 0 slots
--    with more than one value; 0 missing components)
SELECT utility, rate_name,
       COUNT(*)                                                          AS slots_2027,
       COUNT(*) FILTER (WHERE n_distinct_generation > 1 OR n_distinct_delivery > 1) AS slots_multi_value,
       COUNT(*) FILTER (WHERE generation_usd_per_kwh IS NULL OR delivery_usd_per_kwh IS NULL) AS slots_missing_component,
       ROUND(MIN(total_usd_per_kwh), 5)                                  AS min_total,
       ROUND(AVG(total_usd_per_kwh), 5)                                  AS simple_avg_total,
       ROUND(MAX(total_usd_per_kwh), 5)                                  AS max_total
FROM clean.nbt_export_rates
WHERE calendar_year = 2027 AND rate_name = 'NBT25'
GROUP BY utility, rate_name
ORDER BY utility;

-- b. Shape check: average 2027 export rate by hour (weekdays, all months).
--    Midday should be lowest; 4-9 PM highest.
SELECT hour,
       ROUND(AVG(total_usd_per_kwh) FILTER (WHERE utility = 'PGE'),  4) AS pge,
       ROUND(AVG(total_usd_per_kwh) FILTER (WHERE utility = 'SCE'),  4) AS sce,
       ROUND(AVG(total_usd_per_kwh) FILTER (WHERE utility = 'SDGE'), 4) AS sdge
FROM clean.nbt_export_rates
WHERE calendar_year = 2027 AND rate_name = 'NBT25' AND day_type = 'Weekday'
GROUP BY hour
ORDER BY hour;
